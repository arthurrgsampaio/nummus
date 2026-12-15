import Foundation
import Testing

@testable import NummusCore

@Test
func repeatedDublinHourHasTwoInstantsAndSpringGapHasNone() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
    func day(_ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) throws -> Date {
        try #require(
            calendar.date(
                from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)
            ))
    }

    let clock = try day(10, 23, hour: 1, minute: 30)
    let repeated = try day(10, 25)
    let instants = ShiftCivilTime.occurrences(of: clock, on: repeated, in: calendar)
    try #require(instants.count == 2)
    #expect(instants[1].timeIntervalSince(instants[0]) == 3_600)
    #expect(
        try ShiftTiming(start: instants[0], end: instants[1], unpaidBreakMinutes: 0).paidMinutes
            == 60)
    #expect(ShiftCivilTime.occurrences(of: clock, on: try day(3, 29), in: calendar).isEmpty)
    #expect(ShiftCivilTime.occurrences(of: clock, on: try day(10, 26), in: calendar).count == 1)
}

@Test
func gapIsMeasuredAcrossDaysAndExcludesOverlap() throws {
    let midnight = Date(timeIntervalSince1970: 864_000)
    let before = try ShiftTiming(
        start: midnight.addingTimeInterval(-7_200), end: midnight, unpaidBreakMinutes: 0)
    let after = try ShiftTiming(
        start: midnight.addingTimeInterval(900), end: midnight.addingTimeInterval(7_200),
        unpaidBreakMinutes: 0)
    #expect(before.gapMinutes(to: after) == 15)
    #expect(after.gapMinutes(to: before) == 15)
    #expect(before.gapMinutes(to: before) == nil)
}
