import NummusCore
import SwiftData
import SwiftUI

struct BudgetView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var localTimeZone
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query(sort: \BillPlan.name) private var plans: [BillPlan]
    @Query private var events: [BillEvent]
    @Query private var accountArchives: [AccountArchive]
    @Query private var entries: [LedgerEntry]
    @Query private var funds: [SavingsFund]
    @Query private var movements: [FundMovement]
    @State private var selectedMonth: Date?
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
                }
            } else if let window = calendar.dateInterval(of: .month, for: selectedMonth ?? today) {
                budgetList(window)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            if !activeAccounts.isEmpty {
                                Button {
                                    editor = Editor(mode: .new(max(window.start, today)))
                                } label: {
                                    Label("Add bill", systemImage: "plus")
                                }
                            }
                        }
                    }
            }
        }
        .navigationTitle("Budget")
        .sheet(item: $editor) { sheet in
            NavigationStack {
                switch sheet.mode {
                case .new(let day):
                    if let first = activeAccounts.first {
                        BillPlanForm(accounts: activeAccounts, accountID: first.id, firstDue: day)
                    }
                case .occurrence(let occurrence):
                    if let currency = account(for: occurrence)?.currency {
                        BillActionsView(
                            occurrence: occurrence, accounts: activeAccounts, currency: currency,
                            today: today, close: { editor = nil })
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
                } catch {
                    self.error = BillIssue.message(for: error)
                }
            }
        } message: { _ in
            Text(
                "Scheduled occurrences from today onward will stop. Earlier bills and payment history will stay available."
            )
        }
        .modifier(LedgerSaveAlert(error: $error))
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
        let scheduled = BillOccurrence.make(plans: plans, events: events, in: window)
        let paid = scheduled.filter(\.isPaid)
        let open = scheduled.filter(\.isOpen)
        let skipped = scheduled.filter(\.isSkipped)
        let pendingThroughMonth = BillOccurrence.pending(
            plans: plans, events: events, before: window.end)
        let visibleOverdue =
            window.start <= today && today < window.end
            ? pendingThroughMonth.filter { $0.day < window.start } : []
        return List {
            Section {
                HStack {
                    Text(window.start.formatted(monthFormat)).font(.headline)
                    Spacer()
                    monthButton(
                        -1, title: "Previous month", icon: "chevron.left", from: window.start)
                    monthButton(1, title: "Next month", icon: "chevron.right", from: window.start)
                }
            }
            Section {
                NavigationLink("Monthly plan") { MonthlyPlanView(window: window) }
            }
            if !scheduled.isEmpty {
                Section("Monthly bills") {
                    ForEach(currencyCodes(for: scheduled), id: \.self) { currency in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(currency.rawValue).font(.headline)
                            LabeledContent(
                                "Remaining", value: summary(open, currency: currency, paid: false))
                            LabeledContent(
                                "Paid for this month",
                                value: summary(paid, currency: currency, paid: true))
                        }
                    }
                }
            }
            if today < window.end, !pendingThroughMonth.isEmpty {
                forecast(pendingThroughMonth)
            }
            if !visibleOverdue.isEmpty {
                Section("Overdue from earlier months") {
                    ForEach(visibleOverdue) { item in billRow(item) }
                }
            }
            Section("Due this month") {
                if open.isEmpty { Text("No unpaid bills").foregroundStyle(.secondary) }
                ForEach(open) { item in billRow(item) }
            }
            if !paid.isEmpty {
                Section("Paid") { ForEach(paid) { item in billRow(item) } }
            }
            if !skipped.isEmpty {
                Section("Skipped") { ForEach(skipped) { item in billRow(item) } }
            }
            if !plans.isEmpty {
                Section {
                    DisclosureGroup("Bill schedules") {
                        ForEach(plans) { plan in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(plan.name).font(.headline)
                                Text(plan.stoppedOn == nil ? plan.recurrence.title : "Stopped")
                                    .foregroundStyle(.secondary)
                                if plan.stoppedOn == nil && plan.recurrence != .once {
                                    Button("Stop future bills", role: .destructive) {
                                        planToStop = plan
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }
            }
        }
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
        let amounts = items.filter { account(for: $0)?.currency == currency }.compactMap { item in
            paid ? payment(for: item)?.amount : item.amount
        }
        return (try? Money.total(minorUnits: amounts, currency: currency))?.displayText(
            locale: locale)
            ?? String(localized: "Unavailable")
    }

    private func forecast(_ pending: [BillOccurrence]) -> some View {
        let grouped = Dictionary(grouping: pending) { $0.plan.accountID }
        let balances = FundBalances(
            accounts: accounts, entries: entries, funds: funds, movements: movements)
        return Section {
            ForEach(accounts.filter { grouped[$0.id] != nil }) { account in
                if let currency = account.currency, let unpaid = grouped[account.id],
                    let snapshot = try? balances.snapshot(for: account),
                    let projected = try? Money.total(
                        minorUnits: [snapshot.unreserved.minorUnits] + unpaid.map { -$0.amount },
                        currency: currency)
                {
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(account.name, value: projected.displayText(locale: locale))
                        if accountArchives.contains(where: { $0.accountID == account.id }) {
                            Text(
                                "Scheduled account is archived. Select an active account when paying."
                            )
                            .font(.subheadline).foregroundStyle(.secondary)
                        }
                        if projected.minorUnits < 0 {
                            Label(
                                "Current balance may not cover these bills",
                                systemImage: "exclamationmark.triangle"
                            )
                            .font(.subheadline)
                            .foregroundStyle(NummusTheme(colorScheme: colorScheme).warning)
                        }
                    }
                } else {
                    Text("\(account.name) forecast unavailable")
                }
            }
        } header: {
            Text("Unreserved after bills through this month")
        } footer: {
            Text(
                "Based on posted balances and unpaid bills. Includes overdue bills and excludes future income and other spending."
            )
        }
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
                    Text(item.plan.name).font(.headline)
                    Text("\(item.day.formatted(dateFormat)) · \(Text(item.plan.method.title))")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let currency {
                        Text(
                            Money(
                                minorUnits: payment(for: item)?.amount ?? item.amount,
                                currency: currency
                            )
                            .displayText(locale: locale)
                        ).font(.headline.monospacedDigit())
                    }
                    if item.isOpen && item.day < today {
                        Label("Overdue", systemImage: "exclamationmark.circle")
                            .font(.caption).foregroundStyle(
                                NummusTheme(colorScheme: colorScheme).warning)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("budget-bill-row")
        .accessibilityValue(Text(item.isPaid ? "Paid" : item.isSkipped ? "Skipped" : "Unpaid"))
    }

    private struct Editor: Identifiable {
        enum Mode {
            case new(Date)
            case occurrence(BillOccurrence)
        }
        let id = UUID()
        let mode: Mode
    }

}
