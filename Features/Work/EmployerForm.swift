import NummusCore
import SwiftData
import SwiftUI

struct EmployerForm: View {
    enum Mode {
        case create(Currency)
        case editProfile(Employer)
        case addTerms(Employer)
    }

    @Environment(\.calendar) private var calendar
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @State private var draft: EmployerDraft
    @State private var saveError: EmployerDraftError?

    let mode: Mode

    init(mode: Mode) {
        self.mode = mode
        var draft = EmployerDraft()
        switch mode {
        case .create(let currency):
            draft.currency = currency
        case .editProfile(let employer):
            draft.name = employer.name
            draft.color = EmployerColor(rawValue: employer.colorKey) ?? .forest
            draft.icon = EmployerIcon(rawValue: employer.iconName) ?? .briefcase
        case .addTerms(let employer):
            draft.currency =
                employer.termsByNewestDate.first.flatMap {
                    Currency(rawValue: $0.currencyCode)
                } ?? .eur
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
    }

    private var profileFields: some View {
        Section("Employer") {
            TextField("Employer name", text: $draft.name)
                .textContentType(.organizationName)

            VStack(alignment: .leading, spacing: 4) {
                Text("Calendar color")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 56))], alignment: .leading) {
                    ForEach(EmployerColor.allCases, id: \.self) { option in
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

    private func colorSwatch(for option: EmployerColor) -> some View {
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
        guard case .addTerms(let employer) = mode,
            let identifier = employer.termsByNewestDate.first?.timeZoneIdentifier,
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
            case .addTerms(let employer):
                try draft.addTerms(
                    to: employer, in: modelContext, locale: locale, calendar: termsCalendar)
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
        case .saveFailed: "Nummus could not save the changes. Your form is still here. Try again."
        }
    }
}
