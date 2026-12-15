import SwiftUI
import UniformTypeIdentifiers

struct BackupSettingsView: View {
    @Environment(NummusStore.self) private var store
    @State private var protectsExport = false
    @State private var exportPassword = ""
    @State private var confirmation = ""
    @State private var encryptedImport: EncryptedBackup?
    @State private var importPassword = ""
    @State private var document: NummusBackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var busy = false
    @State private var pending = false
    @State private var preview: ArchivePreview?
    @State private var confirmsRestore = false
    @State private var error: LocalizedStringKey?

    var body: some View {
        Form {
            Section { NavigationLink("Weekly backup") { WeeklyBackupView() } }
            Section {
                Toggle("Protect export with a password", isOn: $protectsExport)
                    .nummusControlTint()
                if protectsExport {
                    SecureField("Backup password", text: $exportPassword)
                    SecureField("Confirm backup password", text: $confirmation)
                }
                Button("Export backup", action: export)
                    .disabled(store.archiveURL == nil || !canExport)
                Button("Choose backup to restore") { importing = true }
                    .disabled(store.recovery == nil)
                if let url = store.recovery?.previous,
                    FileManager.default.fileExists(atPath: url.path)
                {
                    Button("Preview previous data") { load(url, needsAccess: false) }
                }
            } footer: {
                if protectsExport {
                    Text("Use at least 12 characters. You need this password to restore the file.")
                } else {
                    Text(
                        "Backup files are unencrypted and contain your personal and financial records. Keep them somewhere private."
                    )
                }
            }
            .disabled(busy)
            if let encryptedImport {
                Section("Unlock backup") {
                    SecureField("Backup password", text: $importPassword)
                    Button("Preview backup") { unlock(encryptedImport) }
                        .disabled(importPassword.isEmpty || busy)
                    Button("Cancel", role: .cancel) {
                        self.encryptedImport = nil
                        importPassword = ""
                    }
                    .disabled(busy)
                }
            }
            if let preview { previewSection(preview) }
            if pending {
                Section {
                    Text(
                        "Restore queued. Close Nummus completely and reopen it to apply the backup."
                    )
                    Button("Cancel queued restore", action: clearPending)
                }
            }
            if let status = store.restoreStatus {
                Section { Text(statusText(status)) }
            }
            if busy { ProgressView("Checking backup") }
        }
        .navigationTitle("Backup and restore")
        .onAppear { updatePending() }
        .onChange(of: protectsExport) {
            exportPassword = ""
            confirmation = ""
        }
        .fileExporter(
            isPresented: $exporting, document: document, contentType: .json,
            defaultFilename: "Nummus backup"
        ) { result in
            if case .failure = result { error = "Unable to write the backup to Files." }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): load(url)
            case .failure: error = "Unable to read the selected file."
            }
        }
        .alert("Replace local data on next launch?", isPresented: $confirmsRestore) {
            Button("Cancel", role: .cancel) {}
            Button("Queue restore", role: .destructive, action: stage)
        } message: {
            Text(
                "Nummus will keep a recoverable copy of your current data before applying the selected backup."
            )
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func previewSection(_ preview: ArchivePreview) -> some View {
        Section("Backup preview") {
            LabeledContent("Created") {
                Text(
                    preview.archive.created, format: .dateTime.year().month().day().hour().minute())
            }
            LabeledContent("Employers", value: String(preview.employers))
            LabeledContent("Shifts", value: String(preview.shifts))
            LabeledContent("Transactions", value: String(preview.transactions))
            Button("Restore this backup", role: .destructive) { confirmsRestore = true }
        }
    }

    private var canExport: Bool {
        !protectsExport || (exportPassword.count >= 12 && exportPassword == confirmation)
    }

    private func export() {
        guard let url = store.archiveURL, !busy, canExport else { return }
        let password = protectsExport ? exportPassword : nil
        exportPassword = ""
        confirmation = ""
        busy = true
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached {
                    let archive = try StoreRecovery.export(url).encoded()
                    if let password {
                        return try EncryptedBackup.protect(archive, password: password)
                    }
                    return archive
                }.value
                document = NummusBackupDocument(data: data)
                exporting = true
            } catch { self.error = "Unable to create a backup from the local store." }
        }
    }

    private func load(_ url: URL, needsAccess: Bool = true) {
        guard !busy else { return }
        busy = true
        preview = nil
        encryptedImport = nil
        importPassword = ""
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached {
                    let access = needsAccess && url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    guard size <= StoreArchive.maximumFileBytes else { throw ArchiveIssue.tooLarge }
                    return try Data(contentsOf: url)
                }.value
                if let encrypted = try EncryptedBackup.read(from: data) {
                    encryptedImport = encrypted
                } else {
                    preview = try StoreRecovery.preview(data)
                }
            } catch ArchiveIssue.tooLarge {
                self.error = "This backup is too large to import."
            } catch ArchiveIssue.unsupported {
                self.error = "This backup uses an unsupported format or a newer schema."
            } catch {
                self.error = "This backup could not be validated. Your local data is unchanged."
            }
        }
    }

    private func unlock(_ backup: EncryptedBackup) {
        guard !busy, !importPassword.isEmpty else { return }
        let password = importPassword
        importPassword = ""
        busy = true
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached { try backup.unlock(password: password) }.value
                preview = try StoreRecovery.preview(data)
                encryptedImport = nil
            } catch BackupProtectionIssue.unlockFailed {
                self.error = "Unable to unlock the backup. Check the password and file."
            } catch ArchiveIssue.unsupported {
                self.error = "This backup uses an unsupported format or a newer schema."
            } catch {
                self.error = "This backup could not be validated. Your local data is unchanged."
            }
        }
    }

    private func stage() {
        guard let preview, let recovery = store.recovery else { return }
        do {
            try recovery.stage(preview.archive)
            self.preview = nil
            updatePending()
        } catch { self.error = "Unable to queue the restore." }
    }

    private func clearPending() {
        do {
            try store.recovery?.clearPending()
            updatePending()
        } catch { self.error = "Unable to cancel the queued restore." }
    }

    private func updatePending() {
        pending =
            store.recovery.map { FileManager.default.fileExists(atPath: $0.pending.path) } ?? false
    }

    private func statusText(_ status: RestoreStatus) -> LocalizedStringKey {
        switch status {
        case .restored: "Backup restored. Your previous data is available for recovery."
        case .interrupted:
            "A restore was interrupted. Check your data or preview the previous copy."
        case .failed: "The last restore attempt failed. Check the backup before retrying."
        }
    }
}

private struct NummusBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw ArchiveIssue.corrupt }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
