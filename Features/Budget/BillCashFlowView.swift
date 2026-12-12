import Charts
import NummusCore
import SwiftData
import SwiftUI

struct BillCashFlow {
    struct Point: Identifiable {
        let day: Date
        let unreserved: Money
        let lowest: Money
        var id: Date { day }
    }

    struct Receipt: Identifiable {
        let id: UUID
        let name: String
        let accountID: UUID
        let dueDay: Date
        let amount: Int64
    }

    let points: [Point]
    let bills: [BillOccurrence]
    let receipts: [Receipt]
    let modeledSpending: Money
    let conservativeHeadroom: Money
    let projectedHeadroom: Money

    var firstShortfall: Point? { points.first { $0.lowest.minorUnits < 0 } }

    init(
        account: CashAccount, opening: Money, pending: [BillOccurrence], today: Date, end: Date,
        expected: [ExpectedIncome] = [], payroll: [Receipt] = [],
        variableSpending: [Date: Money] = [:]
    )
        throws
    {
        let calendar = LedgerDates.calendar
        bills = pending.filter { $0.plan.accountID == account.id && $0.isOpen && $0.day < end }
        let byDay = Dictionary(grouping: bills) { max(today, $0.day) }
        let manual = expected.filter(\.isOpen).compactMap { entry in
            entry.dueDay.map {
                Receipt(
                    id: entry.id, name: entry.name, accountID: entry.accountID, dueDay: $0,
                    amount: entry.amount)
            }
        }
        receipts = (manual + payroll).filter {
            $0.accountID == account.id && $0.dueDay >= today && $0.dueDay < end
        }
        .sorted { ($0.dueDay, $0.name) < ($1.dueDay, $1.name) }
        let receiptsByDay = Dictionary(grouping: receipts, by: \.dueDay)
        let spending = variableSpending.filter { $0.key >= today && $0.key < end }
        guard spending.values.allSatisfy({ $0.currency == opening.currency }) else {
            throw MoneyError.currencyMismatch
        }
        modeledSpending = try Money.total(
            minorUnits: spending.values.map(\.minorUnits), currency: opening.currency)
        var balance = opening
        var conservative = opening
        var projectedMinimum = opening.minorUnits
        var timeline: [Point] = []
        var day = today
        while day < end {
            let outflows =
                (byDay[day] ?? []).map { -$0.remaining }
                + (spending[day].map { [-$0.minorUnits] } ?? [])
            if !outflows.isEmpty {
                balance = try Money.total(
                    minorUnits: [balance.minorUnits] + outflows, currency: balance.currency)
                conservative = try Money.total(
                    minorUnits: [conservative.minorUnits] + outflows, currency: opening.currency)
            }
            let afterOutflows = balance
            projectedMinimum = min(projectedMinimum, afterOutflows.minorUnits)
            if let incoming = receiptsByDay[day] {
                balance = try Money.total(
                    minorUnits: [balance.minorUnits] + incoming.map(\.amount),
                    currency: balance.currency)
            }
            timeline.append(Point(day: day, unreserved: balance, lowest: afterOutflows))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        points = timeline
        conservativeHeadroom = Money(
            minorUnits: max(0, conservative.minorUnits), currency: opening.currency)
        projectedHeadroom = Money(minorUnits: max(0, projectedMinimum), currency: opening.currency)
    }
}
struct BillCashFlowView: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedID: UUID?
    @State private var spendingAccountID: UUID?
    @State private var includesExpected = false
    @State private var includesSpending = false
    @Query private var expectations: [ExpectedIncome]
    @Query private var budgets: [MonthlyBudget]
    @Query private var assignments: [SpendingAssignment]
    @Query private var billEvents: [BillEvent]
    @Query private var installments: [BillInstallment]
    @Query private var payroll: [PayrollPeriod]
    @Query private var payrollLinks: [PayrollPeriodReceipt]
    @Query private var payrollReceipts: [PayrollReceipt]
    @Query private var employers: [Employer]

    let balances: FundBalances
    let pending: [BillOccurrence]
    let today: Date
    let end: Date

    init(
        balances: FundBalances, pending: [BillOccurrence], today: Date, end: Date,
        accountID: UUID? = nil
    ) {
        self.balances = balances
        self.pending = pending
        self.today = today
        self.end = end
        _selectedID = State(initialValue: balances.accounts.first { $0.id == accountID }?.id)
    }

    var body: some View {
        List {
            if !balances.accounts.isEmpty {
                Picker("Account", selection: $selectedID) {
                    Text("All accounts").tag(UUID?.none)
                    ForEach(balances.accounts) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            if let account = balances.accounts.first(where: { $0.id == selectedID }) {
                if expectations.contains(where: { $0.isOpen && $0.accountID == account.id })
                    || payroll.contains(where: {
                        $0.accountID == account.id && $0.cancelledAt == nil
                    })
                {
                    Toggle("Include dated expected income", isOn: $includesExpected)
                }
                if budgets.contains(where: {
                    $0.currencyCode == account.currencyCode && $0.month < end
                }) {
                    Toggle("Model remaining spending", isOn: $includesSpending)
                }
                if let opening = try? balances.snapshot(for: account).unreserved,
                    let flow = try? forecast(
                        for: account, opening: opening, modelSpending: includesSpending),
                    let closing = flow.points.last
                {
                    forecast(flow, opening: opening, closing: closing)
                } else {
                    Text("Projection unavailable")
                }
            } else if !balances.accounts.isEmpty {
                Toggle("Include dated expected income", isOn: $includesExpected)
                if !spendingAccounts.isEmpty {
                    Picker("Model spending in", selection: $spendingAccountID) {
                        Text("No modeled spending").tag(UUID?.none)
                        ForEach(spendingAccounts) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                ForEach(currencies, id: \.self) { currency in
                    if let summary = try? combined(for: currency) {
                        CombinedCashFlowSection(summary: summary)
                    } else {
                        Text("\(currency.rawValue) forecast unavailable")
                    }
                }
            }
        }
        .navigationTitle("Bill cash flow")
    }

    private var currencies: [Currency] {
        Set(balances.accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
    }

    private var spendingAccounts: [CashAccount] {
        balances.accounts.filter { account in
            budgets.contains { $0.currencyCode == account.currencyCode && $0.month < end }
        }
    }

    private func combined(for currency: Currency) throws -> CombinedCashFlow {
        let accounts = try balances.accounts.filter { $0.currency == currency }.map { account in
            let opening = try balances.snapshot(for: account).unreserved
            let flow = try forecast(
                for: account, opening: opening, modelSpending: account.id == spendingAccountID)
            return CombinedCashFlow.AccountFlow(account: account, opening: opening, flow: flow)
        }
        return try CombinedCashFlow(currency: currency, accounts: accounts)
    }

    private func forecast(for account: CashAccount, opening: Money, modelSpending: Bool) throws
        -> BillCashFlow
    {
        let spending: [Date: Money]
        if modelSpending {
            spending = try BudgetSpendingScenario.make(
                for: opening.currency, plans: budgets, today: today, end: end
            ) { window, bucket in
                let activity = MonthlyPlanActivity(
                    currency: opening.currency, window: window, accounts: balances.accounts,
                    entries: balances.entries, assignments: assignments, billEvents: billEvents,
                    billInstallments: installments, funds: balances.funds,
                    movements: balances.movements)
                return try activity.spending(bucket)
            }
        } else {
            spending = [:]
        }
        return try BillCashFlow(
            account: account, opening: opening, pending: pending, today: today, end: end,
            expected: includesExpected ? expectations : [],
            payroll: includesExpected ? payrollForecast(account: account) : [],
            variableSpending: spending)
    }

    private func payrollForecast(account: CashAccount) -> [BillCashFlow.Receipt] {
        payroll.compactMap { period in
            guard period.accountID == account.id, period.cancelledAt == nil,
                period.currency == account.currency,
                let estimate = period.expectedNet, let currency = account.currency
            else { return nil }
            let received = PayrollPeriods.received(
                for: period, links: payrollLinks, receipts: payrollReceipts)
            guard !received.contains(where: { $0.link.isFinal }),
                let paid = try? Money.total(
                    minorUnits: received.map { $0.receipt.net }, currency: currency),
                estimate > paid.minorUnits
            else { return nil }
            let name =
                employers.first(where: { $0.id == period.employerID })?.name
                ?? NummusLanguage.text("Payroll")
            return BillCashFlow.Receipt(
                id: period.id, name: name, accountID: account.id, dueDay: period.payday,
                amount: estimate - paid.minorUnits)
        }
    }

    private func forecast(_ flow: BillCashFlow, opening: Money, closing: BillCashFlow.Point)
        -> some View
    {
        let theme = NummusTheme(colorScheme: colorScheme)
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        return Group {
            Section {
                LabeledContent("Unreserved today", value: opening.displayText(locale: locale))
                LabeledContent("Projected on \(closing.day.formatted(style))") {
                    Text(closing.unreserved.displayText(locale: locale)).font(
                        .title2.bold().monospacedDigit())
                }
                if let shortfall = flow.firstShortfall {
                    LabeledContent("First shortfall") {
                        Text(shortfall.day.formatted(style)).foregroundStyle(theme.warning)
                    }
                    LabeledContent(
                        "Projected balance", value: shortfall.lowest.displayText(locale: locale)
                    )
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        "Overdue bills are applied today. Outflows come before expected receipts on the same day."
                    )
                    if includesExpected {
                        Text("Only dated expected income from today onward is included.")
                    }
                    if includesSpending {
                        Text(
                            "The scenario spreads the remaining essential and discretionary targets across the rest of each month, using this account. Savings targets and unclassified expenses are excluded from the modeled amounts."
                        )
                    }
                }
            }
            if includesSpending {
                Section {
                    LabeledContent(
                        "Current safe-to-spend estimate",
                        value: flow.conservativeHeadroom.displayText(locale: locale))
                    if includesExpected {
                        LabeledContent(
                            "Projected headroom",
                            value: flow.projectedHeadroom.displayText(locale: locale))
                    }
                } footer: {
                    Text(
                        "Current safe-to-spend excludes expected receipts. The estimate applies to this account and the selected horizon, using the bills and spending you entered."
                    )
                }
            }
            Section("Daily projection") {
                Chart {
                    RuleMark(y: .value("Zero", 0.0))
                        .foregroundStyle(.secondary)
                        .lineStyle(StrokeStyle(dash: [4, 4]))
                        .accessibilityHidden(true)
                    ForEach(flow.points) { point in
                        LineMark(
                            x: .value("Day", point.day),
                            y: .value(
                                "Unreserved",
                                NSDecimalNumber(decimal: point.unreserved.majorUnits).doubleValue)
                        )
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(theme.accent)
                        .accessibilityLabel(point.day.formatted(style))
                        .accessibilityValue(point.unreserved.displayText(locale: locale))
                    }
                }
                .frame(minHeight: 160)
            }
            if includesSpending {
                Section("Spending scenario") {
                    LabeledContent(
                        "Modeled outflows", value: flow.modeledSpending.displayText(locale: locale))
                }
            }
            if !flow.receipts.isEmpty {
                Section("Expected income included") {
                    ForEach(flow.receipts) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(
                                entry.name,
                                value: Money(minorUnits: entry.amount, currency: opening.currency)
                                    .displayText(locale: locale))
                            Text(entry.dueDay.formatted(style)).font(.subheadline).foregroundStyle(
                                .secondary)
                        }
                    }
                }
            }
            Section("Unpaid bills included") {
                if flow.bills.isEmpty { Text("No unpaid bills").foregroundStyle(.secondary) }
                ForEach(flow.bills) { bill in
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(
                            bill.name,
                            value: Money(minorUnits: bill.remaining, currency: opening.currency)
                                .displayText(locale: locale))
                        Text(bill.day.formatted(style)).font(.subheadline).foregroundStyle(
                            .secondary)
                    }
                }
            }
        }
    }
}
