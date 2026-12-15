import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func installmentOnlyPostsOnceAndForecastsTheRemainingBill() throws {
    let container = try financeContainer()
    let context = ModelContext(container)
    let today = financialTestDay
    let end = today.addingTimeInterval(86_400)
    let locale = Locale(identifier: "en_IE")
    let account = sampleAccount()
    let plan = BillPlan(
        name: "Sample bill", accountID: account.id, amount: 4_000, anchor: today,
        endDay: nil, recurrence: .once, method: .manual, category: nil)
    context.insert(account)
    context.insert(plan)
    try context.save()

    func current() throws -> BillOccurrence {
        try #require(
            BillOccurrence.make(
                plans: [plan], events: context.fetch(FetchDescriptor<BillEvent>()),
                installments: context.fetch(FetchDescriptor<BillInstallment>()),
                in: DateInterval(start: today, end: end)
            ).first)
    }
    let initial = try current()
    let installment = UUID()
    for _ in 0..<2 {
        try initial.recordPayment(
            amount: "15", on: today, accountID: account.id, locale: locale, today: today,
            in: context, installmentID: installment)
    }
    let partial = try current()
    #expect(partial.remaining == 2_500)
    #expect(try context.fetchCount(FetchDescriptor<LedgerEntry>()) == 1)
    let posted = try #require(context.fetch(FetchDescriptor<LedgerEntry>()).first)
    #expect(throws: LedgerIssue.billPayment) { try LedgerDraft.reverse(posted, in: context) }
    #expect(throws: BillIssue.invalidInstallment) {
        try initial.recordPayment(
            amount: "25", on: today, accountID: account.id, locale: locale, today: today,
            in: context, installmentID: UUID())
    }
    try partial.recordPayment(
        amount: "24", on: today, accountID: account.id, locale: locale, today: today, in: context)
    let closed = try current()
    #expect(closed.isPaid)
    #expect(closed.remaining == 0)
    try closed.reversePayment(in: context)
    #expect(try current().remaining == 2_500)
    try partial.reverseInstallment(installment, in: context)
    #expect(try current().remaining == 4_000)
    #expect(
        try account.balance(entries: context.fetch(FetchDescriptor<LedgerEntry>())).minorUnits
            == 10_000)
}

@MainActor
@Test
func expectedIncomeMatchesOnceAndReversalKeepsAnExistingDeposit() throws {
    let container = try financeContainer()
    let context = ModelContext(container)
    let account = sampleAccount()
    let today = financialTestDay
    let locale = Locale(identifier: "en_IE")
    let expectation = ExpectedIncome(
        name: "Sample", accountID: account.id, amount: 2_000, dueDay: today)
    let another = ExpectedIncome(name: "Other", accountID: account.id, amount: 1_900, dueDay: nil)
    context.insert(account)
    context.insert(expectation)
    context.insert(another)
    try context.save()

    #expect(
        try account.balance(entries: context.fetch(FetchDescriptor<LedgerEntry>())).minorUnits
            == 10_000)
    var draft = LedgerDraft(kind: .income, accountID: account.id, day: today)
    draft.amount = "19"
    try draft.save(locale: locale, today: today, in: context)
    let posted = try #require(context.fetch(FetchDescriptor<LedgerEntry>()).first)
    #expect(throws: ExpectedIncomeIssue.existingIncome) {
        try expectation.receive(
            amount: 1_900, day: today, today: today, locale: locale, in: context)
    }
    try expectation.receive(
        amount: 1_900, day: today, using: posted, today: today, locale: locale, in: context)
    #expect(throws: ExpectedIncomeIssue.invalidMatch) {
        try another.receive(
            amount: 1_900, day: today, using: posted, today: today, locale: locale, in: context)
    }
    #expect(throws: LedgerIssue.expectedIncomePayment) {
        try LedgerDraft.reverse(posted, in: context)
    }
    #expect(try context.fetchCount(FetchDescriptor<LedgerEntry>()) == 1)
    try expectation.reverse(in: context)
    #expect(expectation.isReceived == false)
    #expect(posted.reversedAt == nil)
    #expect(
        try account.balance(entries: context.fetch(FetchDescriptor<LedgerEntry>())).minorUnits
            == 11_900)
}

@MainActor
@Test
func expectedIncomeDoesNotHideAnEarlierExpenseOnTheSameDay() throws {
    let today = financialTestDay
    let end = today.addingTimeInterval(86_400)
    let account = sampleAccount()
    let plan = BillPlan(
        name: "Sample", accountID: account.id, amount: 900, anchor: today,
        endDay: nil, recurrence: .once, method: .manual, category: nil)
    let pending = BillOccurrence.pending(plans: [plan], events: [], before: end)
    let forecast = try BillCashFlow(
        account: account, opening: Money(minorUnits: 200, currency: .eur), pending: pending,
        today: today, end: end,
        expected: [
            ExpectedIncome(name: "Dated", accountID: account.id, amount: 1_000, dueDay: today),
            ExpectedIncome(name: "Undated", accountID: account.id, amount: 2_000, dueDay: nil),
        ])
    #expect(forecast.firstShortfall?.lowest.minorUnits == -700)
    #expect(forecast.points.last?.unreserved.minorUnits == 300)
    #expect(forecast.receipts.map(\.name) == ["Dated"])
}

@MainActor
@Test
func moneyReportSeparatesFeesAndEscapesUserSuppliedCSVFields() throws {
    let today = financialTestDay
    let account = sampleAccount()
    let other = CashAccount(
        name: "Sample UK", kind: .bank, opening: Money(minorUnits: 0, currency: .gbp),
        openingDay: today, colorKey: "forest")
    func row(
        _ kind: LedgerKind, amount: Int64, fee: Int64 = 0, name: String? = nil,
        accountID: UUID? = nil
    ) -> LedgerEntry {
        LedgerEntry(
            id: UUID(), kind: kind, accountID: accountID ?? account.id,
            destinationID: kind == .transfer ? other.id : nil, amount: amount,
            receivedAmount: kind == .transfer ? amount : nil, transferFee: fee, day: today,
            name: name, category: nil, note: nil, employerID: nil)
    }
    let reversed = row(.income, amount: 1_000)
    reversed.reverse()
    let report = MoneyReport(
        currency: .eur, window: DateInterval(start: today, end: today.addingTimeInterval(86_400)),
        accountID: nil, accounts: [account, other],
        entries: [
            row(.income, amount: 2_000, name: "=Example,\"Sample\""),
            row(.expense, amount: 200), row(.transfer, amount: 500, fee: 100),
            row(.adjustment, amount: 500), reversed, row(.income, amount: 900, accountID: other.id),
        ],
        employerByID: [:], matchedEmployerByLedger: [:])
    #expect(try report.total(.income).minorUnits == 2_000)
    #expect(try report.total(.transferFee).minorUnits == -100)
    #expect(try report.total().minorUnits == 1_700)
    #expect(report.items.count == 3)
    #expect(report.csv().contains("\"'=Example,\"\"Sample\"\"\""))
    #expect(report.csv().contains(",EUR,20,"))
}

@MainActor
@Test
func variableSpendingPreservesTheExactTargetAfterSubtractingPostedSpending() throws {
    let calendar = LedgerDates.calendar
    let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 29)))
    let month = try #require(calendar.dateInterval(of: .month, for: today))
    let budget = MonthlyBudget(
        month: month.start, currency: .eur, essential: 2_500,
        discretionary: 1_000, savings: 2_000)
    let byDay = try BudgetSpendingScenario.make(
        for: .eur, plans: [budget], today: today, end: month.end
    ) { _, bucket in
        Money(minorUnits: bucket == .essential ? 2_000 : 999, currency: .eur)
    }
    #expect(byDay.count == 3)
    #expect(byDay[today]?.minorUnits == 167)
    #expect(
        try Money.total(minorUnits: byDay.values.map(\.minorUnits), currency: .eur).minorUnits
            == 501)
    let flow = try BillCashFlow(
        account: sampleAccount(), opening: Money(minorUnits: 500, currency: .eur),
        pending: [], today: today, end: month.end, variableSpending: byDay)
    #expect(flow.points.last?.unreserved.minorUnits == -1)
    #expect(flow.modeledSpending.minorUnits == 501)
}

@MainActor
@Test
func cadenceChangePartitionsTheScheduleAndCopiesItsReminder() throws {
    let container = try financeContainer()
    let context = ModelContext(container)
    let day = financialTestDay
    let start = day.addingTimeInterval(3 * 86_400)
    let end = day.addingTimeInterval(19 * 86_400)
    let plan = BillPlan(
        name: "Sample", accountID: UUID(), amount: 1_500, anchor: day, endDay: nil,
        recurrence: .weekly, method: .manual, category: nil)
    context.insert(plan)
    context.insert(BillReminder(planID: plan.id, leadDays: 2, minuteOfDay: 540, followsUp: true))
    try context.save()
    try BillCadenceChange.replace(
        plan, from: start, recurrence: .fortnightly, today: day, in: context)
    let bills = try BillOccurrence.pending(
        plans: context.fetch(FetchDescriptor<BillPlan>()), events: [], before: end)
    #expect(bills.map(\.day) == [day, start, start.addingTimeInterval(14 * 86_400)])
    #expect(bills.first?.plan.id == plan.id)
    #expect(bills.last?.plan.id != plan.id)
    #expect(try context.fetchCount(FetchDescriptor<BillReminder>()) == 2)
}

private var financialTestDay: Date { Date(timeIntervalSince1970: 86_400) }

private func sampleAccount() -> CashAccount {
    CashAccount(
        name: "Sample bank", kind: .bank, opening: Money(minorUnits: 10_000, currency: .eur),
        openingDay: financialTestDay, colorKey: "forest")
}

@MainActor
private func financeContainer() throws -> ModelContainer {
    let schema = Schema(versionedSchema: NummusSchemaV14.self)
    let configuration = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    return try ModelContainer(for: schema, configurations: [configuration])
}
