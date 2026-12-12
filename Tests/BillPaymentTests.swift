import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func billPaymentPostsOnceAndReturnsToForecastAfterReversal() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("bills.store")
    let calendar = LedgerDates.calendar
    let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 12)))
    let nextDay = try #require(calendar.date(byAdding: .day, value: 1, to: day))
    let locale = Locale(identifier: "en_IE")
    let window = try #require(calendar.dateInterval(of: .month, for: day))
    let accountID: UUID

    do {
        let oldSchema = Schema(versionedSchema: NummusSchemaV7.self)
        let configuration = ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none)
        let old = try ModelContainer(for: oldSchema, configurations: [configuration])
        let context = ModelContext(old)
        let account = CashAccount(
            name: "Sample", kind: .bank,
            opening: Money(minorUnits: 10_000, currency: .eur), openingDay: day, colorKey: "forest")
        accountID = account.id
        context.insert(account)
        try context.save()
    }

    do {
        let container = try NummusStore.makeContainer(storeURL: url)
        let context = ModelContext(container)
        let account = try #require(context.fetch(FetchDescriptor<CashAccount>()).first)
        #expect(account.id == accountID)
        let plan = BillPlan(
            name: "Sample bill", accountID: accountID, amount: 2_500, anchor: day,
            endDay: nil, recurrence: .monthly, method: .directDebit, category: nil)
        context.insert(plan)
        try context.save()

        let due = try #require(BillOccurrence.make(plans: [plan], events: [], in: window).first)
        #expect(due.isOpen)
        #expect(try context.fetch(FetchDescriptor<LedgerEntry>()).isEmpty)
        try due.change(day: nextDay, amount: Money(minorUnits: 3_000, currency: .eur), in: context)
        let events = try context.fetch(FetchDescriptor<BillEvent>())
        let revised = try #require(
            BillOccurrence.make(plans: [plan], events: events, in: window).first)
        #expect(revised.id == due.id)
        #expect(revised.day == nextDay)
        #expect(revised.amount == 3_000)

        try revised.recordPayment(
            amount: "32", on: nextDay, accountID: accountID, locale: locale,
            today: nextDay, in: context)
        try revised.recordPayment(
            amount: "32", on: nextDay, accountID: accountID, locale: locale,
            today: nextDay, in: context)
        let posted = try context.fetch(FetchDescriptor<LedgerEntry>())
        #expect(posted.count == 1)
        #expect(try account.balance(entries: posted).minorUnits == 6_800)
        let expense = try #require(posted.first)
        #expect(throws: LedgerIssue.billPayment) { try LedgerDraft.reverse(expense, in: context) }
    }

    let reopened = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(reopened)
    let plans = try context.fetch(FetchDescriptor<BillPlan>())
    let events = try context.fetch(FetchDescriptor<BillEvent>())
    let account = try #require(context.fetch(FetchDescriptor<CashAccount>()).first)
    let paid = try #require(BillOccurrence.make(plans: plans, events: events, in: window).first)
    #expect(paid.isPaid)
    try paid.reversePayment(in: context)
    let posted = try context.fetch(FetchDescriptor<LedgerEntry>())
    #expect(posted.first?.reversedAt != nil)
    #expect(try account.balance(entries: posted).minorUnits == 10_000)
    let unpaid = try #require(BillOccurrence.make(plans: plans, events: events, in: window).first)
    #expect(unpaid.isOpen)
    #expect(unpaid.amount == 3_000)
    try unpaid.setSkipped(true, in: context)
    #expect(BillOccurrence.make(plans: plans, events: events, in: window).first?.isSkipped == true)
}
