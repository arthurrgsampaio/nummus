import Foundation
import NummusCore
import SwiftData

struct ShiftDraft {
    var employerID: UUID
    var start: Date
    var end: Date
    var breakMode: ShiftBreakMode = .automatic
    var breakText = ""
    var status: ShiftStatus

    init(employerID: UUID, day: Date, calendar: Calendar) {
        self.employerID = employerID
        start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        end = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
        status = .scheduled
    }

    init(shift: ShiftRecord, calendar: Calendar, duplicate: Bool, paidBreakMinutes: Int = 0) {
        employerID = shift.employerID
        let dayOffset = duplicate ? 1 : 0
        start = calendar.date(byAdding: .day, value: dayOffset, to: shift.start) ?? shift.start
        end = calendar.date(byAdding: .day, value: dayOffset, to: shift.end) ?? shift.end
        breakMode = paidBreakMinutes > 0 ? .paid : .unpaid
        let minutes = paidBreakMinutes > 0 ? paidBreakMinutes : shift.unpaidBreakMinutes
        breakText = minutes == 0 ? "" : String(minutes)
        status = duplicate ? .scheduled : shift.status
    }

    func resolve(in calendar: Calendar, rules: [BreakRule]) throws -> ShiftTimeSummary {
        let start = calendar.dateInterval(of: .minute, for: start)?.start ?? start
        let end = calendar.dateInterval(of: .minute, for: end)?.start ?? end
        let period = try ShiftTiming(start: start, end: end, unpaidBreakMinutes: 0)
        let rule = BreakRule.applicable(
            to: period.durationMinutes, among: AutomaticBreaks.rules(using: rules))
        let minutes: Int
        if breakMode == .automatic {
            minutes = rule?.breakMinutes ?? 0
        } else {
            let input = breakText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let entered = input.isEmpty ? 0 : Int(input),
                (0...period.durationMinutes).contains(entered)
            else { throw ShiftTimingError.invalidBreak }
            minutes = entered
        }
        let isPaid = breakMode == .automatic ? rule?.isPaid == true : breakMode == .paid
        let timing = try ShiftTiming(
            start: start, end: end, unpaidBreakMinutes: isPaid ? 0 : minutes)
        return ShiftTimeSummary(timing: timing, paidBreakMinutes: isPaid ? minutes : 0)
    }

    @discardableResult
    @MainActor
    func save(
        employer: Employer, editing shift: ShiftRecord?, calendar: Calendar,
        rules: [BreakRule] = [], allowOverlap: Bool = false, in context: ModelContext
    ) throws -> Date {
        do {
            let start = try stage(
                employer: employer, editing: shift, calendar: calendar, rules: rules,
                allowOverlap: allowOverlap, in: context)
            try context.save()
            WorkReminders.updateAfterSave(in: context)
            return start
        } catch {
            context.rollback()
            throw error
        }
    }

    @discardableResult
    @MainActor
    func stage(
        employer: Employer, editing shift: ShiftRecord?, calendar: Calendar,
        rules: [BreakRule] = [], allowOverlap: Bool = false, in context: ModelContext
    ) throws -> Date {
        let summary = try resolve(in: calendar, rules: rules)
        let timing = summary.timing
        if employer.id != shift?.employerID,
            try context.fetch(FetchDescriptor(predicate: EmployerArchive.matching(employer.id)))
                .first != nil
        {
            throw ShiftDraftError.archivedEmployer
        }
        if status != .cancelled {
            try validateConflicts(timing, editing: shift, allowOverlap: allowOverlap, in: context)
        }

        let terms = employer.termsEffective(at: timing.start)
        let keepsDeduction =
            shift?.keepsPaySnapshot(
                employerID: employer.id, start: timing.start, calendar: calendar) == true
        let record: ShiftRecord
        if let shift {
            let currency = keepsDeduction ? shift.currencyCode : terms?.currencyCode
            if shift.employerID != employer.id || shift.currencyCode != currency {
                guard try ShiftPayAddition.entries(for: shift.id, in: context).isEmpty else {
                    throw ShiftDraftError.additionsRequireOriginalTerms
                }
            }
            if shift.status == .scheduled, status == .completed {
                try ShiftPlanSnapshot.capture(shift, in: context)
            }
            shift.update(
                employerID: employer.id, timing: timing, status: status, calendar: calendar,
                terms: terms)
            record = shift
        } else {
            record = ShiftRecord(
                employerID: employer.id, timing: timing,
                timeZoneIdentifier: calendar.timeZone.identifier,
                status: status, terms: terms)
            context.insert(record)
        }
        try ShiftPaidBreak.apply(minutes: summary.paidBreakMinutes, to: record.id, in: context)
        if !keepsDeduction {
            try ShiftPaySource.apply(terms?.id, to: record.id, in: context)
            let percentage =
                if let terms {
                    try EstimatedDeduction.find(.terms(terms.id), in: context)?.percentage
                } else {
                    nil as Decimal?
                }
            try EstimatedDeduction.apply(percentage, to: .shift(record.id), in: context)
        }
        if shift != nil {
            try PayrollPeriods.refreshOpenForecasts(affectedShifts: [record.id], in: context)
        }
        return timing.start
    }

    @MainActor
    private func validateConflicts(
        _ timing: ShiftTiming, editing shift: ShiftRecord?, allowOverlap: Bool,
        in context: ModelContext
    ) throws {
        let start = timing.start
        let end = timing.end
        let descriptor = FetchDescriptor<ShiftRecord>(
            predicate: #Predicate { $0.start < end && $0.end > start })
        let overlapping = try context.fetch(descriptor).filter {
            $0.id != shift?.id && $0.status != .cancelled
        }
        if overlapping.contains(where: {
            $0.employerID == employerID && $0.start == start && $0.end == end
        }) {
            throw ShiftDraftError.duplicate
        }
        if !overlapping.isEmpty && !allowOverlap {
            throw ShiftDraftError.overlap(overlapping.map(\.employerID))
        }
    }
}

enum ShiftDraftError: Error, Equatable {
    case archivedEmployer
    case duplicate
    case additionsRequireOriginalTerms
    case overlap([UUID])
}

enum ShiftBreakMode: CaseIterable {
    case automatic, unpaid, paid
}

struct ShiftTimeSummary {
    let timing: ShiftTiming
    let paidBreakMinutes: Int
}
