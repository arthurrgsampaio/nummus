import SwiftData
import SwiftUI

struct LocalStorageView<Content: View>: View {
    @Environment(NummusStore.self) private var store
    @ViewBuilder let content: () -> Content

    var body: some View {
        switch store.result {
        case .success(let container):
            content()
                .modelContainer(container)
        case .failure:
            ContentUnavailableView {
                Label(
                    "Local storage unavailable", systemImage: "externaldrive.badge.exclamationmark")
            } description: {
                Text("Nummus could not open its local storage.")
            } actions: {
                Button("Try again", action: store.open)
                    .buttonStyle(.bordered)
            }
        case nil:
            ProgressView("Opening local storage")
                .task { store.open() }
        }
    }
}
