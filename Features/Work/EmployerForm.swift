import NummusCore

import SwiftData

import SwiftUI

struct EmployerForm: View {
    enum Mode {
        case create(Currency)
        case editProfile(Employer)
        case addTerms(Employer, percentage: Decimal?)
        case correctTerms(Employer, EmploymentTerms, percentage: Decimal?)
    }

    @Environment(\.calendar) private var calendar
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @State private var draft: EmployerDraft
    @State private var saveError: EmployerDraftError?
    @State private var confirmsDeletion = false

    let mode: Mode

    init(mode: Mode, locale: Locale = .current) {
        self.mode = mode
        var draft = EmployerDraft()
        switch mode {
        case .create(let currency):
            draft.currency = currency
        case .editProfile(let employer):
            draft.name = employer.name
            draft.color = AccentColor(rawValue: employer.colorKey) ?? .indigo
            draft.icon = EmployerIcon(rawValue: employer.iconName) ?? .briefcase
        case .addTerms(let employer, let percentage):
            if let current = employer.termsEffective(at: .now) ?? employer.nextTerms(after: .now) {
                draft.hourlyRate = Self.entryText(current.hourlyRate, locale: locale)
                draft.currency = Currency(rawValue: current.currencyCode) ?? .eur
                draft.deductionPercentage =
                    percentage.map { Self.entryText($0, locale: locale) } ?? ""
            }
        case .correctTerms(_, let terms, let percentage):
            draft.hourlyRate = Self.entryText(terms.hourlyRate, locale: locale)
            draft.currency = Currency(rawValue: terms.currencyCode) ?? .eur
            draft.effectiveDate = terms.effectiveDate
            draft.deductionPercentage = percentage.map { Self.entryText($0, locale: locale) } ?? ""
        }
        _draft = State(initialValue: draft)
    }

    var body: some View {
        Form {
            switch mode {
            case .create:
                profileFields
                termsFields
            case .editProfile:
                profileFields
            case .addTerms:
                termsFields
            case .correctTerms:
                termsFields
                Section {
                    Toggle("Refresh scheduled shift estimates", isOn: $draft.refreshScheduledShifts)
                        .nummusControlTint()
                } footer: {
                    Text("Completed shifts and recorded payments keep their original values.")
                }
                Section {
                    Button("Delete pay terms", role: .destructive) { confirmsDeletion = true }
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
            }
        }
        .alert("Could not save changes", isPresented: showsSaveError) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: {
            if let saveError {
                Text(message(for: saveError))
            }
        }
        .alert("Delete these pay terms?", isPresented: $confirmsDeletion) {
            Button("Cancel", role: .cancel) {}
            Button("Delete pay terms", role: .destructive, action: deleteTerms)
        } message: {
            Text(
                "Only unused pay terms can be deleted. Each employer must keep at least one set of terms."
            )
        }
    }

    private var profileFields: some View {
        Section("Employer") {
            TextField("Employer name", text: $draft.name)
                .textContentType(.organizationName)

            VStack(alignment: .leading, spacing: 4) {
                Text("Calendar color")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 56))], alignment: .leading) {
                    ForEach(AccentColor.allCases, id: \.self) { option in
                        colorSwatch(for: option)
                    }
                }
            }

            Picker("Icon", selection: $draft.icon) {
                ForEach(EmployerIcon.allCases, id: \.self) { option in
                    Label(option.title, systemImage: option.rawValue).tag(option)
                }
            }
        }
    }

    private func colorSwatch(for option: AccentColor) -> some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let selected = draft.color == option

        return Button {
            draft.color = option
        } label: {
            Circle()
                .fill(option.color(using: theme))
                .frame(width: 32, height: 32)
                .overlay {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(theme.text, theme.surface)
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(option.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var termsFields: some View {
        Section {
            TextField("Hourly rate", text: $draft.hourlyRate)
                .keyboardType(.decimalPad)
            Picker("Currency", selection: $draft.currency) {
                ForEach(Currency.allCases, id: \.self) { currency in
                    Text(currency.rawValue).tag(currency)
                }
            }
            DatePicker(
                "Effective date", selection: $draft.effectiveDate, displayedComponents: .date
            )
            .environment(\.calendar, termsCalendar)
            .environment(\.timeZone, termsCalendar.timeZone)
            VStack(alignment: .leading, spacing: 4) {
                Text("Estimated deduction (%)")
                    .font(.subheadline)
                    .accessibilityHidden(true)
                TextField("Optional", text: $draft.deductionPercentage)
                    .accessibilityLabel("Estimated deduction percentage")
                    .keyboardType(.decimalPad)
            }
        } header: {
            Text("Pay terms")
        } footer: {
            Text("Enter a percentage to preview estimated net pay for shifts using these terms.")
        }
    }

    private var termsCalendar: Calendar {
        let identifier: String?
        switch mode {
        case .addTerms(let employer, _):
            identifier = employer.termsByNewestDate.first?.timeZoneIdentifier
        case .correctTerms(_, let terms, _):
            identifier = terms.timeZoneIdentifier
        default:
            return calendar
        }
        guard let identifier,
            let timeZone = TimeZone(identifier: identifier)
        else { return calendar }

        var employerCalendar = calendar
        employerCalendar.timeZone = timeZone
        return employerCalendar
    }

    private var title: LocalizedStringKey {
        switch mode {
        case .create: "New employer"
        case .editProfile: "Edit employer"
        case .addTerms: "New pay terms"
        case .correctTerms: "Edit pay terms"
        }
    }

    private var showsSaveError: Binding<Bool> {
        Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })
    }

    private func save() {
        do {
            switch mode {
            case .create:
                try draft.save(in: modelContext, locale: locale, calendar: termsCalendar)
            case .editProfile(let employer):
                try draft.updateProfile(of: employer, in: modelContext)
            case .addTerms(let employer, _):
                try draft.addTerms(
                    to: employer, in: modelContext, locale: locale, calendar: termsCalendar)
            case .correctTerms(let employer, let terms, _):
                try draft.correctTerms(
                    terms, for: employer, in: modelContext, locale: locale, calendar: termsCalendar)
            }
            dismiss()
        } catch {
            saveError = error
        }
    }

    private func message(for error: EmployerDraftError) -> LocalizedStringKey {
        switch error {
        case .missingName: "Enter the employer name."
        case .invalidHourlyRate:
            "Enter a nonnegative hourly rate using your decimal separator and no grouping separators."
        case .invalidDeduction:
            "Enter a percentage from 0 to 100 using your decimal separator."
        case .duplicateEffectiveDate:
            "Pay terms already exist for this date. Choose a different date."
        case .lastTerms:
            "Add another set of pay terms before deleting this one."
        case .usedTerms:
            "These terms may be part of the shift history. You can correct them while keeping that history."
        case .saveFailed: "Nummus could not save the changes. Your form is still here. Try again."
        }
    }

    private func deleteTerms() {
        guard case .correctTerms(let employer, let terms, _) = mode else { return }
        do {
            try EmployerDraft.deleteTerms(terms, for: employer, in: modelContext)
            dismiss()
        } catch {
            saveError = error
        }
    }

    private static func entryText(_ amount: Decimal, locale: Locale) -> String {
        amount.formatted(
            .number.locale(locale).grouping(.never).precision(.significantDigits(1...38)))
    }
}
