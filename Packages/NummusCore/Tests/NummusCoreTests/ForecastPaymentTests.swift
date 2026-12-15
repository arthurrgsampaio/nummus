import Foundation
import Testing

@testable import NummusCore

@Test
func twiceMonthlyUsesTwoCutoffsInFebruaryAndFortnightlyKeepsItsAnchor() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    let anchor = try date(2027, 1, 15)
    let february = try DateInterval(start: date(2027, 2, 1), end: date(2027, 3, 1))
    let twiceMonthly = PayrollCalendar(
        cycle: .twiceMonthly, anchor: anchor, secondCutoff: 31,
        offset: 0, weekend: .unchanged)
    let fortnightly = PayrollCalendar(
        cycle: .fortnightly, anchor: anchor, offset: 0, weekend: .unchanged)
    #expect(
        twiceMonthly.periods(paidIn: february, calendar: calendar).map(\.cutoff)
            == (try [date(2027, 2, 15), date(2027, 2, 28)]))
    #expect(
        fortnightly.periods(paidIn: february, calendar: calendar).map(\.cutoff)
            == (try [date(2027, 2, 12), date(2027, 2, 26)]))
}

@Test
func dailyTotalsKeepCurrenciesSeparateAndSubtractOnlyTheLinkedPart() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    func payment(_ id: String, _ currency: Currency, net: Int64, paid: Int64, closed: Bool = false)
        -> ForecastPayment
    {
        ForecastPayment(
            id: id, source: id, accountID: nil, payday: day,
            net: Money(minorUnits: net, currency: currency),
            received: Money(minorUnits: paid, currency: currency),
            closed: closed)
    }
    let partial = payment("A", .eur, net: 30_000, paid: 10_000)
    let closed = payment("B", .eur, net: 10_000, paid: 7_000, closed: true)
    let open = payment("C", .eur, net: 12_000, paid: 0)
    let other = payment("D", .gbp, net: 4_000, paid: 0)
    let totals = try ForecastPayment.dailyTotals([partial, closed, open, other])
    #expect(
        totals == [
            Money(minorUnits: 32_000, currency: .eur), Money(minorUnits: 4_000, currency: .gbp),
        ])
    #expect(partial.status(asOf: day) == .partial)
    #expect(partial.status(asOf: day.addingTimeInterval(86_400)) == .partialOverdue)
    #expect(closed.status(asOf: day) == .received)
}

@Test
func customCycleAndFixedPaydayUseCivilDatesAcrossYearEnd() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }

    let custom = PayrollCalendar(
        cycle: .customDays, anchor: try date(2026, 11, 1), offset: 7, weekend: .unchanged,
        intervalDays: 42)
    let winter = try DateInterval(start: date(2026, 12, 1), end: date(2027, 2, 15))
    let customPeriods = custom.periods(paidIn: winter, calendar: calendar)
    #expect(customPeriods.map(\.start) == (try [date(2026, 11, 2), date(2026, 12, 14)]))
    #expect(customPeriods.map(\.payday) == (try [date(2026, 12, 20), date(2027, 1, 31)]))

    let monthly = PayrollCalendar(
        cycle: .monthly, anchor: try date(2026, 11, 30), offset: 0, weekend: .unchanged,
        fixedPayday: 5)
    let firstQuarter = try DateInterval(start: date(2027, 1, 1), end: date(2027, 4, 1))
    let monthlyPeriods = monthly.periods(paidIn: firstQuarter, calendar: calendar)
    #expect(
        monthlyPeriods.map(\.cutoff)
            == (try [
                date(2026, 12, 30), date(2027, 1, 30), date(2027, 2, 28),
            ]))
    #expect(
        monthlyPeriods.map(\.payday)
            == (try [
                date(2027, 1, 5), date(2027, 2, 5), date(2027, 3, 5),
            ]))
}
