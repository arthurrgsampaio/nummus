import NummusCore
import SwiftData
import SwiftUI

enum FundIcon: String, CaseIterable {
    case savings = "banknote"
    case emergency = "shield"
    case travel = "airplane"
    case home = "house"
    case shopping = "bag"

    var title: LocalizedStringKey {
        switch self {
        case .savings: "Savings"
        case .emergency: "Emergency"
        case .travel: "Travel"
        case .home: "Home"
        case .shopping: "Shopping"
        }
    }
}

extension FundIssue {
    static func message(for error: any Error) -> LocalizedStringKey {
        switch error {
        case FundIssue.nameRequired: "Enter a fund name."
        case FundIssue.positiveTarget: "Enter a goal greater than zero."
        case FundIssue.insufficientUnreserved: "This account does not have enough unreserved money."
        case FundIssue.withdrawalExceedsFund:
            "This withdrawal exceeds the fund balance available on that date."
        default: LedgerIssue.message(for: error)
        }
    }
}

struct FundEditor: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @State private var accountID: UUID
    @State private var name: String
    @State private var amount: String
    @State private var hasDeadline: Bool
    @State private var deadline: Date
    @State private var color: AccentColor
    @State private var icon: FundIcon
    @State private var error: LocalizedStringKey?

    let fund: SavingsFund?
    let accounts: [CashAccount]

    init(
        fund: SavingsFund?, account: CashAccount, accounts: [CashAccount], today: Date,
        locale: Locale
    ) {
        self.fund = fund
        self.accounts = accounts
        _accountID = State(initialValue: account.id)
        _name = State(initialValue: fund?.name ?? "")
        _amount = State(
            initialValue: fund.flatMap { value in
                account.currency.map {
                    Money(minorUnits: value.target, currency: $0).entryText(locale: locale)
                }
            } ?? "")
        _hasDeadline = State(initialValue: fund?.deadline != nil)
        _deadline = State(initialValue: fund?.deadline ?? today)
        _color = State(initialValue: fund.flatMap { AccentColor(rawValue: $0.colorKey) } ?? .forest)
        _icon = State(initialValue: fund.flatMap { FundIcon(rawValue: $0.iconName) } ?? .savings)
    }

    var body: some View {
        Form {
            Section {
                TextField("Fund name", text: $name)
                TextField("Goal amount", text: $amount).keyboardType(.decimalPad)
                if fund == nil {
                    Picker("Linked account", selection: $accountID) {
                        ForEach(accounts) { account in
                            Text("\(account.name) · \(account.currencyCode)").tag(account.id)
                        }
                    }
                } else if let account {
                    LabeledContent("Linked account", value: account.name)
                }
                Toggle("Set deadline", isOn: $hasDeadline)
                if hasDeadline {
                    DatePicker("Deadline", selection: $deadline, displayedComponents: .date)
                }
            } footer: {
                Text("This fund reserves money already held in the linked account.")
            }
            Section("Appearance") {
                Picker("Icon", selection: $icon) {
                    ForEach(FundIcon.allCases, id: \.self) { icon in
                        Label(icon.title, systemImage: icon.rawValue).tag(icon)
                    }
                }
                HStack {
                    ForEach(AccentColor.allCases, id: \.self) { option in
                        Button {
                            color = option
                        } label: {
                            Circle().fill(
                                option.color(using: NummusTheme(colorScheme: colorScheme))
                            )
                            .frame(width: 28, height: 28)
                            .overlay {
                                if option == color {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(NummusTheme(colorScheme: colorScheme).text)
                                }
                            }
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(option.title))
                        .accessibilityAddTraits(option == color ? .isSelected : [])
                    }
                }
            }
        }
        .navigationTitle(fund == nil ? "New fund" : "Edit fund")
        .navigationBarTitleDisplayMode(.inline)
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
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw FundIssue.nameRequired }
            guard let currency = account?.currency else { throw LedgerIssue.selectAccount }
            let target = try Money(entered: amount, currency: currency, locale: locale)
            guard target.minorUnits > 0 else { throw FundIssue.positiveTarget }
            let due = hasDeadline ? LedgerDates.calendar.startOfDay(for: deadline) : nil
            if let fund {
                fund.update(
                    name: name, target: target.minorUnits, deadline: due, colorKey: color.rawValue,
                    iconName: icon.rawValue)
            } else {
                modelContext.insert(
                    SavingsFund(
                        accountID: accountID, name: name, target: target.minorUnits,
                        deadline: due, colorKey: color.rawValue, iconName: icon.rawValue))
            }
            try LedgerDraft.commit(in: modelContext)
            dismiss()
        } catch {
            self.error = FundIssue.message(for: error)
        }
    }
}

struct FundMovementForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @State private var draft: FundMovementDraft
    @State private var error: LocalizedStringKey?

    let fund: SavingsFund
    let account: CashAccount
    let current: Money
    let today: Date

    init(fund: SavingsFund, account: CashAccount, current: Money, isWithdrawal: Bool, today: Date) {
        self.fund = fund
        self.account = account
        self.current = current
        self.today = today
        _draft = State(initialValue: FundMovementDraft(isWithdrawal: isWithdrawal, day: today))
    }

    var body: some View {
        Form {
            Section {
                TextField("Amount", text: $draft.amount)
                    .font(.title2.monospacedDigit()).keyboardType(.decimalPad)
                LabeledContent("Account", value: account.name)
                DatePicker(
                    "Date", selection: $draft.day, in: account.openingDay...today,
                    displayedComponents: .date)
                TextField("Note (optional)", text: $draft.note, axis: .vertical)
            }
            Section {
                LabeledContent("Currently reserved", value: current.displayText(locale: locale))
                if let preview {
                    LabeledContent("After movement", value: preview.displayText(locale: locale))
                }
            } footer: {
                Text(
                    draft.isWithdrawal
                        ? "The money becomes unreserved in the same account."
                        : "This moves money into the reserved balance of the same account.")
            }
        }
        .navigationTitle(draft.isWithdrawal ? "Withdraw from fund" : "Add to fund")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Confirm", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var preview: Money? {
        guard
            let change = try? Money(
                entered: draft.amount, currency: current.currency, locale: locale),
            change.minorUnits > 0
        else { return nil }
        return try? (draft.isWithdrawal ? current.subtracting(change) : current.adding(change))
    }

    private func save() {
        do {
            try draft.save(to: fund, today: today, locale: locale, in: modelContext)
            dismiss()
        } catch {
            self.error = FundIssue.message(for: error)
        }
    }
}
