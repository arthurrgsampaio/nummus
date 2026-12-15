import Foundation
import NummusCore
import SwiftData

enum WeekCopy {
    static func canCopy(_ shift: ShiftRecord, activeEmployerIDs: Set<UUID>) -> Bool {
        shift.status != .cancelled && activeEmployerIDs.contains(shift.employerID)
    }

    @MainActor
    static func save(
        _ week: DateInterval, employerFilter: UUID?, calendar: Calendar, in context: ModelContext
    ) throws -> Date {
        let start = week.start
        let end = week.end
        let descriptor = FetchDescriptor<ShiftRecord>(
            predicate: #Predicate { $0.start >= start && $0.start < end },
            sortBy: [SortDescriptor(\ShiftRecord.start)])
        let employers = try context.fetch(FetchDescriptor<Employer>())
        let archived = try context.fetch(FetchDescriptor<EmployerArchive>())
        let active = Set(employers.map(\.id)).subtracting(archived.map(\.employerID))
        let source = try context.fetch(descriptor).filter {
            canCopy($0, activeEmployerIDs: active)
                && (employerFilter == nil || employerFilter == $0.employerID)
        }
        guard !source.isEmpty else { throw WeekCopyError.noShifts }
        let paidBreaks = try context.fetch(FetchDescriptor<ShiftPaidBreak>())
        let paidMinutes = Dictionary(
            uniqueKeysWithValues: paidBreaks.map { ($0.shiftID, $0.minutes) })
        guard let nextWeek = calendar.dateInterval(of: .weekOfYear, for: end) else {
            throw WeekCopyError.invalidLocalTime
        }

        var planned: [ShiftTiming] = []
        do {
            for shift in source {
                guard let employer = employers.first(where: { $0.id == shift.employerID }) else {
                    throw WeekCopyError.noShifts
                }
                var localCalendar = calendar
                localCalendar.timeZone =
                    TimeZone(identifier: shift.timeZoneIdentifier) ?? calendar.timeZone
                var draft = ShiftDraft(
                    shift: shift, calendar: localCalendar, duplicate: false,
                    paidBreakMinutes: paidMinutes[shift.id] ?? 0)
                draft.start = try followingWeek(shift.start, calendar: localCalendar)
                draft.end = try followingWeek(shift.end, calendar: localCalendar)
                draft.status = .scheduled
                guard draft.start >= nextWeek.start, draft.start < nextWeek.end else {
                    throw WeekCopyError.invalidLocalTime
                }
                let timing = try draft.resolve(in: localCalendar, rules: []).timing
                guard !planned.contains(where: { $0.overlaps(timing) }) else {
                    throw WeekCopyError.overlapWithinCopy
                }
                try draft.stage(
                    employer: employer, editing: nil, calendar: localCalendar, in: context)
                planned.append(timing)
            }
            try context.save()
            WorkReminders.updateAfterSave(in: context)
        } catch {
            context.rollback()
            throw error
        }
        return nextWeek.start
    }

    private static func followingWeek(_ date: Date, calendar: Calendar) throws -> Date {
        guard let day = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: date))
        else { throw WeekCopyError.invalidLocalTime }
        let choices = ShiftCivilTime.occurrences(of: date, on: day, in: calendar)
        guard choices.count == 1, let result = choices.first else {
            throw WeekCopyError.invalidLocalTime
        }
        return result
    }
}

enum WeekCopyError: Error, Equatable {
    case noShifts
    case invalidLocalTime
    case overlapWithinCopy
}
