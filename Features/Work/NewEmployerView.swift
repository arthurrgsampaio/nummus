import NummusCore
import SwiftData
import SwiftUI

struct NewEmployerView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @State private var draft = EmployerDraft()
    @State private var saveError: EmployerDraftError?

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)

        Form {
            Section("Employer") {
                TextField("Employer name", text: $draft.name)
                    .textContentType(.organizationName)

                Picker("Calendar color", selection: $draft.color) {
                    ForEach(EmployerColor.allCases, id: \.self) { option in
                        Label {
                            Text(option.title)
                        } icon: {
                            Image(systemName: "circle.fill")
                                .foregroundStyle(option.color(using: theme))
                        }
                        .tag(option)
                    }
                }
                Picker("Icon", selection: $draft.icon) {
                    ForEach(EmployerIcon.allCases, id: \.self) { option in
                        Label(option.title, systemImage: option.rawValue).tag(option)
                    }
                }
            }

            Section("Initial pay terms") {
                TextField("Hourly rate", text: $draft.hourlyRate)
                    .keyboardType(.decimalPad)
                Picker("Currency", selection: $draft.currency) {
                    Text("Select a currency").tag(nil as Currency?)
                    ForEach(Currency.allCases, id: \.self) { currency in
                        Text(currency.rawValue).tag(Optional(currency))
                    }
                }
                DatePicker(
                    "Effective date", selection: $draft.effectiveDate, displayedComponents: .date)
            }
        }
        .navigationTitle("New employer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
            }
        }
        .alert("Could not save employer", isPresented: showsSaveError) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: {
            if let saveError {
                Text(message(for: saveError))
            }
        }
    }

    private var showsSaveError: Binding<Bool> {
        Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })
    }

    private func save() {
        do {
            try draft.save(in: modelContext, locale: locale, calendar: calendar)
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
        case .missingCurrency: "Choose the currency for this hourly rate."
        case .saveFailed: "Nummus could not save the employer. Your form is still here. Try again."
        }
    }
}
