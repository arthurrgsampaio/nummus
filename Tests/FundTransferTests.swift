import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func crossCurrencyFundTransferPostsOnceAndCanBeReversedFromFunds() throws {
    let schema = Schema(versionedSchema: NummusSchemaV12.self)
    let configuration = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = ModelContext(container)
    let day = Date(timeIntervalSince1970: 864_000)
    let sender = CashAccount(
        name: "Sample A", kind: .bank, opening: Money(minorUnits: 10_000, currency: .eur),
        openingDay: day, colorKey: "forest")
    let holding = CashAccount(
        name: "Sample B", kind: .bank, opening: Money(minorUnits: 0, currency: .gbp),
        openingDay: day, colorKey: "forest")
    let fund = SavingsFund(
        accountID: holding.id, name: "Sample fund", target: 3_000, deadline: nil,
        colorKey: "forest", iconName: "folder")
    context.insert(sender)
    context.insert(holding)
    context.insert(fund)
    try context.save()
    var draft = FundMovementDraft(isWithdrawal: false, day: day)
    draft.amount = "15"
    draft.counterpartID = sender.id
    draft.counterpartAmount = "18"
    draft.transferFee = "1"
    let locale = Locale(identifier: "en_IE")
    try draft.save(to: fund, today: day, locale: locale, in: context)
    try draft.save(to: fund, today: day, locale: locale, in: context)
    let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
    let movements = try context.fetch(FetchDescriptor<FundMovement>())
    let link = try #require(context.fetch(FetchDescriptor<FundTransfer>()).first)
    let entry = try #require(entries.first)
    let movement = try #require(movements.first)
    let balances = FundBalances(
        accounts: [sender, holding], entries: entries, funds: [fund], movements: movements)
    #expect(entries.count == 1)
    #expect(movements.count == 1)
    #expect(try balances.snapshot(for: sender).actual.minorUnits == 8_100)
    #expect(try balances.snapshot(for: holding).actual.minorUnits == 1_500)
    #expect(try balances.snapshot(for: holding).unreserved.minorUnits == 0)
    #expect(throws: LedgerIssue.fundTransfer) { try LedgerDraft.reverse(entry, in: context) }
    try link.reverse(movement, in: context)
    try link.reverse(movement, in: context)
    #expect(entry.reversedAt != nil)
    #expect(try sender.balance(entries: entries).minorUnits == 10_000)
    #expect(
        try fund.reserved(currency: .gbp, movements: context.fetch(FetchDescriptor<FundMovement>()))
            .minorUnits == 0)
    #expect(try context.fetchCount(FetchDescriptor<FundMovement>()) == 2)
}
