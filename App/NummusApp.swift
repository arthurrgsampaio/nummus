import SwiftUI

@main
struct NummusApp: App {
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    var body: some Scene {
        WindowGroup {
            RootTabView(appearance: $appearance)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
