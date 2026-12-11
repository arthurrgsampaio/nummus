import SwiftData
import SwiftUI

@main
struct NummusApp: App {
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system
    @State private var store: Result<ModelContainer, any Error>?

    var body: some Scene {
        WindowGroup {
            Group {
                switch store {
                case .success(let container):
                    RootTabView(appearance: $appearance)
                        .modelContainer(container)
                case .failure:
                    ContentUnavailableView {
                        Label(
                            "Local storage unavailable",
                            systemImage: "externaldrive.badge.exclamationmark")
                    } description: {
                        Text("Nummus could not open its local storage.")
                    } actions: {
                        Button("Try again", action: openStore)
                            .buttonStyle(.bordered)
                    }
                case nil:
                    ProgressView("Opening local storage")
                        .task { openStore() }
                }
            }
            .preferredColorScheme(appearance.colorScheme)
        }
    }

    private func openStore() {
        store = Result { try InfrastructureCounter.makeContainer() }
    }
}
