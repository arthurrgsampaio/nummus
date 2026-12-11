import SwiftUI

struct RootTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var appearance: AppAppearance

    var body: some View {
        TabView {
            NavigationStack {
                HomeView(appearance: $appearance)
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }

            LocalStorageView {
                NavigationStack {
                    WorkCalendarView()
                        .navigationTitle("Work")
                }
            }
            .tabItem {
                Label("Work", systemImage: "calendar")
            }
            emptyTab("Money", emptyTitle: "No accounts yet", systemImage: "wallet.bifold")
            emptyTab("Budget", emptyTitle: "No budget yet", systemImage: "chart.pie")
            emptyTab("Funds", emptyTitle: "No funds yet", systemImage: "banknote")
        }
        .tint(NummusTheme(colorScheme: colorScheme).accent)
    }

    private func emptyTab(
        _ title: LocalizedStringKey,
        emptyTitle: LocalizedStringKey,
        systemImage: String
    ) -> some View {
        NavigationStack {
            ContentUnavailableView(emptyTitle, systemImage: systemImage)
                .navigationTitle(title)
        }
        .tabItem {
            Label(title, systemImage: systemImage)
        }
    }
}
