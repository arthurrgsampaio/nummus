import NummusCore
import SwiftData
import SwiftUI

struct AccountEditor: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @State private var name: String
    @State private var kind: AccountKind
    @State private var currency: Currency
    @State private var opening = ""
    @State private var openingDay: Date
    @State private var color: AccentColor
    @State private var icon: AccountIcon
    @State private var error: LocalizedStringKey?

    let account: CashAccount?
    let today: Date

    init(account: CashAccount?, currency: Currency, today: Date) {
        self.account = account
        self.today = today
        _name = State(initialValue: account?.name ?? "")
        _kind = State(initialValue: account?.kind ?? .bank)
        _currency = State(initialValue: account?.currency ?? currency)
        _openingDay = State(initialValue: account?.openingDay ?? today)
        _color = State(
            initialValue: account.flatMap { AccentColor(rawValue: $0.colorKey) } ?? .forest)
        _icon = State(initialValue: account.flatMap { AccountIcon(rawValue: $0.iconName) } ?? .bank)
    }

    var body: some View {
        Form {
            Section {
                TextField("Account name", text: $name)
                Picker("Account type", selection: $kind) {
                    ForEach(AccountKind.allCases, id: \.self) { kind in
                        Text(kind.title).tag(kind)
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

            Section("Appearance") {
                Picker("Icon", selection: $icon) {
                    ForEach(AccountIcon.allCases, id: \.self) { icon in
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
        .navigationTitle(account == nil ? "New account" : "Edit account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        do {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw LedgerIssue.nameRequired }
            if let account {
                account.updateProfile(
                    name: name, kind: kind, colorKey: color.rawValue, iconName: icon.rawValue)
            } else {
                let opening = opening.trimmingCharacters(in: .whitespacesAndNewlines)
                let amount = try Money(
                    entered: opening.isEmpty ? "0" : opening, currency: currency, locale: locale)
                let day = LedgerDates.calendar.startOfDay(for: openingDay)
                guard day <= today else { throw LedgerIssue.invalidDate }
                modelContext.insert(
                    CashAccount(
                        name: name, kind: kind, opening: amount, openingDay: day,
                        colorKey: color.rawValue,
                        iconName: icon.rawValue))
            }
            try LedgerDraft.commit(in: modelContext)
            dismiss()
        } catch {
            self.error = LedgerIssue.message(for: error)
        }
    }
}
