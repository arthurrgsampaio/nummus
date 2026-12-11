import Foundation
import NummusCore
import SwiftData

struct ShiftDraft {
    var employerID: UUID
    var day: Date
    var startTime: Date
    var endTime: Date
    var endsNextDay: Bool
    var breakText: String
    var status: ShiftStatus

    init(employerID: UUID, day: Date, calendar: Calendar) {
        self.employerID = employerID
        self.day = day
        startTime = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        endTime = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: day) ?? day
        endsNextDay = false
        breakText = ""
        status = .scheduled
    }

    init(shift: ShiftRecord, calendar: Calendar, duplicateOn day: Date?) {
        employerID = shift.employerID
        self.day = day ?? shift.start
        startTime = shift.start
        endTime = shift.end
        endsNextDay = !calendar.isDate(shift.start, inSameDayAs: shift.end)
        breakText = shift.unpaidBreakMinutes == 0 ? "" : String(shift.unpaidBreakMinutes)
        status = day == nil ? shift.status : .scheduled
    }

    func timing(in calendar: Calendar) throws -> ShiftTiming {
        let start = try localTime(startTime, on: day, calendar: calendar)
        guard let endDay = calendar.date(byAdding: .day, value: endsNextDay ? 1 : 0, to: day)
        else { throw ShiftDraftError.invalidLocalTime }
        let end = try localTime(endTime, on: endDay, calendar: calendar)
        let input = breakText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let minutes = input.isEmpty ? 0 : Int(input) else {
            throw ShiftTimingError.invalidBreak
        }
        return try ShiftTiming(start: start, end: end, unpaidBreakMinutes: minutes)
    }

    private func localTime(_ time: Date, on day: Date, calendar: Calendar) throws -> Date {
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        // Strict matching rejects nonexistent clock times at the spring DST transition.
        guard
            let date = calendar.nextDate(
                after: calendar.startOfDay(for: day).addingTimeInterval(-1),
                matching: clock, matchingPolicy: .strict, repeatedTimePolicy: .first),
            calendar.isDate(day, inSameDayAs: date)
        else { throw ShiftDraftError.invalidLocalTime }
        return date
    }

    @MainActor
    func save(
        employer: Employer, editing shift: ShiftRecord?, calendar: Calendar,
        allowOverlap: Bool = false, in context: ModelContext
    ) throws {
        let timing = try timing(in: calendar)
        if employer.id != shift?.employerID,
            try context.fetch(FetchDescriptor(predicate: EmployerArchive.matching(employer.id)))
                .first != nil
        {
            throw ShiftDraftError.archivedEmployer
        }
        if status != .cancelled {
            try validateConflicts(timing, editing: shift, allowOverlap: allowOverlap, in: context)
        }

        let terms = employer.termsByNewestDate.first { $0.effectiveDate <= timing.start }
        if let shift {
            shift.update(
                employerID: employer.id, timing: timing, status: status, calendar: calendar,
                terms: terms)
        } else {
            context.insert(
                ShiftRecord(
                    employerID: employer.id, timing: timing,
                    timeZoneIdentifier: calendar.timeZone.identifier,
                    status: status, terms: terms))
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw ShiftDraftError.saveFailed
        }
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
    case invalidLocalTime
    case archivedEmployer
    case duplicate
    case overlap([UUID])
    case saveFailed
}
