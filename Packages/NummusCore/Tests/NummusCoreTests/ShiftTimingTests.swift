import Foundation
import Testing

@testable import NummusCore

@Test
func paidMinutesAndGrossUseTheUnpaidBreak() throws {
    let start = Date(timeIntervalSince1970: 0)
    let timing = try ShiftTiming(
        start: start, end: start.addingTimeInterval(8 * 3600 + 15 * 60), unpaidBreakMinutes: 45)

    #expect(timing.durationMinutes == 495)
    #expect(timing.paidMinutes == 450)
    #expect(timing.grossEstimate(hourlyRate: Decimal(135) / 10) == Decimal(10125) / 100)
}

@Test
func rejectsZeroDurationAndBreakLongerThanShift() {
    let start = Date(timeIntervalSince1970: 0)
    #expect(throws: ShiftTimingError.invalidDuration) {
        try ShiftTiming(start: start, end: start, unpaidBreakMinutes: 0)
    }
    #expect(throws: ShiftTimingError.invalidBreak) {
        try ShiftTiming(start: start, end: start.addingTimeInterval(60), unpaidBreakMinutes: 2)
    }
}

@Test
func overnightShiftTouchesTwoDaysButAdjacentShiftDoesNotOverlap() throws {
    let midnight = Date(timeIntervalSince1970: 86_400)
    let overnight = try ShiftTiming(
        start: midnight.addingTimeInterval(-3600), end: midnight.addingTimeInterval(3600),
        unpaidBreakMinutes: 0)
    let next = try ShiftTiming(
        start: overnight.end, end: overnight.end.addingTimeInterval(3600), unpaidBreakMinutes: 0)

    #expect(
        overnight.touches(DateInterval(start: midnight.addingTimeInterval(-86_400), end: midnight)))
    #expect(overnight.touches(DateInterval(start: midnight, duration: 86_400)))
    #expect(!overnight.overlaps(next))
}
