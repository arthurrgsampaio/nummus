import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func fundMovementsReserveExistingMoneyWithoutChangingPostedAssets() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("funds.store")
    let day = Date(timeIntervalSince1970: 86_400)
    let tomorrow = day.addingTimeInterval(86_400)
    let locale = Locale(identifier: "en_IE")
    var accountID: UUID?

    do {
        let schema = Schema(versionedSchema: NummusSchemaV9.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let oldContainer = try ModelContainer(for: schema, configurations: [configuration])
        let oldContext = ModelContext(oldContainer)
        let account = CashAccount(
            name: "Sample", kind: .bank,
            opening: Money(minorUnits: 10_000, currency: .eur), openingDay: day, colorKey: "forest")
        accountID = account.id
        oldContext.insert(account)
        try oldContext.save()
    }

    do {
        let container = try NummusStore.makeContainer(storeURL: url)
        let context = ModelContext(container)
        let account = try #require(context.fetch(FetchDescriptor<CashAccount>()).first)
        #expect(account.id == accountID)
        let first = SavingsFund(
            accountID: account.id, name: "Sample one", target: 5_000,
            deadline: nil, colorKey: "forest", iconName: "shield")
        let second = SavingsFund(
            accountID: account.id, name: "Sample two", target: 10_000,
            deadline: nil, colorKey: "blue", iconName: "banknote")
        context.insert(first)
        context.insert(second)
        try context.save()

        var deposit = FundMovementDraft(isWithdrawal: false, day: tomorrow)
        deposit.amount = "70"
        try deposit.save(to: first, today: tomorrow, locale: locale, in: context)
        try deposit.save(to: first, today: tomorrow, locale: locale, in: context)
        #expect(throws: LedgerIssue.accountHasHistory) {
            try AccountArchive.deleteUnused(account, in: context)
        }
        var overReserve = FundMovementDraft(isWithdrawal: false, day: tomorrow)
        overReserve.amount = "40"
        #expect(throws: FundIssue.insufficientUnreserved) {
            try overReserve.save(to: second, today: tomorrow, locale: locale, in: context)
        }

        var withdrawal = FundMovementDraft(isWithdrawal: true, day: day)
        withdrawal.amount = "30"
        #expect(throws: FundIssue.withdrawalExceedsFund) {
            try withdrawal.save(to: first, today: tomorrow, locale: locale, in: context)
        }
        withdrawal.day = tomorrow
        try AccountArchive.setArchived(true, accountID: account.id, in: context)
        try context.save()
        #expect(throws: LedgerIssue.archivedAccount) {
            try overReserve.save(to: second, today: tomorrow, locale: locale, in: context)
        }
        try withdrawal.save(to: first, today: tomorrow, locale: locale, in: context)
        try AccountArchive.setArchived(false, accountID: account.id, in: context)
        try context.save()

        let noTransactions = try context.fetch(FetchDescriptor<LedgerEntry>())
        #expect(noTransactions.isEmpty)
        let beforeExpense = try FundBalances(
            accounts: [account], entries: noTransactions, funds: [first, second],
            movements: context.fetch(FetchDescriptor<FundMovement>())
        ).snapshot(for: account)
        #expect(beforeExpense.actual.minorUnits == 10_000)
        #expect(beforeExpense.unreserved.minorUnits == 6_000)
        var expense = LedgerDraft(kind: .expense, accountID: account.id, day: tomorrow)
        expense.amount = "40"
        try expense.save(locale: locale, today: tomorrow, in: context)
    }

    let reopened = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(reopened)
    let balances = try FundBalances(
        accounts: context.fetch(FetchDescriptor<CashAccount>()),
        entries: context.fetch(FetchDescriptor<LedgerEntry>()),
        funds: context.fetch(FetchDescriptor<SavingsFund>()),
        movements: context.fetch(FetchDescriptor<FundMovement>()))
    let final = try balances.totals(for: .eur)
    #expect(balances.movements.count == 2)
    #expect(balances.entries.count == 1)
    #expect(final.actual.minorUnits == 6_000)
    #expect(final.reserved.minorUnits == 4_000)
    #expect(final.unreserved.minorUnits == 2_000)
}
