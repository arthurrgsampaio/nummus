import SwiftUI

struct RootTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: Tab = .home
    @State private var budgetStackID = UUID()
    @Environment(BillNotificationRoute.self) private var billRoute
    @Binding var appearance: AppAppearance

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                HomeView(
                    appearance: $appearance, openMoney: { selectedTab = .money },
                    openWork: { selectedTab = .work },
                    openBudget: {
                        budgetStackID = UUID()
                        selectedTab = .budget
                    })
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }
            .tag(Tab.home)

            ZStack {
                LocalStorageView {
                    NavigationStack {
                        WorkCalendarView(isActive: selectedTab == .work)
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
                    .id(budgetStackID)
                }
            }
            .tabItem {
                Label("Budget", systemImage: "chart.pie")
            }
            .tag(Tab.budget)
            ZStack {
                LocalStorageView {
                    NavigationStack {
                        FundsView { selectedTab = .money }
                    }
                }
            }
            .tabItem {
                Label("Funds", systemImage: "banknote")
            }
            .tag(Tab.funds)
        }
        .onChange(of: billRoute.occurrenceID, initial: true) { _, occurrenceID in
            if occurrenceID != nil { selectedTab = .budget }
        }
        .onChange(of: billRoute.shiftID, initial: true) { _, id in
            if id != nil { selectedTab = .work }
        }
        .onChange(of: billRoute.periodID, initial: true) { _, id in
            if id != nil { selectedTab = .work }
        }
        .onChange(of: billRoute.expectationID, initial: true) { _, id in
            if id != nil { selectedTab = .money }
        }
        .onChange(of: billRoute.calendarRequest, initial: true) { _, value in
            if value != nil { selectedTab = .budget }
        }
        .onChange(of: billRoute.planning, initial: true) { _, topic in
            switch topic {
            case .backup: selectedTab = .home
            case .projectedShortfall, .monthlySavings: selectedTab = .budget
            default: break
            }
        }
        .background(NummusTheme(colorScheme: colorScheme).background.ignoresSafeArea())
    }

    private enum Tab: Hashable {
        case home, work, money, budget, funds
    }

}
