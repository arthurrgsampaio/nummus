import NummusCore
import SwiftUI

@main
struct NummusApp: App {
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @AppStorage(NummusLanguage.storageKey) private var language: NummusLanguage = .system
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(ExchangeRates.onlineKey) private var updatesRates = false
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur

    @UIApplicationDelegateAdaptor(BillNotificationDelegate.self) private var notificationDelegate
    @State private var store = NummusStore()
    @State private var weeklyBackup = WeeklyBackup()
    @State private var protection = AppProtection()
    @AppStorage(AppProtection.preferenceKey) private var requiresUnlock = false
    @State private var billRoute = BillNotificationRoute.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            let covered = scenePhase != .active || (requiresUnlock && !protection.unlocked)
            ZStack {
                RootTabView(appearance: $appearance)
                    .id(language)
                    .accessibilityHidden(covered)
                    .allowsHitTesting(!covered)
                if covered {
                    AppCover(asksToUnlock: scenePhase == .active && requiresUnlock)
                }
            }
            .environment(\.locale, language.locale)
            .tint(NummusTheme(colorScheme: appearance.colorScheme ?? colorScheme).accent)
            .environment(protection)
            .environment(store)
            .environment(weeklyBackup)
            .environment(billRoute)
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                store.open()
                if case .success(let container) = store.result {
                    await weeklyBackup.runIfDue(storeURL: store.backupSource)
                    await BillNotifications.refresh(in: container.mainContext)
                    await WorkReminders.refresh(in: container.mainContext)
                    if updatesRates {
                        try? await ExchangeRates.refresh(
                            reporting: reportingCurrency, in: container.mainContext)
                    }
                }
            }
            .onChange(of: language) {
                BillNotificationDelegate.registerCategories()
                if case .success(let container) = store.result {
                    Task {
                        await BillNotifications.refresh(in: container.mainContext)
                        await WorkReminders.refresh(in: container.mainContext)
                    }
                }
            }
            .onChange(of: scenePhase) {
                if scenePhase == .background { protection.lock() }
            }
            .preferredColorScheme(appearance.colorScheme)
        }
        .backgroundTask(.appRefresh(WeeklyBackup.taskID)) {
            await weeklyBackup.runIfDue(storeURL: store.backupSource)
        }
    }
}
