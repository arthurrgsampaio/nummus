import SwiftData
import SwiftUI

struct DiagnosticsView: View {
    @State private var store: Result<ModelContainer, any Error>?

    var body: some View {
        Group {
            switch store {
            case .success(let container):
                InfrastructureView()
                    .modelContainer(container)
            case .failure:
                ContentUnavailableView {
                    Label(
                        "Local storage unavailable",
                        systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("Nummus could not open the saved counter.")
                } actions: {
                    Button("Try again", action: openStore)
                        .buttonStyle(.bordered)
                }
            case nil:
                ProgressView("Opening local storage")
                    .task { openStore() }
            }
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func openStore() {
        store = Result { try InfrastructureCounter.makeContainer() }
    }
}
