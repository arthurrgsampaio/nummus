import NummusCore
import SwiftData
import SwiftUI

struct TransactionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query private var entries: [LedgerEntry]
    @Query private var categoryPreferences: [MoneyCategory]
    @State private var draft: LedgerDraft
    @State private var showsOptionalDetails: Bool
    @State private var error: LocalizedStringKey?
    @State private var confirmsReversal = false

    let accounts: [CashAccount]
    let employers: [Employer]
    let today: Date
    let original: LedgerEntry?

    init(
        draft: LedgerDraft, accounts: [CashAccount], employers: [Employer],
        today: Date, original: LedgerEntry?
    ) {
        _draft = State(initialValue: draft)
        _showsOptionalDetails = State(initialValue: original != nil)
        self.accounts = accounts
        self.employers = employers
        self.today = today
        self.original = original
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField(
                        draft.kind == .transfer ? "Sent amount" : "Amount", text: $draft.amount
                    )
                    .font(.title2.monospacedDigit())
                    .keyboardType(draft.kind == .adjustment ? .numbersAndPunctuation : .decimalPad)
                    if let source { Text(source.currencyCode).foregroundStyle(.secondary) }
                }
                Picker(
                    draft.kind == .transfer ? "From account" : "Account",
                    selection: $draft.accountID
                ) {
                    ForEach(accounts) { account in
                        Text("\(account.name) · \(account.currencyCode)").tag(account.id)
                    }
                }
                if draft.kind == .transfer {
                    transferFields
                }
                DatePicker("Date", selection: $draft.day, in: ...today, displayedComponents: .date)
            }
            if draft.kind == .income || draft.kind == .expense {
                Section {
                    DisclosureGroup("Optional details", isExpanded: $showsOptionalDetails) {
                        TextField(
                            draft.kind == .income ? "Source or name" : "Name", text: $draft.name)
                        TextField("Category", text: $draft.category)
                        if !categories.isEmpty {
                            Menu("Choose a category") {
                                ForEach(categories, id: \.self) { category in
                                    Button(category) { draft.category = category }
                                }
                            }
                        }
                        if draft.kind == .expense {
                            Picker("Monthly plan", selection: $draft.spendingBucket) {
                                Text("Unclassified").tag(SpendingBucket?.none)
                                Text("Essential").tag(Optional(SpendingBucket.essential))
                                Text("Discretionary").tag(Optional(SpendingBucket.discretionary))
                            }
                        }
                        if draft.kind == .income, !employers.isEmpty {
                            Picker("Employer", selection: $draft.employerID) {
                                Text("No employer").tag(UUID?.none)
                                ForEach(employers) { employer in
                                    Text(employer.name).tag(Optional(employer.id))
                                }
                            }
                        }
                        TextField("Note", text: $draft.note, axis: .vertical)
                    }
                }
            } else {
                Section {
                    TextField(
                        draft.kind == .adjustment ? "Reason" : "Note (optional)", text: $draft.note,
                        axis: .vertical)
                }
            }
            if original != nil {
                Section {
                    Button("Reverse transaction", role: .destructive) { confirmsReversal = true }
                }
            }
        }
        .nummusCanvas()
        .navigationTitle(original == nil ? draft.kind.title : "Edit transaction")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: source?.currencyCode) {
            draft.amount = ""
            draft.fee = ""
        }
        .onChange(of: draft.accountID) {
            if draft.destinationID == draft.accountID { draft.destinationID = nil }
        }
        .onChange(of: destination?.currencyCode) { draft.received = "" }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
        .alert("Reverse this transaction?", isPresented: $confirmsReversal) {
            Button("Cancel", role: .cancel) {}
            Button("Reverse transaction", role: .destructive, action: reverse)
        } message: {
            Text(
                "Account balances will be recalculated. This transaction will stay in the history as reversed."
            )
        }
    }

    private var categories: [String] {
        MoneyCategory.names(
            kind: draft.kind, entries: entries, preferences: categoryPreferences, archived: false)
    }

    private var source: CashAccount? {
        accounts.first { $0.id == draft.accountID }
    }

    private var destination: CashAccount? {
        accounts.first { $0.id == draft.destinationID }
    }

    private var transferFields: some View {
        Group {
            Picker("To account", selection: $draft.destinationID) {
                Text("Choose account").tag(UUID?.none)
                ForEach(accounts.filter { $0.id != draft.accountID }) { account in
                    Text("\(account.name) · \(account.currencyCode)").tag(Optional(account.id))
                }
            }
            if let destination, destination.currencyCode != source?.currencyCode {
                TextField("Received amount (\(destination.currencyCode))", text: $draft.received)
                    .keyboardType(.decimalPad)
            }
            TextField("Fee charged separately (optional)", text: $draft.fee)
                .keyboardType(.decimalPad)
        }
    }

    private func save() {
        do {
            try draft.save(replacing: original, locale: locale, today: today, in: modelContext)
            dismiss()
        } catch {
            self.error = LedgerIssue.message(for: error)
        }
    }

    private func reverse() {
        guard let original else { return }
        do {
            try LedgerDraft.reverse(original, in: modelContext)
            dismiss()
        } catch {
            self.error = LedgerIssue.message(for: error)
        }
    }
}
