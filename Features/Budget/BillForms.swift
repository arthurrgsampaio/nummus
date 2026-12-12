import NummusCore
import SwiftData
import SwiftUI

extension BillRecurrence {
    var title: LocalizedStringKey {
        switch self {
        case .once: "One time"
        case .weekly: "Weekly"
        case .fortnightly: "Every two weeks"
        case .monthly: "Monthly"
        case .quarterly: "Quarterly"
        case .yearly: "Yearly"
        }
    }
}

extension BillMethod {
    var title: LocalizedStringKey {
        self == .manual ? "Manual payment" : "Direct debit"
    }
}

extension BillIssue {
    static func message(for error: any Error) -> LocalizedStringKey {
        switch error {
        case BillIssue.nameRequired: "Enter a bill name."
        case BillIssue.endBeforeFirstDue: "The end date must be on or after the first due date."
        case BillIssue.closedOccurrence: "This bill is already paid or skipped."
        case BillIssue.currencyMismatch: "Use a payment account in the same currency as this bill."
        case BillIssue.invalidRevisionDate:
            "Choose an effective date from today through the end of the schedule."
        case BillIssue.revisionConflicts:
            "Choose a date after later revisions and any occurrences you have already changed, skipped or paid."
        case BillIssue.missingPayment: "The linked payment could not be found."
        default: LedgerIssue.message(for: error)
        }
    }
}

struct BillPlanForm: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var amount = ""
    @State private var accountID: UUID
    @State private var recurrence: BillRecurrence = .once
    @State private var method: BillMethod = .manual
    @State private var firstDue: Date
    @State private var hasEnd = false
    @State private var lastDue: Date
    @State private var category = ""
    @State private var error: LocalizedStringKey?

    let accounts: [CashAccount]

    init(accounts: [CashAccount], accountID: UUID, firstDue: Date) {
        self.accounts = accounts
        _accountID = State(initialValue: accountID)
        _firstDue = State(initialValue: firstDue)
        _lastDue = State(initialValue: firstDue)
    }

    var body: some View {
        Form {
            Section {
                TextField("Bill name", text: $name)
                TextField("Amount", text: $amount).keyboardType(.decimalPad)
                Picker("Account", selection: $accountID) {
                    ForEach(accounts) { account in
                        Text("\(account.name) · \(account.currencyCode)").tag(account.id)
                    }
                }
                DatePicker("First due date", selection: $firstDue, displayedComponents: .date)
            }
            Section {
                Picker("Repeats", selection: $recurrence) {
                    ForEach(BillRecurrence.allCases, id: \.self) { frequency in
                        Text(frequency.title).tag(frequency)
                    }
                }
                if recurrence != .once {
                    Toggle("Set end date", isOn: $hasEnd)
                    if hasEnd {
                        DatePicker(
                            "End date", selection: $lastDue, in: firstDue...,
                            displayedComponents: .date)
                    }
                }
                Picker("Payment method", selection: $method) {
                    ForEach(BillMethod.allCases, id: \.self) { method in
                        Text(method.title).tag(method)
                    }
                }
                TextField("Category (optional)", text: $category)
            } footer: {
                Text(
                    "Scheduled bills affect the forecast. Confirm a payment when the money leaves your account."
                )
            }
        }
        .navigationTitle("New bill")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: account?.currencyCode) { amount = "" }
        .onChange(of: firstDue) { if lastDue < firstDue { lastDue = firstDue } }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var account: CashAccount? {
        accounts.first { $0.id == accountID }
    }

    private func save() {
        do {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw BillIssue.nameRequired }
            guard let currency = account?.currency else { throw LedgerIssue.selectAccount }
            let money = try Money(entered: amount, currency: currency, locale: locale)
            guard money.minorUnits > 0 else { throw LedgerIssue.invalidAmount }
            let calendar = LedgerDates.calendar
            let start = calendar.startOfDay(for: firstDue)
            let end = hasEnd && recurrence != .once ? calendar.startOfDay(for: lastDue) : nil
            if let end, end < start { throw BillIssue.endBeforeFirstDue }
            let category = category.trimmingCharacters(in: .whitespacesAndNewlines)
            modelContext.insert(
                BillPlan(
                    name: name, accountID: accountID, amount: money.minorUnits, anchor: start,
                    endDay: end,
                    recurrence: recurrence, method: method,
                    category: category.isEmpty ? nil : category))
            try LedgerDraft.commit(in: modelContext)
            dismiss()
        } catch {
            self.error = BillIssue.message(for: error)
        }
    }
}

struct BillActionsView<Reminder: View>: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @State private var confirmsChange = false
    @State private var error: LocalizedStringKey?

    let occurrence: BillOccurrence
    let accounts: [CashAccount]
    let currency: Currency
    let today: Date
    let close: () -> Void
    @ViewBuilder let reminder: () -> Reminder

    var body: some View {
        List {
            Section {
                LabeledContent(
                    "Scheduled amount",
                    value: Money(minorUnits: occurrence.amount, currency: currency)
                        .displayText(locale: locale))
                LabeledContent("Due date") {
                    Text(occurrence.day, format: .dateTime.day().month(.abbreviated).year())
                }
            }
            Section {
                if occurrence.isOpen {
                    if accounts.contains(where: { $0.currency == currency }) {
                        NavigationLink("Confirm payment") { form(.pay) }
                    } else {
                        Text("Add or restore an account in this currency to confirm payment.")
                            .foregroundStyle(.secondary)
                    }
                    NavigationLink("Edit this bill") { form(.revise) }
                    NavigationLink("Bill reminders", destination: reminder)
                    Button("Skip this bill") { confirmsChange = true }
                } else if occurrence.isPaid {
                    Button("Reverse payment", role: .destructive) { confirmsChange = true }
                } else {
                    Button("Restore bill") {
                        update { try occurrence.setSkipped(false, in: modelContext) }
                    }
                }
            }
        }
        .navigationTitle(occurrence.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done", action: close) }
        }
        .alert(
            occurrence.isPaid ? "Reverse payment?" : "Skip this bill?", isPresented: $confirmsChange
        ) {
            Button("Cancel", role: .cancel) {}
            Button(occurrence.isPaid ? "Reverse payment" : "Skip bill", role: .destructive) {
                update {
                    if occurrence.isPaid {
                        try occurrence.reversePayment(in: modelContext)
                    } else {
                        try occurrence.setSkipped(true, in: modelContext)
                    }
                }
            }
        } message: {
            if occurrence.isPaid {
                Text("The expense will be reversed in Money.")
            } else {
                Text("This occurrence will be removed from the forecast.")
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func form(_ action: BillOccurrenceForm.Action) -> some View {
        BillOccurrenceForm(
            occurrence: occurrence, accounts: accounts, currency: currency, today: today,
            action: action, locale: locale, onSave: close)
    }

    private func update(_ operation: () throws -> Void) {
        do {
            try operation()
            close()
        } catch {
            self.error = BillIssue.message(for: error)
        }
    }
}

private struct BillOccurrenceForm: View {
    enum Action: Equatable { case pay, revise }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String
    @State private var day: Date
    @State private var accountID: UUID
    @State private var error: LocalizedStringKey?

    let occurrence: BillOccurrence
    let accounts: [CashAccount]
    let currency: Currency
    let today: Date
    let action: Action
    let onSave: () -> Void

    init(
        occurrence: BillOccurrence, accounts: [CashAccount], currency: Currency, today: Date,
        action: Action, locale: Locale, onSave: @escaping () -> Void
    ) {
        self.occurrence = occurrence
        let compatible = accounts.filter { $0.currency == currency }
        self.accounts = compatible
        self.currency = currency
        self.today = today
        self.action = action
        self.onSave = onSave
        _amount = State(
            initialValue: Money(minorUnits: occurrence.amount, currency: currency).entryText(
                locale: locale))
        _day = State(initialValue: action == .pay ? today : occurrence.day)
        let preferred = compatible.first { $0.id == occurrence.plan.accountID }
        _accountID = State(
            initialValue: (preferred ?? compatible.first)?.id ?? occurrence.plan.accountID)
    }

    var body: some View {
        Form {
            Section {
                Text(occurrence.name).font(.headline)
                TextField("Amount (\(currency.rawValue))", text: $amount).keyboardType(.decimalPad)
                if action == .pay {
                    Picker("Paid from", selection: $accountID) {
                        ForEach(accounts) { account in Text(account.name).tag(account.id) }
                    }
                    DatePicker(
                        "Payment date", selection: $day, in: ...today, displayedComponents: .date)
                } else {
                    DatePicker("Due date", selection: $day, displayedComponents: .date)
                }
            } footer: {
                if action == .pay {
                    Text("Confirming records one actual expense in Money.")
                }
            }
        }
        .navigationTitle(action == .pay ? "Confirm payment" : "Edit this bill")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(action == .pay ? "Confirm" : "Save", action: save).bold()
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        do {
            switch action {
            case .pay:
                try occurrence.recordPayment(
                    amount: amount, on: day, accountID: accountID, locale: locale,
                    today: today, in: modelContext)
            case .revise:
                let money = try Money(entered: amount, currency: currency, locale: locale)
                try occurrence.change(day: day, amount: money, in: modelContext)
            }
            onSave()
        } catch {
            self.error = BillIssue.message(for: error)
        }
    }
}
