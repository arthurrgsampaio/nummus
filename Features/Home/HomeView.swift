import SwiftUI

struct HomeView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var appearance: AppAppearance

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)

        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 12) {
                    NummusMark()
                    Text("Your time. Your money. Your future.")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("Manage your employers in Work.")
                        .foregroundStyle(theme.secondaryText)
                }
                .multilineTextAlignment(.center)

                Label("Your data stays on this iPhone.", systemImage: "lock.shield")
                    .font(.callout)
                    .foregroundStyle(theme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 17))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(theme.text)
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Welcome")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView(appearance: $appearance)
                } label: {
                    Label("Settings", systemImage: "gearshape")
                        .labelStyle(.iconOnly)
                }
            }
        }
    }
}
