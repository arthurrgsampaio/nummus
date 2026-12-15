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
