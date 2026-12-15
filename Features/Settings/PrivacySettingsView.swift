import SwiftUI

struct PrivacySettingsView: View {
    @Environment(AppProtection.self) private var protection
    @AppStorage(AppProtection.preferenceKey) private var enabled = false
    @State private var failed = false

    var body: some View {
        Form {
            Section {
                LabeledContent(
                    "App lock",
                    value: enabled ? NummusLanguage.text("On") : NummusLanguage.text("Off"))
                Button(enabled ? "Disable app lock" : "Enable app lock") {
                    Task {
                        if await protection.authenticate() {
                            enabled.toggle()
                        } else {
                            failed = true
                        }
                    }
                }
                .disabled(protection.authenticating)
            } footer: {
                Text(
                    "Use Face ID or your device passcode when returning to Nummus. The app lock controls access to the interface."
                )
            }
        }
        .navigationTitle("Privacy")
        .alert("Authentication unavailable", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your device passcode and try again.")
        }
    }
}
struct AppCover: View {
    @Environment(AppProtection.self) private var protection
    @Environment(\.colorScheme) private var colorScheme
    @State private var failed = false

    let asksToUnlock: Bool

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        ZStack {
            theme.background.ignoresSafeArea()
            if asksToUnlock {
                VStack(spacing: 16) {
                    NummusMark()
                    Text("Nummus is locked").font(.title2.bold())
                    Button {
                        Task { failed = !(await protection.authenticate()) }
                    } label: {
                        Label("Unlock", systemImage: "lock.open")
                    }
                    .buttonStyle(.borderedProminent)
                    .nummusControlTint()
                    .disabled(protection.authenticating)
                    if failed {
                        Text("Authentication failed. Try again with Face ID or your passcode.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding()
                .multilineTextAlignment(.center)
            }
        }
    }
}
