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

    public func durationMinutes(in period: DateInterval) -> Int {
        guard touches(period) else { return 0 }
        return elapsedMinutes(before: period.end) - elapsedMinutes(before: period.start)
    }

    public func paidMinutes(in period: DateInterval) -> Int {
        guard touches(period) else { return 0 }
        return paidMinutes(before: period.end) - paidMinutes(before: period.start)
    }

    private func paidMinutes(before boundary: Date) -> Int {
        let elapsed = elapsedMinutes(before: boundary)
        // Difference of cumulative allocations gives each minute exactly one period.
        let proportional = unpaidBreakMinutes.multipliedFullWidth(by: elapsed)
        let allocatedBreak = durationMinutes.dividingFullWidth(proportional).quotient
        return elapsed - allocatedBreak
    }

    private func elapsedMinutes(before boundary: Date) -> Int {
        let clamped = min(max(boundary, start), end)
        return Int(clamped.timeIntervalSince(start) / 60)
    }

    public func touches(_ day: DateInterval) -> Bool {
        start < day.end && day.start < end
    }

    public func gapMinutes(to other: ShiftTiming) -> Int? {
        guard !overlaps(other) else { return nil }
        let minutes = max(start, other.start).timeIntervalSince(min(end, other.end)) / 60
        return Int(exactly: minutes.rounded(.down))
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
