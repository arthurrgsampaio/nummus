import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func eraseClearsRecordsAndCanBeRepeated() throws {
    let schema = Schema(versionedSchema: NummusSchemaV14.self)
    let configuration = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = container.mainContext
    let day = Date(timeIntervalSince1970: 864_000)
    context.insert(
        CashAccount(
            name: "Synthetic account", kind: .bank, opening: Money(minorUnits: 200, currency: .eur),
            openingDay: day, colorKey: "forest"))
    context.insert(
        MonthlyBudget(month: day, currency: .eur, essential: 100, discretionary: 0, savings: 0))
    try context.save()
    try LocalDataReset.erase(in: context)
    try LocalDataReset.erase(in: context)
    #expect(try context.fetchCount(FetchDescriptor<CashAccount>()) == 0)
    #expect(try context.fetchCount(FetchDescriptor<MonthlyBudget>()) == 0)
}

@MainActor
@Test
func paydayGroupsTwoEmployersByTheirPayDatesAndSavedOverridesTakePriority() throws {
    let calendar = LedgerDates.calendar
    func december(_ day: Int) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: day)))
    }

    let first = UUID()
    let second = UUID()
    let anchor = try december(6)
    let schedules = [
        EmployerPayrollSchedule(
            employerID: first, cadence: .weekly, cutoffAnchor: anchor, daysToPay: 3,
            weekend: .unchanged),
        EmployerPayrollSchedule(
            employerID: second, cadence: .weekly, cutoffAnchor: anchor, daysToPay: 8,
            weekend: .unchanged),
    ]
    let saturday = try december(12)
    let monday = try december(14)
    let nextMonday = try december(21)
    let afterChristmas = try december(28)

    func shift(_ employer: UUID) throws -> ShiftRecord {
        let terms = EmploymentTerms(
            hourlyRate: 20, currency: .eur, effectiveDate: anchor, timeZoneIdentifier: "GMT")
        return ShiftRecord(
            employerID: employer,
            timing: try ShiftTiming(
                start: saturday, end: saturday.addingTimeInterval(3_600), unpaidBreakMinutes: 0),
            timeZoneIdentifier: "GMT", status: .completed, terms: terms)
    }
    let shifts = try [shift(first), shift(second)]
    let override = try PayrollPeriod(
        employerID: first,
        dates: PayrollPeriodDates(start: december(7), cutoff: december(13), payday: december(23)),
        forecast: PayrollPeriodEstimate(
            shifts: [shifts[0]], deductions: [], currency: .eur, addition: 0),
        accountID: nil)
    func totals(from start: Date, until end: Date) throws -> [Int64] {
        let forecast = try PaydayForecast(
            window: DateInterval(start: start, end: end), today: monday, employerID: nil,
            schedules: schedules, periods: [override], assignments: [], receipts: [], links: [],
            shifts: shifts, deductions: [], premiums: [])
        return forecast.totals.map(\.amount.minorUnits)
    }

    #expect(try totals(from: monday, until: nextMonday).isEmpty)
    #expect(try totals(from: nextMonday, until: afterChristmas) == [4_000])
    #expect(try totals(from: monday, until: afterChristmas) == [4_000])
}
