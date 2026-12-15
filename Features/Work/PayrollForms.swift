import NummusCore
import SwiftData
import SwiftUI

extension PayrollIssue {
    static func message(for error: any Error) -> LocalizedStringKey {
        switch error {
        case PayrollIssue.finalized: "Only draft payslips can be changed."
        case PayrollIssue.futureReceipt: "Choose a payment date no later than today."
        case PayrollIssue.invalidPaidTime: "Enter whole hours and minutes from 0 to 59."
        case PayrollIssue.invalidPeriod: "The work period must end on or after it starts."
        case PayrollIssue.currencyMismatch: "The payslip and account must use the same currency."
        case PayrollIssue.duplicateReceipt:
            "A matching receipt is already confirmed. Review its reference and amount."
        case PayrollIssue.existingIncomeAvailable:
            "Matching income already exists in this account. Link it or confirm these are separate receipts."
        case PayrollIssue.invalidMatch: "That transaction is no longer available to link."
        case PayrollIssue.missingPayment: "The linked income could not be found."
        default: LedgerIssue.message(for: error)
        }
    }
}
struct PayrollEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @State private var draft: PayrollDraft
    @State private var employerID: UUID
    @State private var error: LocalizedStringKey?

    let employers: [Employer]
    let today: Date
    let receipt: PayrollReceipt?

    init(
        draft: PayrollDraft, employerID: UUID, employers: [Employer], today: Date,
        receipt: PayrollReceipt?
    ) {
        _draft = State(initialValue: draft)
        _employerID = State(initialValue: employerID)
        self.employers = employers
        self.today = today
        self.receipt = receipt
    }

    var body: some View {
        Form {
            Section {
                if receipt == nil {
                    Picker("Employer", selection: $employerID) {
                        ForEach(employers) { employer in Text(employer.name).tag(employer.id) }
                    }
                }
                Picker("Currency", selection: $draft.currency) {
                    ForEach(Currency.allCases, id: \.self) { currency in
                        Text(currency.rawValue).tag(currency)
                    }
                }
                TextField("Net received", text: $draft.net).font(.title2.monospacedDigit())
                    .keyboardType(.decimalPad)
                DatePicker(
                    "Payment date", selection: $draft.receivedDay, in: ...today,
                    displayedComponents: .date)
            } footer: {
                Text(
                    "A draft does not change your balance. Confirm the receipt after the money arrives."
                )
            }
            Section {
                DisclosureGroup("Payslip breakdown (optional)") {
                    TextField("Paid hours (optional)", text: $draft.paidHours).keyboardType(
                        .numberPad)
                    TextField("Additional paid minutes", text: $draft.paidMinutes).keyboardType(
                        .numberPad)
                    TextField("Gross pay", text: $draft.gross).keyboardType(.decimalPad)
                    TextField("PAYE", text: $draft.paye).keyboardType(.numbersAndPunctuation)
                    TextField("USC", text: $draft.usc).keyboardType(.numbersAndPunctuation)
                    TextField("PRSI", text: $draft.prsi).keyboardType(.numbersAndPunctuation)
                    TextField("Other deductions", text: $draft.otherDeductions).keyboardType(
                        .numbersAndPunctuation)
                }
                TextField("Expected net (optional)", text: $draft.expectedNet).keyboardType(
                    .decimalPad)
                Toggle("Record work period", isOn: $draft.hasPeriod)
                    .nummusControlTint()
                if draft.hasPeriod {
                    DatePicker(
                        "Period start", selection: $draft.periodStart, displayedComponents: .date)
                    DatePicker(
                        "Period end", selection: $draft.periodEnd, displayedComponents: .date)
                }
                TextField("Payslip reference (optional)", text: $draft.reference)
                TextField("Note (optional)", text: $draft.note, axis: .vertical)
            }
        }
        .navigationTitle(receipt == nil ? "New payslip" : "Edit payslip")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: draft.currency) {
            draft.net = ""
            draft.gross = ""
            draft.paye = ""
            draft.usc = ""
            draft.prsi = ""
            draft.otherDeductions = ""
            draft.expectedNet = ""
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save draft", action: save).bold()
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        do {
            try draft.save(
                employerID: employerID, editing: receipt, today: today, locale: locale,
                in: modelContext)
            dismiss()
        } catch {
            self.error = PayrollIssue.message(for: error)
        }
    }
}
struct PayrollConfirmForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query private var entries: [LedgerEntry]
    @Query private var receipts: [PayrollReceipt]
    @Query private var expectations: [ExpectedIncome]
    @Query private var expectedIncomeParts: [ExpectedIncomePart]
    @State private var accountID: UUID?
    @State private var matchID: UUID?
    @State private var recordSeparately = false
    @State private var error: LocalizedStringKey?

    let receipt: PayrollReceipt
    let accounts: [CashAccount]
    let today: Date

    init(receipt: PayrollReceipt, accounts: [CashAccount], today: Date) {
        self.receipt = receipt
        self.accounts = accounts
        self.today = today
        _accountID = State(initialValue: accounts.first?.id)
    }

    var body: some View {
        Form {
            Section {
                if let currency = receipt.currency {
                    LabeledContent(
                        "Net received",
                        value: Money(minorUnits: receipt.net, currency: currency)
                            .displayText(locale: locale))
                }
                Picker("Destination account", selection: $accountID) {
                    ForEach(accounts) { account in Text(account.name).tag(Optional(account.id)) }
                }
            }
            if !matches.isEmpty {
                Section {
                    Picker("Existing income", selection: $matchID) {
                        Text("Choose transaction").tag(UUID?.none)
                        ForEach(matches) { entry in
                            Text(entry.name ?? entry.note ?? NummusLanguage.text("Income")).tag(
                                Optional(entry.id))
                        }
                    }
                    if matchID == nil {
                        Toggle("This is a separate receipt", isOn: $recordSeparately)
                            .nummusControlTint()
                    }
                } footer: {
                    Text("Link matching income to keep one deposit in Money.")
                }
            }
        }
        .navigationTitle("Confirm receipt")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: accountID) {
            matchID = nil
            recordSeparately = false
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Confirm", action: confirm).bold()
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var account: CashAccount? {
        accounts.first { $0.id == accountID }
    }

    private var matches: [LedgerEntry] {
        guard let account else { return [] }
        let linked = PayrollPosting.linkedIDs(receipts).union(
            ExpectedIncome.linkedIDs(expectations)
        ).union(ExpectedIncomePart.linkedIDs(expectedIncomeParts))
        return entries.filter {
            PayrollPosting.matches($0, receipt: receipt, account: account, linkedIDs: linked)
        }
    }

    private func confirm() {
        do {
            guard let account else { throw LedgerIssue.selectAccount }
            let match = entries.first { $0.id == matchID }
            try PayrollPosting.confirm(
                receipt, account: account, match: match,
                recordSeparately: recordSeparately, today: today, locale: locale, in: modelContext)
            dismiss()
        } catch {
            self.error = PayrollIssue.message(for: error)
        }
    }
}
