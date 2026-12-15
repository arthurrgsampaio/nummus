import Foundation
import NummusCore
import SwiftData

enum ShiftStatus: String, CaseIterable {
    case scheduled
    case completed
    case cancelled
}

@Model
final class ShiftRecord {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var employerID: UUID
    private(set) var start: Date
    private(set) var end: Date
    private(set) var unpaidBreakMinutes: Int
    private(set) var timeZoneIdentifier: String
    private(set) var statusCode: String
    private(set) var hourlyRate: Decimal?
    private(set) var currencyCode: String?

    init(
        employerID: UUID, timing: ShiftTiming, timeZoneIdentifier: String,
        status: ShiftStatus, terms: EmploymentTerms?
    ) {
        id = UUID()
        self.employerID = employerID
        start = timing.start
        end = timing.end
        unpaidBreakMinutes = timing.unpaidBreakMinutes
        self.timeZoneIdentifier = timeZoneIdentifier
        statusCode = status.rawValue
        hourlyRate = terms?.hourlyRate
        currencyCode = terms?.currencyCode
    }

    var status: ShiftStatus {
        ShiftStatus(rawValue: statusCode) ?? .cancelled
    }

    var timing: ShiftTiming? {
        try? ShiftTiming(start: start, end: end, unpaidBreakMinutes: unpaidBreakMinutes)
    }

    var estimatedGross: Decimal? {
        guard status != .cancelled, let hourlyRate else { return nil }
        return timing?.grossEstimate(hourlyRate: hourlyRate)
    }

    func keepsPaySnapshot(employerID: UUID, start: Date, calendar: Calendar) -> Bool {
        self.employerID == employerID && calendar.isDate(self.start, inSameDayAs: start)
    }

    @MainActor
    func delete(in context: ModelContext) throws {
        do {
            for addition in try ShiftPayAddition.entries(for: id, in: context) {
                context.delete(addition)
            }
            try ShiftPlanSnapshot.remove(for: id, in: context)
            try ShiftPaidBreak.apply(minutes: 0, to: id, in: context)
            try EstimatedDeduction.apply(nil, to: .shift(id), in: context)
            try ShiftPaySource.apply(nil, to: id, in: context)
            let changedShiftID = id
            context.delete(self)
            try PayrollPeriods.refreshOpenForecasts(affectedShifts: [changedShiftID], in: context)
            try context.save()
            WorkReminders.updateAfterSave(in: context)
        } catch {
            context.rollback()
            throw error
        }
    }

    func update(
        employerID: UUID, timing: ShiftTiming, status: ShiftStatus, calendar: Calendar,
        terms: EmploymentTerms?
    ) {
        // Preserve the saved pay snapshot when correcting hours, breaks, or status on the same day.
        if !keepsPaySnapshot(employerID: employerID, start: timing.start, calendar: calendar) {
            replacePaySnapshot(with: terms)
        }
        self.employerID = employerID
        start = timing.start
        end = timing.end
        unpaidBreakMinutes = timing.unpaidBreakMinutes
        statusCode = status.rawValue
    }

    func replacePaySnapshot(with terms: EmploymentTerms?) {
        hourlyRate = terms?.hourlyRate
        currencyCode = terms?.currencyCode
    }
}
