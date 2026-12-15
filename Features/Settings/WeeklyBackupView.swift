import SwiftUI
import UniformTypeIdentifiers

struct WeeklyBackupView: View {
    @Environment(WeeklyBackup.self) private var backup
    @Environment(NummusStore.self) private var store
    @State private var showsFolderPicker = false
    @State private var error: LocalizedStringKey?

    var body: some View {
        Form {
            Section {
                Button {
                    showsFolderPicker = true
                } label: {
                    Label(
                        backup.isEnabled ? "Change backup folder" : "Choose backup folder",
                        systemImage: "folder")
                }
                .disabled(backup.busy || store.archiveURL == nil)
                if let date = backup.lastBackup {
                    LabeledContent("Last backup") {
                        Text(date, format: .dateTime.day().month().year().hour().minute())
                    }
                }
                if backup.busy { ProgressView("Saving backup") }
                if backup.failed {
                    Label(
                        "Could not save the weekly backup. Check the folder.",
                        systemImage: "exclamationmark.triangle")
                }
                if backup.isEnabled {
                    Button("Turn off weekly backups") { backup.disable() }.disabled(backup.busy)
                }
            } footer: {
                Text(
                    "Choose a private folder outside Nummus, such as iCloud Drive. The app replaces one unencrypted backup file each week when iOS lets it run. If it misses a week, it tries when you next open the app."
                )
            }
        }
        .navigationTitle("Weekly backup")
        .fileImporter(isPresented: $showsFolderPicker, allowedContentTypes: [.folder]) { result in
            do {
                try backup.chooseFolder(result.get())
                Task { await backup.runIfDue(storeURL: store.backupSource) }
            } catch {
                self.error = "Unable to use this backup folder."
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }
}
