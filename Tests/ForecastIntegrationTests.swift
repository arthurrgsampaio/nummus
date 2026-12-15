import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func partialExpectedIncomePostsOnceAndOnlyTheRemainderEntersCashFlow() throws {
    let schema = Schema(versionedSchema: NummusSchemaV14.self)
    let configuration = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = container.mainContext
    let day = Date(timeIntervalSince1970: 864_000)
    let account = CashAccount(
        name: "Sample", kind: .bank,
        opening: Money(minorUnits: 1_000, currency: .eur), openingDay: day, colorKey: "forest")
    let expectation = ExpectedIncome(
        name: "Sample source", accountID: account.id, amount: 10_000, dueDay: day)
    context.insert(account)
    context.insert(expectation)
    try context.save()
    let installmentID = UUID()
    for _ in 0..<2 {
        try expectation.receive(
            amount: 2_500, day: day, today: day,
            locale: Locale(identifier: "en_IE"), in: context, installmentID: installmentID)
    }
    let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
    #expect(entries.count == 1)
    #expect(try account.balance(entries: entries).minorUnits == 3_500)
    let parts = try context.fetch(FetchDescriptor<ExpectedIncomePart>())
    let agenda = try PaymentAgenda(
        window: DateInterval(start: day, duration: 86_400), today: day,
        schedules: [], revisions: [], periods: [], assignments: [], receipts: [], links: [],
        shifts: [], deductions: [], premiums: [], employers: [], accounts: [account],
        expectations: [expectation], incomeParts: parts)
    #expect(agenda.cashReceipts(from: day).map(\.amount) == [7_500])
    #expect(try ExpectedIncome.hasLedgerLink(try #require(entries.first).id, in: context))
}

@Test
func weeklyBackupReplacesOneRestorableFile() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }

    let first = StoreArchive(database: Data([1]))
    let second = StoreArchive(database: Data([2]))
    try WeeklyBackup.replace(archive: first.encoded(), in: directory)
    try WeeklyBackup.replace(archive: second.encoded(), in: directory)
    let files = try FileManager.default.contentsOfDirectory(
        at: directory, includingPropertiesForKeys: nil)
    #expect(files.map(\.lastPathComponent) == [WeeklyBackup.filename])
    let restored = try StoreArchive.decode(Data(contentsOf: try #require(files.first)))
    #expect(restored.database == second.database)
}

@MainActor
@Test
func v13RecordsSurviveForecastMigration() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("forecast.store")
    do {
        let schema = Schema(versionedSchema: NummusSchemaV13.self)
        let config = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let previous = try ModelContainer(for: schema, configurations: [config])
        previous.mainContext.insert(
            CashAccount(
                name: "Synthetic previous account", kind: .bank,
                opening: Money(minorUnits: 1_234, currency: .eur),
                openingDay: Date(timeIntervalSince1970: 864_000), colorKey: "forest"))
        try previous.mainContext.save()
    }

    let current = try NummusStore.makeContainer(storeURL: url)
    let accounts = try current.mainContext.fetch(FetchDescriptor<CashAccount>())
    #expect(accounts.map(\.openingMinorUnits) == [1_234])
    #expect(try current.mainContext.fetchCount(FetchDescriptor<PayrollScheduleRevision>()) == 0)
    #expect(try current.mainContext.fetchCount(FetchDescriptor<ExpectedIncomePart>()) == 0)
}

@Test
func weeklyBackupBecomesDueAfterSevenDays() {
    let start = Date(timeIntervalSince1970: 864_000)
    #expect(WeeklyBackup.nextDate(after: start).timeIntervalSince(start) == 604_800)
}

@MainActor
@Test
func generatedPaydayOverrideMovesOneForecastAcrossMonthsAndKeepsShiftAssumption() throws {
    let anchor = Date(timeIntervalSince1970: 864_000)
    let payday = anchor.addingTimeInterval(10 * 86_400)
    let movedDay = payday.addingTimeInterval(45 * 86_400)
    let start = anchor.addingTimeInterval(5 * 86_400 + 32_400)
    let timing = try ShiftTiming(
        start: start, end: start.addingTimeInterval(8 * 3_600), unpaidBreakMinutes: 30)
    let terms = EmploymentTerms(
        hourlyRate: 16, currency: .eur, effectiveDate: anchor, timeZoneIdentifier: "GMT")
    let employer = Employer(
        name: "Synthetic employer", colorKey: "#7342C0", iconName: "briefcase", initialTerms: terms)
    let shift = ShiftRecord(
        employerID: employer.id, timing: timing, timeZoneIdentifier: "GMT",
        status: .scheduled, terms: terms)
    let rules = PayrollCalendar(
        cycle: .weekly, anchor: anchor, offset: 3, weekend: .unchanged)
    let revision = PayrollScheduleRevision(
        employerID: employer.id, effectiveDay: anchor, rules: rules, accountID: nil)

    func agenda(_ date: Date, moves: [PaymentDateOverride] = []) throws -> PaymentAgenda {
        try PaymentAgenda(
            window: DateInterval(start: date, duration: 86_400), today: anchor,
            schedules: [], revisions: [revision], periods: [], assignments: [], receipts: [],
            links: [], shifts: [shift], deductions: [], premiums: [], employers: [employer],
            accounts: [], expectations: [], overrides: moves)
    }

    let before = try #require(try agenda(payday).entries.first)
    #expect(before.payment.gross?.minorUnits == 12_000)
    #expect(before.payment.net == nil)
    #expect(before.payment.includesScheduledShifts)
    let move = PaymentDateOverride(paymentID: before.id, day: movedDay)
    #expect(try agenda(payday, moves: [move]).entries.isEmpty)
    let after = try agenda(movedDay, moves: [move])
    #expect(after.entries.map(\.id) == [before.id])
    #expect(after.entries.first?.payment.payday == movedDay)
    #expect(after.cashReceipts(from: anchor).isEmpty)
    shift.update(
        employerID: employer.id, timing: timing, status: .cancelled,
        calendar: LedgerDates.calendar, terms: terms)
    #expect(try agenda(movedDay, moves: [move]).entries.isEmpty)
}

@MainActor
@Test
func scheduleRuleCodesKeepExistingRowsReadable() {
    let date = Date(timeIntervalSince1970: 864_000)
    let monthly = PayrollCalendar(cycle: .monthly, anchor: date, offset: 7, weekend: .after)
    let legacy = PayrollScheduleRevision(
        employerID: UUID(), effectiveDay: date, rules: monthly, accountID: nil)
    #expect(legacy.cycleCode == "monthly")
    #expect(legacy.rules.anchor == date)
    #expect(legacy.rules.fixedPayday == nil)
    let custom = PayrollScheduleRevision(
        employerID: UUID(), effectiveDay: date,
        rules: PayrollCalendar(
            cycle: .customDays, anchor: date, offset: 4, weekend: .before, intervalDays: 42),
        accountID: nil)
    #expect(custom.rules.cycle == .customDays)
    #expect(custom.rules.intervalDays == 42)
    #expect(custom.rules.offset == 4)
}
