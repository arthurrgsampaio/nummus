import Foundation

public struct ShiftTiming: Equatable, Sendable {
    public let start: Date
    public let end: Date
    public let durationMinutes: Int
    public let unpaidBreakMinutes: Int

    public init(start: Date, end: Date, unpaidBreakMinutes: Int) throws {
        let minutes = end.timeIntervalSince(start) / 60
        guard minutes > 0, let duration = Int(exactly: minutes) else {
            throw ShiftTimingError.invalidDuration
        }
        guard (0...duration).contains(unpaidBreakMinutes) else {
            throw ShiftTimingError.invalidBreak
        }
        self.start = start
        self.end = end
        durationMinutes = duration
        self.unpaidBreakMinutes = unpaidBreakMinutes
    }

    public var paidMinutes: Int {
        durationMinutes - unpaidBreakMinutes
    }

    public func touches(_ day: DateInterval) -> Bool {
        start < day.end && day.start < end
    }

    public func overlaps(_ other: ShiftTiming) -> Bool {
        start < other.end && other.start < end
    }

    public func grossEstimate(hourlyRate: Decimal) -> Decimal? {
        // Multiply before dividing so exact rates per minute remain exact where representable.
        let amount = hourlyRate * Decimal(paidMinutes) / 60
        return amount.isNaN ? nil : amount
    }
}

public enum ShiftTimingError: Error, Equatable, Sendable {
    case invalidDuration
    case invalidBreak
}
