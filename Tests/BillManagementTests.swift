import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func scheduleRevisionKeepsMonthEndCadenceAndEarlierBillHistory() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("bills.store")
    let january = civilDay(2026, 1, 31)
    let february = civilDay(2026, 2, 28)
    let march = civilDay(2026, 3, 31)
    let april = civilDay(2026, 4, 1)
    let accountID = UUID()

    do {
        let schema = Schema(versionedSchema: NummusSchemaV10.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let plan = BillPlan(
            name: "Sample bill", accountID: accountID, amount: 900, anchor: january,
            endDay: nil, recurrence: .monthly, method: .manual, category: "Sample category")
        context.insert(plan)
        let paid = BillEvent(planID: plan.id, scheduledDay: january)
        paid.setPayment(UUID())
        context.insert(paid)
        try context.save()
    }

    let container = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(container)
    let plan = try #require(context.fetch(FetchDescriptor<BillPlan>()).first)
    #expect(throws: BillIssue.revisionConflicts) {
        try BillScheduleRevision.add(
            to: plan, effectiveDay: january, today: january, name: "New bill",
            amount: 1_200, method: .directDebit, category: nil, in: context)
    }
    try BillScheduleRevision.add(
        to: plan, effectiveDay: february, today: january, name: "New bill",
        amount: 1_200, method: .directDebit, category: nil, in: context)
    let window = DateInterval(start: january, end: april)
    let occurrences = try BillOccurrence.make(
        plans: [plan], events: context.fetch(FetchDescriptor<BillEvent>()),
        revisions: context.fetch(FetchDescriptor<BillScheduleRevision>()), in: window)
    #expect(occurrences.map(\.day) == [january, february, march])
    #expect(occurrences.map(\.amount) == [900, 1_200, 1_200])
    #expect(occurrences.first?.isPaid == true)
    #expect(occurrences.last?.method == .directDebit)
    #expect(occurrences.last?.category == nil)
}

@MainActor
@Test
func reminderAndCashFlowIgnorePaidBillsAndKeepOverdueInTheProjection() throws {
    let today = civilDay(2026, 12, 12)
    let yesterday = civilDay(2026, 12, 11)
    let due = civilDay(2026, 12, 15)
    let paidDay = civilDay(2026, 12, 14)
    let end = civilDay(2026, 12, 30)
    let account = CashAccount(
        name: "Sample", kind: .bank, opening: Money(minorUnits: 1_000, currency: .eur),
        openingDay: yesterday, colorKey: "forest")
    func bill(day: Date, amount: Int64) -> BillPlan {
        BillPlan(
            name: "Sample bill", accountID: account.id, amount: amount, anchor: day,
            endDay: nil, recurrence: .once, method: .directDebit, category: nil)
    }
    let overdue = bill(day: yesterday, amount: 800)
    let upcoming = bill(day: due, amount: 700)
    let paid = bill(day: paidDay, amount: 700)
    let event = BillEvent(planID: paid.id, scheduledDay: paidDay)
    event.setPayment(UUID())
    let open = BillOccurrence.pending(
        plans: [overdue, upcoming, paid], events: [event], before: end)
    let reminders = [overdue, upcoming, paid].map {
        BillReminder(planID: $0.id, leadDays: 2, minuteOfDay: 540, followsUp: true)
    }
    let schedule = BillReminderSchedule.make(
        open: open, reminders: reminders, now: today, today: today, end: end, timeZone: .gmt)
    #expect(schedule.first?.date == civilDay(2026, 12, 13).addingTimeInterval(32_400))
    #expect(schedule.first?.method == .directDebit)
    #expect(schedule.contains { $0.occurrenceID == event.key } == false)

    let flow = try BillCashFlow(
        account: account, opening: Money(minorUnits: 1_000, currency: .eur),
        pending: open, today: today, end: end)
    #expect(flow.points.first?.unreserved.minorUnits == 200)
    #expect(flow.firstShortfall?.day == due)
    #expect(flow.points.last?.unreserved.minorUnits == -500)
}

private func civilDay(_ year: Int, _ month: Int, _ day: Int) -> Date {
    LedgerDates.calendar.date(from: DateComponents(year: year, month: month, day: day))!
}
