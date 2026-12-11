import SwiftUI

struct DiagnosticsView: View {
    var body: some View {
        LocalStorageView {
            InfrastructureView()
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }
}
