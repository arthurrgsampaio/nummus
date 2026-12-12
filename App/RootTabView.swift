import SwiftUI

struct RootTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: Tab = .home
    @Binding var appearance: AppAppearance

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                HomeView(appearance: $appearance)
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }
            .tag(Tab.home)

            ZStack {
                LocalStorageView {
                    NavigationStack {
                        WorkCalendarView()
                            .navigationTitle("Work")
                    }
                }
            }
            .tabItem {
                Label("Work", systemImage: "calendar")
            }
            .tag(Tab.work)
            ZStack {
                LocalStorageView {
                    NavigationStack {
                        MoneyView()
                    }
                }
            }
            .tabItem {
                Label("Money", systemImage: "wallet.bifold")
            }
            .tag(Tab.money)
            ZStack {
                LocalStorageView {
                    NavigationStack {
                        BudgetView { selectedTab = .money }
                    }
                }
            }
            .tabItem {
                Label("Budget", systemImage: "chart.pie")
            }
            .tag(Tab.budget)
            emptyTab("Funds", emptyTitle: "No funds yet", systemImage: "banknote")
                .tag(Tab.funds)
        }
        .tint(NummusTheme(colorScheme: colorScheme).accent)
    }

    private enum Tab: Hashable {
        case home, work, money, budget, funds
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
