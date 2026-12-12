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
    @Query private var entries: [LedgerEntry]
    @State private var selectedMonth: Date?
    @State private var selected: BillOccurrence?
    @State private var editor: Editor?
    @State private var confirmation: Confirmation?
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
                            Button {
                                editor = Editor(mode: .new(max(window.start, today)))
                            } label: {
                                Label("Add bill", systemImage: "plus")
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
                    if let first = accounts.first {
                        BillPlanForm(accounts: accounts, accountID: first.id, firstDue: day)
                    }
                case .occurrence(let occurrence, let action):
                    if let currency = account(for: occurrence)?.currency {
                        BillOccurrenceForm(
                            occurrence: occurrence, accounts: accounts, currency: currency,
                            today: today, action: action, locale: locale)
                    }
                }
            }
            .environment(\.calendar, calendar)
            .environment(\.timeZone, .gmt)
        }
        .confirmationDialog("Bill actions", isPresented: selectedBinding, presenting: selected) {
            item in
            if item.isOpen {
                Button("Confirm payment") { editor = Editor(mode: .occurrence(item, .pay)) }
                Button("Edit this bill") { editor = Editor(mode: .occurrence(item, .revise)) }
                Button("Skip this bill") { confirmation = .skip(item) }
            } else if item.isPaid {
                Button("Reverse payment", role: .destructive) { confirmation = .reverse(item) }
            } else {
                Button("Restore bill") { perform { try item.setSkipped(false, in: modelContext) } }
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text(item.plan.name)
        }
        .alert("Confirm change", isPresented: confirmBinding, presenting: confirmation) { action in
            Button("Cancel", role: .cancel) {}
            Button(action.title, role: .destructive) { apply(action) }
        } message: { action in
            Text(action.message)
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var calendar: Calendar { LedgerDates.calendar }
    private var today: Date { LedgerDates.today(in: localTimeZone) }

    private var selectedBinding: Binding<Bool> {
        Binding(get: { selected != nil }, set: { if !$0 { selected = nil } })
    }

    private var confirmBinding: Binding<Bool> {
        Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } })
    }

    private func budgetList(_ window: DateInterval) -> some View {
        let scheduled = BillOccurrence.make(plans: plans, events: events, in: window)
        let paid = scheduled.filter(\.isPaid)
        let open = scheduled.filter(\.isOpen)
        let skipped = scheduled.filter(\.isSkipped)
        let pendingThroughMonth = pending(before: window.end)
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
                                        confirmation = .stop(plan)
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

    private func pending(before end: Date) -> [BillOccurrence] {
        let first = (plans.map(\.anchor) + events.compactMap(\.changedDay)).min() ?? end
        guard first < end else { return [] }
        return BillOccurrence.make(
            plans: plans, events: events, in: DateInterval(start: first, end: end)
        )
        .filter(\.isOpen)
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
        return Section {
            ForEach(accounts.filter { grouped[$0.id] != nil }) { account in
                if let currency = account.currency, let unpaid = grouped[account.id],
                    let actual = try? account.balance(entries: entries),
                    let projected = try? Money.total(
                        minorUnits: [actual.minorUnits] + unpaid.map { -$0.amount },
                        currency: currency)
                {
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(account.name, value: projected.displayText(locale: locale))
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
            Text("After unpaid bills through this month")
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
            selected = item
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
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { self.error = BillIssue.message(for: error) }
    }

    private func apply(_ action: Confirmation) {
        perform {
            switch action {
            case .skip(let item): try item.setSkipped(true, in: modelContext)
            case .reverse(let item): try item.reversePayment(in: modelContext)
            case .stop(let plan):
                plan.stop(on: today)
                try LedgerDraft.commit(in: modelContext)
            }
        }
    }

    private struct Editor: Identifiable {
        enum Mode {
            case new(Date)
            case occurrence(BillOccurrence, BillOccurrenceForm.Action)
        }
        let id = UUID()
        let mode: Mode
    }

    private enum Confirmation {
        case skip(BillOccurrence)
        case reverse(BillOccurrence)
        case stop(BillPlan)

        var title: LocalizedStringKey {
            switch self {
            case .skip: "Skip bill"
            case .reverse: "Reverse payment"
            case .stop: "Stop future bills"
            }
        }

        var message: LocalizedStringKey {
            switch self {
            case .skip: "This occurrence will be removed from the forecast."
            case .reverse:
                "The expense will be reversed in Money and the bill will become unpaid again."
            case .stop:
                "Scheduled occurrences from today onward will stop. Earlier bills and payment history will stay available."
            }
        }
    }
}
