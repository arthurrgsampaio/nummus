import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@Test
func accountTypesChooseTheirOwnSystemIcon() {
    #expect(AccountKind.bank.iconName == "building.columns")
    #expect(AccountKind.cash.iconName == "banknote")
    #expect(AccountKind.other.iconName == "wallet.bifold")
}

@MainActor
@Test
func postsExactBalancesAndKeepsTransferCorrectionsInHistoryAcrossReopen() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("money.store")
    let day = Date(timeIntervalSince1970: 86_400)
    let locale = Locale(identifier: "en_IE")
    let eurID: UUID
    let brlID: UUID

    do {
        let schema = Schema(versionedSchema: NummusSchemaV6.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let oldContainer = try ModelContainer(for: schema, configurations: [configuration])
        let oldContext = ModelContext(oldContainer)
        #expect(try InfrastructureCounter.increment(in: oldContext) == 1)
    }

    do {
        let container = try NummusStore.makeContainer(storeURL: url)
        let context = ModelContext(container)
        let euro = CashAccount(
            name: "Sample Bank", kind: .bank,
            opening: Money(minorUnits: 100_000, currency: .eur), openingDay: day,
            colorKey: "forest")
        let real = CashAccount(
            name: "Sample Cash", kind: .cash,
            opening: Money(minorUnits: 0, currency: .brl), openingDay: day,
            colorKey: "blue")
        eurID = euro.id
        brlID = real.id
        #expect(try InfrastructureCounter.read(in: context) == 1)
        context.insert(euro)
        context.insert(real)
        try context.save()

        var income = LedgerDraft(kind: .income, accountID: eurID, day: day)
        income.amount = "20"
        try income.save(locale: locale, today: day, in: context)
        try income.save(locale: locale, today: day, in: context)
        var expense = LedgerDraft(kind: .expense, accountID: eurID, day: day)
        expense.amount = "5"
        try expense.save(locale: locale, today: day, in: context)
        var transfer = LedgerDraft(kind: .transfer, accountID: eurID, day: day)
        transfer.destinationID = brlID
        transfer.amount = "100"
        transfer.received = "570"
        transfer.fee = "2"
        try transfer.save(locale: locale, today: day, in: context)
        var adjustment = LedgerDraft(kind: .adjustment, accountID: eurID, day: day)
        adjustment.amount = "3"
        #expect(throws: LedgerIssue.reasonRequired) {
            try adjustment.save(locale: locale, today: day, in: context)
        }
        adjustment.note = "Sample correction"
        try adjustment.save(locale: locale, today: day, in: context)

        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        #expect(entries.count == 4)
        #expect(try euro.balance(entries: entries).minorUnits == 91_600)
        #expect(try real.balance(entries: entries).minorUnits == 57_000)
        let savedIncome = try #require(entries.first { $0.kind == .income })
        #expect(savedIncome.employerID == nil)
        #expect(savedIncome.name == nil)
        let savedExpense = try #require(entries.first { $0.kind == .expense })
        var correction = LedgerDraft(entry: savedExpense, accounts: [euro, real], locale: locale)
        correction.amount = "10"
        try correction.save(replacing: savedExpense, locale: locale, today: day, in: context)
        #expect(savedExpense.replacementID == correction.id)
        #expect(savedExpense.reversedAt != nil)
        let savedTransfer = try #require(entries.first { $0.kind == .transfer })
        try LedgerDraft.reverse(savedTransfer, in: context)
        try LedgerDraft.reverse(savedTransfer, in: context)
    }

    let reopened = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(reopened)
    let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
    let accounts = try context.fetch(FetchDescriptor<CashAccount>())
    let euro = try #require(accounts.first { $0.id == eurID })
    let real = try #require(accounts.first { $0.id == brlID })
    #expect(entries.count == 5)
    #expect(try euro.balance(entries: entries).minorUnits == 101_300)
    #expect(try real.balance(entries: entries).minorUnits == 0)
    #expect(try InfrastructureCounter.read(in: context) == 1)
}

@MainActor
@Test
func preventsFuturePreOpeningAndFractionalMinorUnitEntries() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let container = try NummusStore.makeContainer(
        storeURL: directory.appendingPathComponent("ledger.store"))
    let context = ModelContext(container)
    let day = Date(timeIntervalSince1970: 86_400)
    let jpy = CashAccount(
        name: "Sample", kind: .cash, opening: Money(minorUnits: 0, currency: .jpy),
        openingDay: day, colorKey: "forest")
    context.insert(jpy)
    try context.save()

    var draft = LedgerDraft(kind: .income, accountID: jpy.id, day: day.addingTimeInterval(-86_400))
    draft.amount = "100"
    let locale = Locale(identifier: "en_IE")
    #expect(throws: LedgerIssue.invalidDate) {
        try draft.save(locale: locale, today: day, in: context)
    }
    draft.day = day.addingTimeInterval(86_400)
    #expect(throws: LedgerIssue.invalidDate) {
        try draft.save(locale: locale, today: day, in: context)
    }
    draft.day = day
    draft.amount = "100.25"
    #expect(throws: MoneyError.fractionalMinorUnits) {
        try draft.save(locale: locale, today: day, in: context)
    }
    #expect(try context.fetch(FetchDescriptor<LedgerEntry>()).isEmpty)
}
