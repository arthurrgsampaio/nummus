import NummusCore
import SwiftData
import SwiftUI

struct ExpectedIncomeView: View {
    @Environment(\.timeZone) private var timeZone
    @Query(sort: \ExpectedIncome.name) private var expectations: [ExpectedIncome]
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query private var archives: [AccountArchive]
    @State private var addsIncome = false

    var body: some View {
        List {
            Section("Pending") {
                if pending.isEmpty { Text("No expected income").foregroundStyle(.secondary) }
                ForEach(pending) { entry in row(entry) }
            }
            if expectations.contains(where: { !$0.isOpen }) {
                Section("History") {
                    ForEach(expectations.filter { !$0.isOpen }) { entry in row(entry) }
                }
            }
        }
        .navigationTitle("Expected income")
        .toolbar {
            if !activeAccounts.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        addsIncome = true
                    } label: {
                        Label("Add expected income", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $addsIncome) {
            NavigationStack {
                ExpectedIncomeEditor(existing: nil, accounts: activeAccounts, today: today)
            }
            .environment(\.calendar, LedgerDates.calendar)
            .environment(\.timeZone, .gmt)
        }
    }

    private var today: Date { LedgerDates.today(in: timeZone) }

    private var pending: [ExpectedIncome] {
        expectations.filter(\.isOpen).sorted {
            ($0.dueDay ?? .distantFuture, $0.name) < ($1.dueDay ?? .distantFuture, $1.name)
        }
    }

    private var activeAccounts: [CashAccount] {
        let archived = Set(archives.map(\.accountID))
        return accounts.filter { !archived.contains($0.id) }
    }

    private func row(_ entry: ExpectedIncome) -> some View {
        NavigationLink {
            ExpectedIncomeDetail(
                entry: entry, account: accounts.first { $0.id == entry.accountID },
                accounts: activeAccounts, today: today)
        } label: {
            Text(entry.name)
        }
    }
}
private struct ExpectedIncomeEditor: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var amount: String
    @State private var accountID: UUID?
    @State private var hasDate: Bool
    @State private var day: Date
    @State private var error: LocalizedStringKey?

    let existing: ExpectedIncome?
    let accounts: [CashAccount]

    init(existing: ExpectedIncome?, accounts: [CashAccount], today: Date) {
        self.existing = existing
        self.accounts = accounts
        let account = accounts.first { $0.id == existing?.accountID } ?? accounts.first
        _name = State(initialValue: existing?.name ?? "")
        _accountID = State(initialValue: account?.id)
        _amount = State(initialValue: "")
        _hasDate = State(initialValue: existing?.dueDay != nil)
        _day = State(initialValue: existing?.dueDay ?? today)
    }

    var body: some View {
        Form {
            Section {
                TextField("Source or name", text: $name)
                TextField("Expected amount", text: $amount).keyboardType(.decimalPad)
                Picker("Account", selection: $accountID) {
                    ForEach(accounts) {
                        Text("\($0.name) · \($0.currencyCode)").tag(Optional($0.id))
                    }
                }
                Toggle("Set expected date", isOn: $hasDate)
                    .nummusControlTint()
                if hasDate {
                    DatePicker("Expected date", selection: $day, displayedComponents: .date)
                }
            } footer: {
                Text(
                    "Expected income appears in forecasts only when it has a date. Confirm receipt after the money arrives."
                )
            }
        }
        .navigationTitle(existing == nil ? "New expected income" : "Edit expected income")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if amount.isEmpty, let existing, let currency = account?.currency,
                account?.id == existing.accountID
            {
                amount = Money(minorUnits: existing.amount, currency: currency).entryText(
                    locale: locale)
            }
        }
        .onChange(of: account?.currencyCode) { amount = "" }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var account: CashAccount? { accounts.first { $0.id == accountID } }

    private func save() {
        do {
            guard let account, let currency = account.currency else {
                throw LedgerIssue.selectAccount
            }
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                error = "Enter a source or name."
                return
            }
            let amount = try Money(entered: amount, currency: currency, locale: locale).minorUnits
            guard amount > 0 else { throw LedgerIssue.invalidAmount }
            let due = hasDate ? LedgerDates.calendar.startOfDay(for: day) : nil
            if let existing {
                let key = "income.\(existing.id)"
                let overrides = try modelContext.fetch(
                    FetchDescriptor<PaymentDateOverride>(
                        predicate: #Predicate { $0.paymentID == key }))
                existing.update(name: name, accountID: account.id, amount: amount, dueDay: due)
                for change in overrides { modelContext.delete(change) }
            } else {
                modelContext.insert(
                    ExpectedIncome(name: name, accountID: account.id, amount: amount, dueDay: due))
            }
            try LedgerDraft.commit(in: modelContext)
            WorkReminders.updateAfterSave(in: modelContext)
            dismiss()
        } catch { self.error = LedgerIssue.message(for: error) }
    }
}
struct ExpectedIncomeDetail: View {
    @Query private var parts: [ExpectedIncomePart]
    @Query private var dateOverrides: [PaymentDateOverride]
    @State private var partToReverse: ExpectedIncomePart?
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query private var entries: [LedgerEntry]
    @State private var edits = false
    @State private var confirmsReverse = false
    @State private var confirmsCancel = false
    @State private var error: LocalizedStringKey?

    let entry: ExpectedIncome
    let account: CashAccount?
    let accounts: [CashAccount]
    let today: Date

    var body: some View {
        List {
            Section {
                LabeledContent("Status") { Text(status) }
                if let account, let currency = account.currency {
                    LabeledContent("Account", value: account.name)
                    let estimate = Money(minorUnits: entry.amount, currency: currency)
                    LabeledContent("Expected", value: estimate.displayText(locale: locale))
                    let final = entries.first { $0.id == entry.ledgerID && entry.isReceived }
                    let received = try? Money.total(
                        minorUnits: activeParts.map(\.amount) + (final.map { [$0.amount] } ?? []),
                        currency: currency)
                    if let received, received.minorUnits > 0 {
                        LabeledContent("Received", value: received.displayText(locale: locale))
                        if let difference = try? received.subtracting(estimate) {
                            LabeledContent(
                                entry.isReceived ? "Difference" : "Outstanding",
                                value: (entry.isReceived
                                    ? difference
                                    : Money(
                                        minorUnits: max(0, -difference.minorUnits),
                                        currency: currency))
                                    .displayText(locale: locale))
                        }
                    }
                }
                LabeledContent(
                    "Expected date",
                    value: expectedDay.map { $0.formatted(dateStyle) }
                        ?? NummusLanguage.text("Undated"))
            }

            Section {
                if entry.isOpen {
                    if let account, let currency = account.currency {
                        NavigationLink("Confirm receipt") {
                            ExpectedReceiptForm(
                                entry: entry, currency: currency, today: today, locale: locale,
                                canPost: accounts.contains { $0.id == account.id },
                                outstanding: outstanding(currency))
                        }
                    }
                    if !accounts.isEmpty, activeParts.isEmpty {
                        Button("Edit expectation") { edits = true }
                    }
                    Button("Cancel expectation", role: .destructive) { confirmsCancel = true }
                } else if entry.isReceived {
                    Button("Reverse confirmation", role: .destructive) { confirmsReverse = true }
                } else if entry.cancelledAt != nil {
                    Button("Restore expectation") { setCancelled(false) }
                }
            }
            if let currency = account?.currency, !activeParts.isEmpty {
                Section("Partial payments") {
                    ForEach(activeParts) { part in
                        LabeledContent(
                            part.day.formatted(dateStyle),
                            value: Money(
                                minorUnits: part.amount, currency: currency
                            ).displayText(locale: locale))
                        if !entry.isReceived {
                            Button("Reverse installment", role: .destructive) {
                                partToReverse = part
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog(
            "Reverse installment?",
            isPresented: Binding(
                get: { partToReverse != nil }, set: { if !$0 { partToReverse = nil } }),
            presenting: partToReverse
        ) { part in
            Button("Reverse installment", role: .destructive) {
                do { try part.reverse(in: modelContext) } catch {
                    self.error = LedgerIssue.message(for: error)
                }
                partToReverse = nil
            }
        }
        .navigationTitle(entry.name)
        .environment(\.calendar, LedgerDates.calendar)
        .environment(\.timeZone, .gmt)
        .sheet(isPresented: $edits) {
            NavigationStack {
                ExpectedIncomeEditor(existing: entry, accounts: accounts, today: today)
            }
            .environment(\.calendar, LedgerDates.calendar)
            .environment(\.timeZone, .gmt)
        }
        .alert("Cancel expectation?", isPresented: $confirmsCancel) {
            Button("Keep", role: .cancel) {}
            Button("Cancel expectation", role: .destructive) { setCancelled(true) }
        } message: {
            Text("This removes the expected income from the forecast.")
        }
        .alert("Reverse confirmation?", isPresented: $confirmsReverse) {
            Button("Keep", role: .cancel) {}
            Button("Reverse confirmation", role: .destructive) {
                do { try entry.reverse(in: modelContext) } catch {
                    self.error = LedgerIssue.message(for: error)
                }
            }
        } message: {
            Text(
                entry.ownsEntry
                    ? "The deposit will be reversed in Money."
                    : "The matched deposit will stay in Money.")
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
    }

    private func outstanding(_ currency: Currency) -> Int64 {
        guard
            let received = try? Money.total(
                minorUnits: activeParts.map(\.amount), currency: currency)
        else { return 0 }
        return max(0, entry.amount - received.minorUnits)
    }

    private var expectedDay: Date? {
        dateOverrides.first { $0.paymentID == "income.\(entry.id)" }?.day ?? entry.dueDay
    }

    private var activeParts: [ExpectedIncomePart] {
        parts.filter { $0.expectationID == entry.id && $0.reversedAt == nil }.sorted {
            $0.day < $1.day
        }
    }

    private var status: LocalizedStringKey {
        if entry.isReceived { return "Received" }
        if entry.reversedAt != nil { return "Reversed" }
        if entry.cancelledAt != nil { return "Cancelled" }
        if !activeParts.isEmpty {
            return expectedDay.map { $0 < today } == true
                ? "Partially paid · Overdue" : "Partially paid"
        }
        if let day = expectedDay, day < today { return "Overdue" }
        return "Expected"
    }

    private func setCancelled(_ value: Bool) {
        do {
            entry.setCancelled(value)
            try LedgerDraft.commit(in: modelContext)
            WorkReminders.updateAfterSave(in: modelContext)
        } catch { self.error = LedgerIssue.message(for: error) }
    }
}
private struct ExpectedReceiptForm: View {
    @Query private var parts: [ExpectedIncomePart]
    @State private var isPartial = false
    @State private var installmentID = UUID()
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LedgerEntry.day, order: .reverse) private var entries: [LedgerEntry]
    @Query private var expectations: [ExpectedIncome]
    @Query private var payroll: [PayrollReceipt]
    @State private var matchID: UUID?
    @State private var amount: String
    @State private var day: Date
    @State private var separately = false
    @State private var error: LocalizedStringKey?

    let entry: ExpectedIncome
    let currency: Currency
    let today: Date
    let canPost: Bool

    init(
        entry: ExpectedIncome, currency: Currency, today: Date, locale: Locale, canPost: Bool,
        outstanding: Int64
    ) {
        self.entry = entry
        self.currency = currency
        self.today = today
        self.canPost = canPost
        _amount = State(
            initialValue: Money(minorUnits: outstanding, currency: currency).entryText(
                locale: locale))
        _day = State(initialValue: today)
    }

    var body: some View {
        Form {
            if !candidates.isEmpty {
                Picker("Existing deposit", selection: $matchID) {
                    Text("No match selected").tag(UUID?.none)
                    ForEach(candidates) { item in
                        Text(matchLabel(item)).tag(Optional(item.id))
                    }
                }
            }
            Toggle("Partial payment", isOn: $isPartial)
                .nummusControlTint()
            if matchID == nil {
                if canPost {
                    TextField("Received amount", text: $amount).keyboardType(.decimalPad)
                    DatePicker(
                        "Received date", selection: $day, in: ...today, displayedComponents: .date)
                    if matchingAmountAndDay {
                        Toggle("This is a separate deposit", isOn: $separately)
                            .nummusControlTint()
                    }
                } else {
                    Text(
                        "Restore the account to record a new deposit, or link a deposit already in Money."
                    )
                }
            }
        }
        .navigationTitle("Confirm receipt")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Confirm", action: save).bold()
                    .disabled(
                        (matchID == nil && !canPost)
                            || (matchID == nil && matchingAmountAndDay && !separately))
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var candidates: [LedgerEntry] {
        let used = ExpectedIncome.linkedIDs(expectations).union(PayrollPosting.linkedIDs(payroll))
            .union(ExpectedIncomePart.linkedIDs(parts))
        return entries.filter {
            ExpectedIncome.canMatch($0, accountID: entry.accountID, excluding: used)
        }
    }

    private var matchingAmountAndDay: Bool {
        guard let received = try? Money(entered: amount, currency: currency, locale: locale) else {
            return false
        }
        let date = LedgerDates.calendar.startOfDay(for: day)
        return candidates.contains { $0.amount == received.minorUnits && $0.day == date }
    }

    private func matchLabel(_ item: LedgerEntry) -> String {
        let name = item.name ?? NummusLanguage.text("Income")
        let money = Money(minorUnits: item.amount, currency: currency)
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        return "\(name) · \(money.displayText(locale: locale)) · \(item.day.formatted(style))"
    }

    private func save() {
        do {
            let match = candidates.first { $0.id == matchID }
            if matchID != nil, match == nil { throw ExpectedIncomeIssue.invalidMatch }
            let units =
                try match?.amount
                ?? Money(entered: amount, currency: currency, locale: locale).minorUnits
            try entry.receive(
                amount: units, day: day, using: match, separately: separately,
                today: today, locale: locale, in: modelContext,
                installmentID: isPartial ? installmentID : nil)
            dismiss()
        } catch ExpectedIncomeIssue.invalidInstallment {
            error = "A partial payment must be less than the outstanding amount."
        } catch ExpectedIncomeIssue.invalidMatch {
            error = "This deposit is no longer available to match."
        } catch ExpectedIncomeIssue.existingIncome {
            error = "Match the existing deposit or confirm that this is a separate deposit."
        } catch {
            self.error = LedgerIssue.message(for: error)
        }
    }
}
