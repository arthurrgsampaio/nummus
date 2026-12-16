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
        case BillIssue.unchangedCadence: "Choose a new frequency or a different first due date."
        case BillIssue.invalidInstallment:
            "Enter a positive installment smaller than the amount due. Use Confirm payment to close the bill."
        case BillIssue.hasInstallments:
            "Reverse active installments before changing or skipping this bill."
        case BillIssue.missingPayment: "The linked payment could not be found."
        default: LedgerIssue.message(for: error)
        }
    }
}

struct BillPlanForm: View {
    private enum Field: Hashable { case name, amount }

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
    @FocusState private var field: Field?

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
                    .focused($field, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { field = .amount }
                TextField("Amount", text: $amount)
                    .keyboardType(.decimalPad)
                    .focused($field, equals: .amount)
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
                        .nummusControlTint()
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
        .nummusCanvas()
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
    @State private var installmentToReverse: BillInstallment?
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
                if occurrence.isOpen, occurrence.hasInstallments {
                    LabeledContent(
                        "Remaining",
                        value: Money(minorUnits: occurrence.remaining, currency: currency)
                            .displayText(locale: locale))
                }
                LabeledContent("Due date") {
                    Text(occurrence.day, format: .dateTime.day().month(.abbreviated).year())
                }
            }
            Section {
                if occurrence.isOpen {
                    if accounts.contains(where: { $0.currency == currency }) {
                        NavigationLink("Confirm payment") { form(.pay) }
                        NavigationLink("Record installment") { form(.installment) }
                    } else {
                        Text("Add or restore an account in this currency to confirm payment.")
                            .foregroundStyle(.secondary)
                    }
                    if !occurrence.hasInstallments {
                        NavigationLink("Edit this bill") { form(.revise) }
                        Button("Skip this bill") { confirmsChange = true }
                    }
                    NavigationLink("Bill reminders", destination: reminder)
                } else if occurrence.isPaid {
                    Button("Reverse payment", role: .destructive) { confirmsChange = true }
                } else {
                    Button("Restore bill") {
                        update { try occurrence.setSkipped(false, in: modelContext) }
                    }
                }
            }
            if !occurrence.installments.isEmpty {
                Section("Installments") {
                    ForEach(occurrence.installments.sorted { $0.day < $1.day }, id: \.id) {
                        installment in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent {
                                Text(
                                    Money(minorUnits: installment.amount, currency: currency)
                                        .displayText(locale: locale))
                            } label: {
                                Text(
                                    installment.day,
                                    format: .dateTime.day().month(.abbreviated).year())
                            }
                            if installment.reversedAt != nil {
                                Text("Reversed").font(.caption).foregroundStyle(.secondary)
                            } else if occurrence.isOpen {
                                Button("Reverse installment", role: .destructive) {
                                    installmentToReverse = installment
                                }
                                .buttonStyle(.borderless)
                            }
                        }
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
        .alert(
            "Reverse installment?", isPresented: confirmsInstallment,
            presenting: installmentToReverse
        ) { installment in
            Button("Cancel", role: .cancel) {}
            Button("Reverse installment", role: .destructive) {
                update { try occurrence.reverseInstallment(installment.id, in: modelContext) }
            }
        } message: { _ in
            Text("Money will reverse this expense and the amount due will increase.")
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var confirmsInstallment: Binding<Bool> {
        Binding(
            get: { installmentToReverse != nil }, set: { if !$0 { installmentToReverse = nil } })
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
    enum Action: Equatable { case pay, installment, revise }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var amount: String
    @State private var day: Date
    @State private var installmentID = UUID()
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
            initialValue: action == .installment
                ? ""
                : Money(
                    minorUnits: action == .pay ? occurrence.remaining : occurrence.amount,
                    currency: currency
                ).entryText(locale: locale))
        _day = State(initialValue: action == .revise ? occurrence.day : today)
        let preferred = compatible.first { $0.id == occurrence.plan.accountID }
        _accountID = State(
            initialValue: (preferred ?? compatible.first)?.id ?? occurrence.plan.accountID)
    }

    var body: some View {
        Form {
            Section {
                Text(occurrence.name).font(.headline)
                TextField("Amount (\(currency.rawValue))", text: $amount).keyboardType(.decimalPad)
                if action != .revise {
                    Picker("Paid from", selection: $accountID) {
                        ForEach(accounts) { account in Text(account.name).tag(account.id) }
                    }
                    DatePicker(
                        "Payment date", selection: $day, in: ...today, displayedComponents: .date)
                } else {
                    DatePicker("Due date", selection: $day, displayedComponents: .date)
                }
            } footer: {
                if action != .revise {
                    Text(
                        action == .installment
                            ? "This records an expense and leaves the rest of the bill open."
                            : "Confirming records an expense and closes the bill, even if the amount differs from the remaining balance."
                    )
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(action == .revise ? "Save" : "Confirm", action: save).bold()
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var title: LocalizedStringKey {
        switch action {
        case .pay: "Confirm payment"
        case .installment: "Record installment"
        case .revise: "Edit this bill"
        }
    }

    private func save() {
        do {
            switch action {
            case .pay, .installment:
                try occurrence.recordPayment(
                    amount: amount, on: day, accountID: accountID, locale: locale,
                    today: today, in: modelContext,
                    installmentID: action == .installment ? installmentID : nil)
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
