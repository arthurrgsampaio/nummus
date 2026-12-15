import SwiftUI

struct ResetDataView: View {
    @Environment(NummusStore.self) private var store
    @State private var queued = false
    @State private var confirms = false
    @State private var error: LocalizedStringKey?

    var body: some View {
        Form {
            Section {
                NavigationLink("Backup and restore") { BackupSettingsView() }
            }
            Section {
                if queued {
                    Text("Erase is queued. Close Nummus completely and reopen it to start over.")
                } else {
                    Button("Erase local data", role: .destructive) { confirms = true }
                        .disabled(store.recovery == nil)
                }
            } footer: {
                Text(
                    "Erases accounts, shifts, budgets, funds, reminders and in-app recovery copies. Appearance, language and files exported to Files are kept."
                )
            }
        }
        .navigationTitle("Erase local data")
        .onAppear { queued = store.resetQueued }
        .alert("Erase all Nummus records?", isPresented: $confirms) {
            Button("Cancel", role: .cancel) {}
            Button("Erase on next launch", role: .destructive, action: queue)
        } message: {
            Text("Save a backup first if you want to keep any of these records.")
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func queue() {
        guard let recovery = store.recovery else { return }
        do {
            try recovery.queueReset()
            queued = true
        } catch {
            self.error = "Unable to queue the erase."
        }
    }
}
