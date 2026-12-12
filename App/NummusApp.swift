import SwiftUI

@main
struct NummusApp: App {
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    @UIApplicationDelegateAdaptor(BillNotificationDelegate.self) private var notificationDelegate
    @State private var store = NummusStore()
    @State private var billRoute = BillNotificationRoute.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabView(appearance: $appearance)
                .environment(store)
                .environment(billRoute)
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    store.open()
                    if case .success(let container) = store.result {
                        await BillNotifications.refresh(in: container.mainContext)
                    }
                }
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
