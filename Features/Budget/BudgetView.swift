import NummusCore
import SwiftData
import SwiftUI

struct BudgetView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var localTimeZone
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(SettingsView.reportingCurrencyKey) private var reporting: Currency = .eur
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query(sort: \BillPlan.name) private var plans: [BillPlan]
    @Query private var events: [BillEvent]
    @Query private var revisions: [BillScheduleRevision]
    @Query private var installments: [BillInstallment]
    @Query private var reminders: [BillReminder]
    @Environment(BillNotificationRoute.self) private var billRoute
    @Query private var accountArchives: [AccountArchive]
    @Query private var entries: [LedgerEntry]
    @Query private var funds: [SavingsFund]
    @Query private var movements: [FundMovement]
    @State private var selectedMonth: Date?
    @State private var showsAllBills = false
    @State private var showsAgenda = false
    @State private var planningDestination: ReminderTopic?
    @State private var forecastAccountID: UUID?
    @State private var editor: Editor?
    @State private var planToStop: BillPlan?
    @State private var error: LocalizedStringKey?

    let openMoney: () -> Void

    var body: some View {
        Group {
            if accounts.isEmpty {
                ContentUnavailableView {
                    Label("No accounts yet", systemImage: "wallet.bifold")
                } description: {
                    Text("Add an account to plan bills and confirm payments.")
                } actions: {
                    Button("Open Money", action: openMoney).buttonStyle(.borderedProminent)
                        .nummusControlTint()
                    if let month = calendar.dateInterval(of: .month, for: today) {
                        NavigationLink("Financial calendar") {
                            FinancialCalendarView(date: month.start, today: today)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } else if let window = calendar.dateInterval(of: .month, for: selectedMonth ?? today) {
                budgetList(window)
                    .nummusCanvas()
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if !activeAccounts.isEmpty {
                            NummusActionBar {
                                Button {
                                    editor = Editor(mode: .new(max(window.start, today)))
                                } label: {
                                    NummusActionLabel(title: "Add bill", icon: "plus")
                                }
                                .buttonStyle(.borderedProminent)
                                .nummusControlTint()
                            }
                        }
                    }
            }
        }
        .navigationTitle("Budget")
        .onChange(of: selectedMonth) { showsAllBills = false }
        .onChange(of: billRoute.planning, initial: true) { _, topic in
            guard topic == .monthlySavings || topic == .projectedShortfall else { return }
            forecastAccountID = billRoute.forecastAccountID
            planningDestination = topic
            billRoute.planning = nil
            billRoute.forecastAccountID = nil
        }
        .navigationDestination(item: $planningDestination) { topic in
            if let month = calendar.dateInterval(of: .month, for: today) {
                if topic == .monthlySavings {
                    MonthlyPlanView(window: month)
                } else {
                    BillCashFlowView(
                        balances: balances,
                        pending: BillOccurrence.pending(
                            plans: plans, events: events, revisions: revisions,
                            installments: installments, before: month.end),
                        today: today, end: month.end, accountID: forecastAccountID)
                }
            }
        }
        .onChange(of: billRoute.calendarRequest, initial: true) { _, request in
            guard request != nil else { return }
            showsAgenda = true
            billRoute.calendarRequest = nil
        }
        .navigationDestination(isPresented: $showsAgenda) {
            FinancialCalendarView(date: today, today: today)
        }
        .onChange(of: billRoute.occurrenceID, initial: true) { openReminder() }
        .sheet(item: $editor, onDismiss: refreshReminders) { sheet in
            NavigationStack {
                switch sheet.mode {
                case .new(let day):
                    if let first = activeAccounts.first {
                        BillPlanForm(accounts: activeAccounts, accountID: first.id, firstDue: day)
                    }
                case .reminder(let plan):
                    BillReminderForm(plan: plan, reminder: reminder(for: plan))
                case .cadence(let plan):
                    BillCadenceForm(plan: plan, today: today)
                case .pause(let plan):
                    BillPauseForm(plan: plan, today: today)
                case .revision(let plan):
                    if let currency = accounts.first(where: { $0.id == plan.accountID })?.currency {
                        BillScheduleRevisionForm(
                            plan: plan, previous: latestRevision(for: plan), today: today,
                            currency: currency, locale: locale)
                    }
                case .occurrence(let occurrence):
                    if let currency = account(for: occurrence)?.currency {
                        BillActionsView(
                            occurrence: occurrence, accounts: activeAccounts, currency: currency,
                            today: today, close: { editor = nil }
                        ) {
                            BillReminderForm(
                                plan: occurrence.plan, reminder: reminder(for: occurrence.plan))
                        }
                    }
                }
            }
            .environment(\.calendar, calendar)
            .environment(\.timeZone, .gmt)
        }
        .alert("Stop future bills?", isPresented: confirmBinding, presenting: planToStop) { plan in
            Button("Cancel", role: .cancel) {}
            Button("Stop future bills", role: .destructive) {
                plan.stop(on: today)
                do {
                    try LedgerDraft.commit(in: modelContext)
                    refreshReminders()
                } catch {
                    self.error = BillIssue.message(for: error)
                }
            }
        } message: { _ in
            Text(
                "Unpaid occurrences from today onward will stop. Bills with existing payments remain in the history and any installment balance stays due."
            )
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func reminder(for plan: BillPlan) -> BillReminder? {
        reminders.first { $0.planID == plan.id }
    }

    private func latestRevision(for plan: BillPlan) -> BillScheduleRevision? {
        revisions.filter { $0.planID == plan.id }.max { $0.effectiveDay < $1.effectiveDay }
    }

    private func refreshReminders() {
        Task { await BillNotifications.refresh(in: modelContext) }
    }

    private func openReminder() {
        guard let id = billRoute.occurrenceID else { return }
        billRoute.occurrenceID = nil
        let event = events.first { $0.key == id }
        let seconds = id.split(separator: ":").last.flatMap { Int64($0) }
        guard let seconds else { return }
        let day = event?.changedDay ?? Date(timeIntervalSince1970: Double(seconds))
        guard let end = calendar.date(byAdding: .day, value: 1, to: day),
            let occurrence = BillOccurrence.make(
                plans: plans, events: events, revisions: revisions, installments: installments,
                in: DateInterval(start: day, end: end)
            ).first(where: { $0.id == id })
        else { return }
        selectedMonth = day
        editor = Editor(mode: .occurrence(occurrence))
    }

    private var activeAccounts: [CashAccount] {
        let archived = Set(accountArchives.map(\.accountID))
        return accounts.filter { !archived.contains($0.id) }
    }

    private var calendar: Calendar { LedgerDates.calendar }
    private var today: Date { LedgerDates.today(in: localTimeZone) }

    private var confirmBinding: Binding<Bool> {
        Binding(get: { planToStop != nil }, set: { if !$0 { planToStop = nil } })
    }

    private func budgetList(_ window: DateInterval) -> some View {
        let scheduled = BillOccurrence.make(
            plans: plans, events: events, revisions: revisions, installments: installments,
            in: window)
        let paid = scheduled.filter(\.isPaid)
        let open = scheduled.filter(\.isOpen)
        let skipped = scheduled.filter(\.isSkipped)
        let pendingThroughMonth = BillOccurrence.pending(
            plans: plans, events: events, revisions: revisions, installments: installments,
            before: window.end)
        let visibleOverdue =
            window.start <= today && today < window.end
            ? pendingThroughMonth.filter { $0.day < window.start } : []
        return List {
            Section {
                HStack {
                    Text(window.start.formatted(monthFormat)).font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    monthButton(
                        -1, title: "Previous month", icon: "chevron.left", from: window.start)
                    monthButton(1, title: "Next month", icon: "chevron.right", from: window.start)
                }
            }
            if !visibleOverdue.isEmpty {
                Section("Overdue from earlier months") {
                    ForEach(visibleOverdue) { item in billRow(item) }
                }
            }
            Section("Due this month") {
                if open.isEmpty { Text("No unpaid bills").foregroundStyle(.secondary) }
                ForEach(showsAllBills ? open : Array(open.prefix(3))) { item in billRow(item) }
                if open.count > 3 && !showsAllBills {
                    Button("Show all bills") { showsAllBills = true }
                }
            }
            if !scheduled.isEmpty {
                Section("Monthly bills") {
                    ForEach(currencyCodes(for: scheduled), id: \.self) { currency in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(currency.rawValue).font(.headline)
                            AdaptiveMetricRow {
                                Text("Remaining")
                            } value: {
                                Text(summary(open, currency: currency, paid: false))
                            }
                            AdaptiveMetricRow {
                                Text("Paid for this month")
                            } value: {
                                Text(summary(scheduled, currency: currency, paid: true))
                            }
                        }
                    }
                }
            }
            if today < window.end {
                cashFlowPreview(window: window, pending: pendingThroughMonth)
            }
            if !paid.isEmpty {
                Section("Paid") { ForEach(paid) { item in billRow(item) } }
            }
            Section {
                NavigationLink {
                    FinancialCalendarView(date: window.start, today: today)
                } label: {
                    NummusDestinationLabel(title: "Financial calendar", icon: "calendar")
                }
                DisclosureGroup("Planning tools") {
                    NavigationLink("Monthly plan") { MonthlyPlanView(window: window) }
                    NavigationLink("Scenarios") { PlanningToolsView() }
                }
            }
            if !skipped.isEmpty {
                Section {
                    DisclosureGroup("Skipped") { ForEach(skipped) { item in billRow(item) } }
                }
            }
            if !plans.isEmpty {
                Section {
                    DisclosureGroup("Bill schedules") {
                        ForEach(plans) { plan in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(latestRevision(for: plan)?.name ?? plan.name).font(.headline)
                                if let stop = plan.stoppedOn {
                                    Text(
                                        stop <= today
                                            ? "Stopped" : "Ends \(stop.formatted(dateStyle))"
                                    )
                                    .foregroundStyle(.secondary)
                                } else {
                                    Text(plan.recurrence.title).foregroundStyle(.secondary)
                                }
                                Menu {
                                    Button {
                                        editor = Editor(mode: .reminder(plan))
                                    } label: {
                                        Label(
                                            reminder(for: plan) == nil
                                                ? "Set reminder" : "Edit reminder",
                                            systemImage: "bell")
                                    }
                                    if plan.stoppedOn == nil && plan.recurrence != .once {
                                        Button("Revise schedule") {
                                            editor = Editor(mode: .revision(plan))
                                        }
                                        Button("Change frequency") {
                                            editor = Editor(mode: .cadence(plan))
                                        }
                                        Button("Pause dates") {
                                            editor = Editor(mode: .pause(plan))
                                        }
                                        Button("Stop future bills", role: .destructive) {
                                            planToStop = plan
                                        }
                                    }
                                } label: {
                                    Label("Schedule options", systemImage: "ellipsis.circle")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
    }

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: .gmt)
    }

    private var monthFormat: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).month(.wide).year()
    }

    private func monthButton(_ offset: Int, title: LocalizedStringKey, icon: String, from day: Date)
        -> some View
    {
        Button {
            selectedMonth = calendar.date(byAdding: .month, value: offset, to: day)
        } label: {
            Image(systemName: icon).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }

    private func currencyCodes(for items: [BillOccurrence]) -> [Currency] {
        Set(items.compactMap { account(for: $0)?.currency }).sorted { $0.rawValue < $1.rawValue }
    }

    private func account(for item: BillOccurrence) -> CashAccount? {
        accounts.first { $0.id == item.plan.accountID }
    }

    private func payment(for item: BillOccurrence) -> LedgerEntry? {
        entries.first { $0.id == item.event?.ledgerID && $0.reversedAt == nil }
    }

    private func summary(_ items: [BillOccurrence], currency: Currency, paid: Bool) -> String {
        let amounts = items.filter { account(for: $0)?.currency == currency }.flatMap { item in
            if !paid { return [item.remaining] }
            return receivedAmounts(for: item)
        }
        return (try? Money.total(minorUnits: amounts, currency: currency))?.displayText(
            locale: locale)
            ?? NummusLanguage.text("Unavailable")
    }

    private func receivedAmounts(for item: BillOccurrence) -> [Int64] {
        item.installments.filter { $0.reversedAt == nil }.map(\.amount)
            + [payment(for: item)?.amount].compactMap { $0 }
    }

    private func rowAmount(_ item: BillOccurrence, currency: Currency) -> String {
        if item.isPaid {
            return (try? Money.total(minorUnits: receivedAmounts(for: item), currency: currency))?
                .displayText(locale: locale) ?? NummusLanguage.text("Unavailable")
        }
        let amount = item.isOpen ? item.remaining : item.amount
        return Money(minorUnits: amount, currency: currency).displayText(locale: locale)
    }

    private var balances: FundBalances {
        FundBalances(accounts: accounts, entries: entries, funds: funds, movements: movements)
    }

    private func cashFlowPreview(window: DateInterval, pending: [BillOccurrence]) -> some View {
        let currencies = Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
        let currency = currencies.contains(reporting) ? reporting : currencies.first
        let balances = balances
        return Section {
            if let currency,
                let preview = try? cashFlowSummary(
                    currency: currency, end: window.end, pending: pending, balances: balances)
            {
                if let closing = preview.points.last {
                    AdaptiveMetricRow {
                        Text("Projected after bills")
                    } value: {
                        Text(closing.unreserved.displayText(locale: locale))
                            .font(.headline.monospacedDigit())
                    }
                }
                CashFlowChart(points: preview.points)
                    .accessibilityIdentifier("budget-cash-flow-chart")
                ForEach(preview.atRisk, id: \.account.id) { item in
                    Label(item.account.name, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(NummusTheme(colorScheme: colorScheme).warning)
                }
            }
            NavigationLink {
                BillCashFlowView(
                    balances: balances, pending: pending, today: today, end: window.end)
            } label: {
                NummusDestinationLabel(title: "Bill cash flow", icon: "chart.xyaxis.line")
            }
        } header: {
            Text("Daily projection")
        } footer: {
            Text(
                "Based on posted balances and unpaid bills. Includes overdue bills and excludes future income and other spending."
            )
        }
    }

    private func cashFlowSummary(
        currency: Currency, end: Date, pending: [BillOccurrence], balances: FundBalances
    ) throws -> CombinedCashFlow {
        let flows = try accounts.filter { $0.currency == currency }.map { account in
            let opening = try balances.snapshot(for: account).unreserved
            let flow = try BillCashFlow(
                account: account, opening: opening, pending: pending, today: today, end: end)
            return CombinedCashFlow.AccountFlow(account: account, opening: opening, flow: flow)
        }
        return try CombinedCashFlow(currency: currency, accounts: flows)
    }

    private func billRow(_ item: BillOccurrence) -> some View {
        let currency = account(for: item)?.currency
        let dateFormat = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: .gmt)
        return Button {
            editor = Editor(mode: .occurrence(item))
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: item.isPaid ? "checkmark.circle" : "doc.text")
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name).font(.headline)
                    Text("\(item.day.formatted(dateFormat)) · \(Text(item.method.title))")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let currency {
                        Text(rowAmount(item, currency: currency)).font(.headline.monospacedDigit())
                    }
                    if item.isOpen, item.hasInstallments {
                        Text("Partially paid · Remaining amount").font(.caption).foregroundStyle(
                            .secondary)
                    }
                    if item.isOpen, reminder(for: item.plan) != nil {
                        Label("Reminder on", systemImage: "bell").font(.caption).foregroundStyle(
                            .secondary)
                    }
                    if item.isOpen && item.day < today {
                        Label("Overdue", systemImage: "exclamationmark.circle")
                            .font(.caption).foregroundStyle(
                                NummusTheme(colorScheme: colorScheme).warning)
                    }
                }
                Spacer(minLength: 4)
                NummusRowAccessory()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("budget-bill-row")
        .accessibilityValue(Text(paymentStatus(item)))
    }

    private func paymentStatus(_ item: BillOccurrence) -> LocalizedStringKey {
        if item.isPaid { return "Paid" }
        if item.isSkipped { return "Skipped" }
        return item.hasInstallments ? "Partially paid" : "Unpaid"
    }

    private struct Editor: Identifiable {
        enum Mode {
            case new(Date)
            case occurrence(BillOccurrence)
            case reminder(BillPlan)
            case revision(BillPlan)
            case cadence(BillPlan)
            case pause(BillPlan)
        }
        let id = UUID()
        let mode: Mode
    }

}
