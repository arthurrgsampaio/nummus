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
    @Binding var appearance: AppAppearance

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    ForEach(AppAppearance.allCases, id: \.self) { option in
                        Text(option.title)
                            .tag(option)
                    }
                }
                .pickerStyle(.navigationLink)
            }

            Section("Testing") {
                NavigationLink("Diagnostics") {
                    InfrastructureView()
                        .navigationTitle("Diagnostics")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        .navigationTitle("Settings")
    }
}
