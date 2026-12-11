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

    func update(
        employerID: UUID, timing: ShiftTiming, status: ShiftStatus, calendar: Calendar,
        terms: EmploymentTerms?
    ) {
        // Preserve the saved pay snapshot when correcting hours, breaks, or status on the same day.
        if self.employerID != employerID || !calendar.isDate(start, inSameDayAs: timing.start) {
            hourlyRate = terms?.hourlyRate
            currencyCode = terms?.currencyCode
        }
        self.employerID = employerID
        start = timing.start
        end = timing.end
        unpaidBreakMinutes = timing.unpaidBreakMinutes
        statusCode = status.rawValue
    }
}
