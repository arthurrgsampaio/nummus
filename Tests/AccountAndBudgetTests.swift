import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func accountDeletionPreservesTransferHistoryAndArchiveCanBeReversed() throws {
    let schema = Schema(versionedSchema: NummusSchemaV10.self)
    let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = ModelContext(container)
    let day = Date(timeIntervalSince1970: 86_400)
    let locale = Locale(identifier: "en_IE")
    let source = sampleAccount(currency: .eur, day: day)
    let destination = sampleAccount(currency: .eur, day: day)
    let unused = sampleAccount(currency: .eur, day: day)
    context.insert(source)
    context.insert(destination)
    context.insert(unused)
    try context.save()
    try AccountArchive.deleteUnused(unused, in: context)
    #expect(try context.fetchCount(FetchDescriptor<CashAccount>()) == 2)

    var transfer = LedgerDraft(kind: .transfer, accountID: source.id, day: day)
    transfer.destinationID = destination.id
    transfer.amount = "10"
    try transfer.save(locale: locale, today: day, in: context)
    let entry = try #require(context.fetch(FetchDescriptor<LedgerEntry>()).first)
    try LedgerDraft.reverse(entry, in: context)
    #expect(throws: LedgerIssue.accountHasHistory) {
        try AccountArchive.deleteUnused(destination, in: context)
    }

    try AccountArchive.setArchived(true, accountID: destination.id, in: context)
    try context.save()
    var expense = LedgerDraft(kind: .expense, accountID: destination.id, day: day)
    expense.amount = "3"
    #expect(throws: LedgerIssue.archivedAccount) {
        try expense.save(locale: locale, today: day, in: context)
    }
    try AccountArchive.setArchived(false, accountID: destination.id, in: context)
    try context.save()
    try expense.save(locale: locale, today: day, in: context)
    #expect(
        try destination.balance(entries: context.fetch(FetchDescriptor<LedgerEntry>())).minorUnits
            == 9_700)
}

@MainActor
@Test
func monthlyPlanCountsExpensesAndNetReservationsOnlyOnce() throws {
    let schema = Schema(versionedSchema: NummusSchemaV10.self)
    let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = ModelContext(container)
    let start = Date(timeIntervalSince1970: 0)
    let end = start.addingTimeInterval(31 * 86_400)
    let euro = sampleAccount(currency: .eur, day: start)
    let sterling = sampleAccount(currency: .gbp, day: start)

    func expense(_ amount: Int64, account: CashAccount, day: Date) -> LedgerEntry {
        LedgerEntry(
            id: UUID(), kind: .expense, accountID: account.id, destinationID: nil,
            amount: amount, receivedAmount: nil, transferFee: 0, day: day, name: nil,
            category: nil, note: nil, employerID: nil)
    }

    let essential = expense(800, account: euro, day: start)
    let misc = expense(200, account: euro, day: start)
    let reversed = expense(500, account: euro, day: start)
    reversed.reverse()
    let bill = expense(3_000, account: euro, day: start)
    let event = BillEvent(planID: UUID(), scheduledDay: start)
    event.setPayment(bill.id)
    try SpendingAssignment.assign(.essential, to: essential.id, in: context)
    try context.save()

    let fund = SavingsFund(
        accountID: euro.id, name: "Sample goal", target: 5_000,
        deadline: nil, colorKey: "forest", iconName: "shield")
    let activity = try MonthlyPlanActivity(
        currency: .eur, window: DateInterval(start: start, end: end),
        accounts: [euro, sterling],
        entries: [
            essential, misc, reversed, bill, expense(200, account: euro, day: end),
            expense(300, account: sterling, day: start),
        ],
        assignments: context.fetch(FetchDescriptor<SpendingAssignment>()),
        billEvents: [event], funds: [fund],
        movements: [
            FundMovement(id: UUID(), fundID: fund.id, minorUnits: 1_000, day: start, note: nil),
            FundMovement(id: UUID(), fundID: fund.id, minorUnits: -300, day: start, note: nil),
            FundMovement(id: UUID(), fundID: fund.id, minorUnits: 200, day: end, note: nil),
        ])
    #expect(try activity.spending(.essential).minorUnits == 800)
    #expect(try activity.spending(nil).minorUnits == 200)
    #expect(try activity.netContributions().minorUnits == 700)
}

private func sampleAccount(currency: Currency, day: Date) -> CashAccount {
    CashAccount(
        name: "Sample bank", kind: .bank, opening: Money(minorUnits: 10_000, currency: currency),
        openingDay: day, colorKey: "forest")
}
