import SwiftUI

@main
struct NummusApp: App {
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    @State private var store = NummusStore()

    var body: some Scene {
        WindowGroup {
            RootTabView(appearance: $appearance)
                .environment(store)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
