import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func payrollHistorySeparatesReceivedIncomeFromClosedPeriodComparisons() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let employerID = UUID()
    let accountID = UUID()
    let prior = day.addingTimeInterval(-86_400)
    func payment(_ date: Date, _ net: Int64) -> (PayrollReceipt, LedgerEntry) {
        let deposit = LedgerEntry(
            id: UUID(), kind: .income, accountID: accountID, destinationID: nil,
            amount: net, receivedAmount: nil, transferFee: 0, day: date, name: nil,
            category: nil, note: nil, employerID: nil)
        let receipt = PayrollReceipt(
            employerID: employerID,
            details: PayrollDetails(
                currency: .eur, receivedDay: date, periodStart: nil, periodEnd: nil, net: net,
                gross: net + 1_000, paye: 1_000, usc: nil, prsi: nil, otherDeductions: nil,
                expectedNet: nil, reference: nil, note: nil))
        receipt.attachPayment(deposit.id, ownsEntry: true)
        return (receipt, deposit)
    }

    let partial = payment(prior, 10_000)
    let final = payment(day, 45_000)
    let reversed = payment(day, 4_000)
    reversed.1.reverse()
    let forecast = try PayrollPeriodEstimate(
        shifts: [], deductions: [], currency: .eur, addition: 50_000)
    let period = try PayrollPeriod(
        employerID: employerID, dates: PayrollPeriodDates(start: prior, cutoff: prior, payday: day),
        forecast: forecast, accountID: accountID)
    let links = [
        PayrollPeriodReceipt(receiptID: partial.0.id, periodID: period.id, isFinal: false),
        PayrollPeriodReceipt(receiptID: final.0.id, periodID: period.id, isFinal: true),
    ]
    let adjustments = [
        PayrollAdjustment(
            periodID: period.id, name: "Tips", units: 5_000, affectsNet: true, note: nil),
        PayrollAdjustment(
            periodID: period.id, name: "Gross only", units: 1_000, affectsNet: false, note: nil),
    ]
    let report = try PayrollHistory(
        currency: .eur, window: DateInterval(start: day, duration: 86_400),
        employerID: employerID, periods: [period], receipts: [partial.0, final.0, reversed.0],
        links: links, adjustments: adjustments, hours: [],
        entries: [partial.1, final.1, reversed.1])
    #expect(report.receiptCount == 1)
    #expect(report.comparedPeriods == 1)
    let sums = Dictionary(
        uniqueKeysWithValues: report.lines.map { ($0.metric, $0.amount.minorUnits) })
    #expect(sums[.receivedNet] == 45_000)
    #expect(sums[.paye] == 1_000)
    #expect(sums[.closedReceivedNet] == 55_000)
    #expect(sums[.difference] == 5_000)
    #expect(sums[.unexplained] == 0)
    #expect(report.adjustments.map(\.name) == ["Tips"])
    #expect(report.hours == nil)
}

@MainActor
@Test
func monthlyOutlookCountsPaidBillInstallmentAndReservedSavingsOnce() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let end = day.addingTimeInterval(86_400)
    let account = CashAccount(
        name: "Sample", kind: .bank, opening: Money(minorUnits: 1_000, currency: .eur),
        openingDay: day, colorKey: "forest")
    func posting(_ kind: LedgerKind, _ amount: Int64) -> LedgerEntry {
        LedgerEntry(
            id: UUID(), kind: kind, accountID: account.id, destinationID: nil,
            amount: amount, receivedAmount: nil, transferFee: 0, day: day, name: nil,
            category: nil, note: nil, employerID: nil)
    }

    let income = posting(.income, 30_000)
    let paid = posting(.expense, 3_000)
    let fund = SavingsFund(
        accountID: account.id, name: "Sample fund", target: 20_000, deadline: nil,
        colorKey: "forest", iconName: "banknote")
    let reserve = FundMovement(
        id: UUID(), fundID: fund.id, minorUnits: 2_500, day: day, note: nil)
    let bill = BillPlan(
        name: "Sample bill", accountID: account.id, amount: 10_000, anchor: day,
        endDay: nil, recurrence: .once, method: .manual, category: nil)
    let installment = BillInstallment(
        id: UUID(), occurrenceKey: BillEvent.identity(planID: bill.id, scheduledDay: day),
        ledgerID: paid.id, amount: paid.amount, day: day)
    let activity = MonthlyPlanActivity(
        currency: .eur, window: DateInterval(start: day, end: end), accounts: [account],
        entries: [income, paid], assignments: [], billEvents: [], billInstallments: [installment],
        funds: [fund], movements: [reserve])
    let budget = MonthlyBudget(
        month: day, currency: .eur, essential: 2_000, discretionary: 0, savings: 5_000)
    let forecast = ExpectedIncome(name: "Next", accountID: account.id, amount: 5_000, dueDay: day)
    let undated = ExpectedIncome(name: "Undated", accountID: account.id, amount: 9_000, dueDay: nil)
    let outlook = try MonthlyBudgetOutlook(
        activity: activity,
        pendingBills: BillOccurrence.pending(
            plans: [bill], events: [], installments: [installment], before: end),
        expectations: [forecast, undated], payroll: [], links: [], receipts: [], plan: budget,
        today: day)
    #expect(outlook.postedOutflows.minorUnits == 3_000)
    #expect(outlook.unpaidBills.minorUnits == 7_000)
    #expect(outlook.remainingSpending.minorUnits == 2_000)
    #expect(outlook.remainingSavings.minorUnits == 2_500)
    #expect(outlook.datedReceipts.minorUnits == 5_000)
    #expect(outlook.afterSavings.minorUnits == 18_000)
}

@MainActor
@Test
func historicalBalancesExcludeLaterAccountsAndKeepContributionsSeparate() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let tomorrow = day.addingTimeInterval(86_400)
    let current = CashAccount(
        name: "Sample", kind: .bank, opening: Money(minorUnits: 9_000, currency: .eur),
        openingDay: day, colorKey: "forest")
    let future = CashAccount(
        name: "Later account", kind: .bank, opening: Money(minorUnits: 20_000, currency: .eur),
        openingDay: tomorrow, colorKey: "forest")
    let fund = SavingsFund(
        accountID: current.id, name: "Sample fund", target: 20_000, deadline: nil,
        colorKey: "forest", iconName: "banknote")
    let balances = FundBalances(
        accounts: [current, future], entries: [], funds: [fund],
        movements: [
            FundMovement(id: UUID(), fundID: fund.id, minorUnits: 2_000, day: day, note: nil),
            FundMovement(id: UUID(), fundID: fund.id, minorUnits: -500, day: tomorrow, note: nil),
        ])
    let asOf = try balances.totals(for: .eur, through: day)
    #expect(asOf.actual.minorUnits == 9_000)
    #expect(asOf.reserved.minorUnits == 2_000)
    #expect(asOf.unreserved.minorUnits == 7_000)
    #expect(
        try balances.netContributions(for: .eur, during: DateInterval(start: day, end: tomorrow))
            .minorUnits == 2_000)
}

@MainActor
@Test
func pausingBillsPreservesInstallmentsAndTheOriginalSchedule() throws {
    let schema = Schema(versionedSchema: NummusSchemaV13.self)
    let config = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let context = ModelContext(try ModelContainer(for: schema, configurations: [config]))
    let day = Date(timeIntervalSince1970: 864_000)
    let second = day.addingTimeInterval(604_800)
    let third = second.addingTimeInterval(604_800)
    let end = third.addingTimeInterval(86_400)
    let plan = BillPlan(
        name: "Sample bill", accountID: UUID(), amount: 10_000, anchor: day,
        endDay: nil, recurrence: .weekly, method: .manual, category: nil)
    let installment = BillInstallment(
        id: UUID(), occurrenceKey: BillEvent.identity(planID: plan.id, scheduledDay: second),
        ledgerID: UUID(), amount: 2_000, day: second)
    context.insert(plan)
    context.insert(installment)
    try context.save()

    #expect(
        try BillOccurrence.pause(plan, from: day, through: second, today: day, in: context) == 1)
    #expect(
        try BillOccurrence.pause(plan, from: day, through: second, today: day, in: context) == 0)
    let events = try context.fetch(FetchDescriptor<BillEvent>())
    let items = BillOccurrence.make(
        plans: [plan], events: events, installments: [installment],
        in: DateInterval(start: day, end: end))
    #expect(items.map(\.scheduledDay) == [day, second, third])
    #expect(items.map(\.remaining) == [0, 8_000, 10_000])
    #expect(try context.fetchCount(FetchDescriptor<LedgerEntry>()) == 0)
}
