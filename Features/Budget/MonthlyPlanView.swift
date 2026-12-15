import NummusCore
import SwiftData
import SwiftUI

struct MonthlyPlanView: View {
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query private var accounts: [CashAccount]
    @Query private var budgets: [MonthlyBudget]
    @Query private var entries: [LedgerEntry]
    @Query private var assignments: [SpendingAssignment]
    @Query private var billEvents: [BillEvent]
    @Query private var billPlans: [BillPlan]
    @Query private var billRevisions: [BillScheduleRevision]
    private var paymentSources = PaymentAgendaSources()
    @Query private var billInstallments: [BillInstallment]
    @Query private var funds: [SavingsFund]
    @Query private var movements: [FundMovement]
    @State private var selectedCurrency: Currency?
    @State private var showsEditor = false

    let window: DateInterval

    init(window: DateInterval) { self.window = window }

    var body: some View {
        List {
            if let currency {
                if currencies.count > 1 {
                    Picker(
                        "Currency",
                        selection: Binding(
                            get: { selectedCurrency ?? currency }, set: { selectedCurrency = $0 })
                    ) {
                        ForEach(currencies, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }
                summary(currency)
                Button("Edit plan") { showsEditor = true }
            }
        }
        .navigationTitle("Monthly plan")
        .sheet(isPresented: $showsEditor) {
            if let currency {
                NavigationStack {
                    MonthlyPlanEditor(
                        month: window.start, currency: currency,
                        existing: budget(for: currency, month: window.start),
                        defaults: priorBudget(for: currency), locale: locale)
                }
            }
        }
    }

    private var currencies: [Currency] {
        Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
    }

    private var currency: Currency? {
        selectedCurrency
            ?? (currencies.contains(reportingCurrency) ? reportingCurrency : currencies.first)
    }

    private func budget(for currency: Currency, month: Date) -> MonthlyBudget? {
        let key = MonthlyBudget.identity(month: month, currency: currency)
        return budgets.first { $0.key == key }
    }

    private func priorBudget(for currency: Currency) -> MonthlyBudget? {
        budgets.filter { $0.currencyCode == currency.rawValue && $0.month < window.start }
            .max { $0.month < $1.month }
    }

    private func summary(_ currency: Currency) -> some View {
        let saved = budget(for: currency, month: window.start)
        let plan = saved ?? priorBudget(for: currency)
        let activity = MonthlyPlanActivity(
            currency: currency, window: window, accounts: accounts, entries: entries,
            assignments: assignments, billEvents: billEvents, billInstallments: billInstallments,
            funds: funds, movements: movements)
        let month = Date.FormatStyle(
            locale: locale, calendar: LedgerDates.calendar, timeZone: .gmt
        ).month(.wide).year()
        return Group {
            Section {
                LabeledContent("Month", value: window.start.formatted(month))
                if saved == nil, plan != nil {
                    Text(
                        "Using targets from your last plan. Edit plan to set targets for this month."
                    )
                    .foregroundStyle(.secondary)
                }
            }
            if let plan, window.end > LedgerDates.today(in: timeZone) {
                outlook(activity, plan: plan)
            }
            Section("Essential spending") {
                progress(
                    target: plan?.essential, actual: try? activity.spending(.essential),
                    currency: currency)
            }
            Section("Discretionary spending") {
                progress(
                    target: plan?.discretionary, actual: try? activity.spending(.discretionary),
                    currency: currency)
            }
            Section {
                LabeledContent("Unclassified expenses", value: display(try? activity.spending(nil)))
            } footer: {
                Text(
                    "Choose a monthly plan category when adding or editing an expense. Confirmed bills are tracked separately in Budget."
                )
            }
            Section {
                progress(
                    target: plan?.savings, actual: try? activity.netContributions(),
                    currency: currency, actualTitle: "Net fund contributions")
            } header: {
                Text("Savings")
            } footer: {
                Text(
                    "A savings target is a plan. Add or withdraw money in Funds to change the amount reserved."
                )
            }
        }
    }

    @ViewBuilder
    private func outlook(_ activity: MonthlyPlanActivity, plan: MonthlyBudget) -> some View {
        let bills = BillOccurrence.make(
            plans: billPlans, events: billEvents, revisions: billRevisions,
            installments: billInstallments, in: window)
        let today = LedgerDates.today(in: timeZone)
        let result = paymentSources.agenda(from: window.start, until: window.end, today: today)
            .flatMap { agenda in
                try? MonthlyBudgetOutlook(
                    activity: activity, pendingBills: bills, expectations: [],
                    payroll: [], links: [], receipts: [], plan: plan, today: today,
                    forecastReceipts: agenda.cashReceipts(from: today))
            }
        Section {
            if let result {
                LabeledContent(
                    "After planned spending and savings", value: display(result.afterSavings))
                DisclosureGroup("Plan breakdown") {
                    LabeledContent("Actual income", value: display(result.postedIncome))
                    LabeledContent("Dated expected receipts", value: display(result.datedReceipts))
                    LabeledContent("Recorded outflows", value: display(result.postedOutflows))
                    LabeledContent("Unpaid bills this month", value: display(result.unpaidBills))
                    LabeledContent(
                        "Remaining spending targets", value: display(result.remainingSpending))
                    LabeledContent(
                        "Remaining savings target", value: display(result.remainingSavings))
                }
            } else {
                Text("Projection unavailable")
            }
        } header: {
            Text("Monthly outlook")
        } footer: {
            Text(
                "This outlook uses current posted activity and dated receipts that are still due. Check cash flow for account balances and earlier overdue bills."
            )
        }
    }

    @ViewBuilder
    private func progress(
        target: Int64?, actual: Money?, currency: Currency,
        actualTitle: LocalizedStringKey = "Spent"
    ) -> some View {
        let limit = target.map { Money(minorUnits: $0, currency: currency) }
        LabeledContent(
            "Target", value: limit?.displayText(locale: locale) ?? NummusLanguage.text("Not set"))
        LabeledContent(actualTitle) { Text(display(actual)) }
        if let limit, let actual {
            LabeledContent("Remaining", value: display(try? limit.subtracting(actual)))
        }
    }

    private func display(_ amount: Money?) -> String {
        amount?.displayText(locale: locale) ?? NummusLanguage.text("Unavailable")
    }
}
private struct MonthlyPlanEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var essential: String
    @State private var discretionary: String
    @State private var savings: String
    @State private var error: LocalizedStringKey?

    let month: Date
    let currency: Currency
    let existing: MonthlyBudget?
    let locale: Locale

    init(
        month: Date, currency: Currency, existing: MonthlyBudget?, defaults: MonthlyBudget?,
        locale: Locale
    ) {
        self.month = month
        self.currency = currency
        self.existing = existing
        self.locale = locale
        let plan = existing ?? defaults
        func text(_ units: Int64?) -> String {
            units.map { Money(minorUnits: $0, currency: currency).entryText(locale: locale) } ?? ""
        }
        _essential = State(initialValue: text(plan?.essential))
        _discretionary = State(initialValue: text(plan?.discretionary))
        _savings = State(initialValue: text(plan?.savings))
    }

    var body: some View {
        Form {
            Section {
                TextField("Essential spending", text: $essential).keyboardType(.decimalPad)
                TextField("Discretionary spending", text: $discretionary).keyboardType(.decimalPad)
                TextField("Savings target", text: $savings).keyboardType(.decimalPad)
            } header: {
                Text(currency.rawValue)
            } footer: {
                Text("Leave an amount blank to use zero.")
            }
        }
        .navigationTitle("Edit monthly plan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        do {
            let essential = try amount(essential)
            let discretionary = try amount(discretionary)
            let savings = try amount(savings)
            if let existing {
                existing.update(
                    essential: essential, discretionary: discretionary, savings: savings)
            } else {
                modelContext.insert(
                    MonthlyBudget(
                        month: month, currency: currency, essential: essential,
                        discretionary: discretionary, savings: savings))
            }
            try LedgerDraft.commit(in: modelContext)
            dismiss()
        } catch {
            self.error = LedgerIssue.message(for: error)
        }
    }

    private func amount(_ text: String) throws -> Int64 {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return 0 }
        let amount = try Money(entered: text, currency: currency, locale: locale).minorUnits
        guard amount >= 0 else { throw LedgerIssue.invalidAmount }
        return amount
    }
}
