import Foundation
import Testing

@testable import NummusCore

@Test
func paidTimeSplitsAtPeriodBoundaryWithoutLosingAnOddBreakMinute() throws {
    let boundary = Date(timeIntervalSince1970: 86_400)
    let timing = try ShiftTiming(
        start: boundary.addingTimeInterval(-2 * 3600), end: boundary.addingTimeInterval(6 * 3600),
        unpaidBreakMinutes: 47)
    let earlier = DateInterval(start: boundary.addingTimeInterval(-604_800), end: boundary)
    let later = DateInterval(start: boundary, duration: 604_800)

    #expect(timing.paidMinutes(in: earlier) == 109)
    #expect(timing.paidMinutes(in: later) == 324)
    #expect(timing.paidMinutes(in: earlier) + timing.paidMinutes(in: later) == timing.paidMinutes)
    #expect(timing.paidMinutes(in: DateInterval(start: timing.end, duration: 3600)) == 0)
}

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
