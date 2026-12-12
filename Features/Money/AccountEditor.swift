import NummusCore

import SwiftData

import SwiftUI

struct AccountEditor: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query private var archives: [AccountArchive]
    @State private var name: String
    @State private var kind: AccountKind
    @State private var currency: Currency
    @State private var opening = ""
    @State private var openingDay: Date
    @State private var color: AccentColor
    @State private var error: LocalizedStringKey?
    @State private var accountAction: AccountAction?

    let account: CashAccount?
    let today: Date
    let onDeletion: () -> Void

    init(
        account: CashAccount?, currency: Currency, today: Date,
        onDeletion: @escaping () -> Void = {}
    ) {
        self.account = account
        self.today = today
        self.onDeletion = onDeletion
        _name = State(initialValue: account?.name ?? "")
        _kind = State(initialValue: account?.kind ?? .bank)
        _currency = State(initialValue: account?.currency ?? currency)
        _openingDay = State(initialValue: account?.openingDay ?? today)
        _color = State(
            initialValue: account.flatMap { AccentColor(rawValue: $0.colorKey) } ?? .indigo)
    }

    var body: some View {
        Form {
            Section {
                TextField("Account name", text: $name)
                Picker("Account type", selection: $kind) {
                    ForEach(AccountKind.allCases, id: \.self) { kind in
                        Label(kind.title, systemImage: kind.iconName).tag(kind)
                    }
                }
                if account == nil {
                    Picker("Currency", selection: $currency) {
                        ForEach(Currency.allCases, id: \.self) { currency in
                            Text(currency.rawValue).tag(currency)
                        }
                    }
                    TextField("Opening balance", text: $opening)
                        .keyboardType(.numbersAndPunctuation)
                    DatePicker(
                        "Opening date", selection: $openingDay, in: ...today,
                        displayedComponents: .date)
                } else {
                    LabeledContent("Currency", value: currency.rawValue)
                }
            } footer: {
                if account == nil {
                    Text(
                        "The opening balance is the amount at the start of the selected date. Leave it empty for zero."
                    )
                }
            }

            Section("Color") {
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
            if account != nil {
                Section {
                    Button(isArchived ? "Restore account" : "Archive account") {
                        accountAction = isArchived ? .restore : .archive
                    }
                    Button("Delete account", role: .destructive) {
                        accountAction = .delete
                    }
                } footer: {
                    Text(
                        "Archiving keeps the balance and history. Only accounts without transactions, bills, funds or expected income can be deleted."
                    )
                }
            }
        }
        .navigationTitle(account == nil ? "New account" : "Edit account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
        .alert("Confirm account change", isPresented: confirmsAction, presenting: accountAction) {
            action in
            Button("Cancel", role: .cancel) {}
            Button(action.title, role: action == .delete ? .destructive : nil) { apply(action) }
        } message: { action in
            Text(action.message)
        }
    }

    private var isArchived: Bool {
        archives.contains { $0.accountID == account?.id }
    }

    private var confirmsAction: Binding<Bool> {
        Binding(get: { accountAction != nil }, set: { if !$0 { accountAction = nil } })
    }

    private func apply(_ action: AccountAction) {
        guard let account else { return }
        do {
            switch action {
            case .delete:
                try AccountArchive.deleteUnused(account, in: modelContext)
                onDeletion()
            case .archive, .restore:
                try AccountArchive.setArchived(
                    action == .archive, accountID: account.id, in: modelContext)
                try LedgerDraft.commit(in: modelContext)
            }
            dismiss()
        } catch {
            self.error = LedgerIssue.message(for: error)
        }
    }

    private enum AccountAction {
        case archive, restore, delete

        var title: LocalizedStringKey {
            switch self {
            case .archive: "Archive account"
            case .restore: "Restore account"
            case .delete: "Delete account"
            }
        }

        var message: LocalizedStringKey {
            switch self {
            case .archive:
                "The balance and history stay visible. New transactions will require an active account."
            case .restore: "The account will be available for new transactions."
            case .delete: "The account and its opening balance will be removed."
            }
        }
    }

    private func save() {
        do {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw LedgerIssue.nameRequired }
            if let account {
                account.updateProfile(
                    name: name, kind: kind, colorKey: color.rawValue)
            } else {
                let opening = opening.trimmingCharacters(in: .whitespacesAndNewlines)
                let amount = try Money(
                    entered: opening.isEmpty ? "0" : opening, currency: currency, locale: locale)
                let day = LedgerDates.calendar.startOfDay(for: openingDay)
                guard day <= today else { throw LedgerIssue.invalidDate }
                modelContext.insert(
                    CashAccount(
                        name: name, kind: kind, opening: amount, openingDay: day,
                        colorKey: color.rawValue))
            }
            try LedgerDraft.commit(in: modelContext)
            dismiss()
        } catch {
            self.error = LedgerIssue.message(for: error)
        }
    }
}
