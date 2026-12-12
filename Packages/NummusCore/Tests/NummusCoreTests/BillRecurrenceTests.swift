import Foundation
import Testing

@testable import NummusCore

@Test
func monthlyBillsClampWithoutDriftAndAnnualLeapDayReturns() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    let start = try date(2026, 1, 31)
    let quarter = try DateInterval(start: date(2026, 1, 1), end: date(2026, 4, 1))
    #expect(
        try BillRecurrence.monthly.dates(anchoredAt: start, in: quarter, calendar: calendar)
            == [date(2026, 1, 31), date(2026, 2, 28), date(2026, 3, 31)])
    let leap = try date(2024, 2, 29)
    let leapWindow = try DateInterval(start: date(2027, 1, 1), end: date(2028, 3, 1))
    #expect(
        try BillRecurrence.yearly.dates(anchoredAt: leap, in: leapWindow, calendar: calendar)
            == [date(2027, 2, 28), date(2028, 2, 29)])
}
