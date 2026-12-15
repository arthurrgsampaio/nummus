import Foundation
import NummusCore
import SwiftUI

enum AppAppearance: String, CaseIterable {
    case system
    case light
    case dark

    static let storageKey = "appearance"

    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct SettingsView: View {
    static let reportingCurrencyKey = "reportingCurrency"

    @Environment(\.locale) private var locale
    @AppStorage(NummusLanguage.storageKey) private var language: NummusLanguage = .system
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @AppStorage("work.travelGapMinutes") private var travelGap = 0
    @Binding var appearance: AppAppearance

    var body: some View {
        Form {
            Section {
                NavigationLink {
                    LanguageSettingsView(language: $language)
                } label: {
                    LabeledContent("Language") { LanguageName(language) }
                }
                .accessibilityIdentifier("app-language")
            }
            Section("Appearance & Currency") {
                Picker("Theme", selection: $appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { option in
                        Text(option.title)
                            .tag(option)
                    }
                }
                .pickerStyle(.navigationLink)

                Picker("Reporting currency", selection: $reportingCurrency) {
                    ForEach(Currency.allCases, id: \.self) { currency in
                        Text(currencyLabel(currency)).tag(currency)
                    }
                }
                .pickerStyle(.navigationLink)

                NavigationLink("Exchange rates") {
                    LocalStorageView { ExchangeRatesView() }
                }
            }

            Section("Data and Privacy") {
                NavigationLink("Backup and restore") { BackupSettingsView() }
                NavigationLink("Privacy") { PrivacySettingsView() }
                NavigationLink("Erase local data") { ResetDataView() }
            }

            Section("Work") {
                Picker("Travel time between employers", selection: $travelGap) {
                    Text("Off").tag(0)
                    ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                        Text(minutesText(minutes)).tag(minutes)
                    }
                }
                .pickerStyle(.navigationLink)
            }

            Section("Notifications") {
                NavigationLink("Notification preferences") {
                    LocalStorageView { ReminderSettingsView() }
                }
            }

            Section("Testing") {
                NavigationLink("Diagnostics") {
                    DiagnosticsView()
                }
            }
        }
        .nummusCanvas()
        .navigationTitle("Settings")
    }

    private func currencyLabel(_ currency: Currency) -> String {
        let code = currency.rawValue
        let name = locale.localizedString(forCurrencyCode: code)
        return name.map { "\(code) - \($0)" } ?? code
    }
}
