import BackgroundTasks
import Foundation
import Observation

@MainActor
@Observable
final class WeeklyBackup {
    nonisolated static let taskID = "com.arthurrodrigues.nummus.weekly-backup"
    nonisolated static let filename = "Nummus weekly backup.json"

    private let bookmarkKey = "weeklyBackup.destination"
    private let lastBackupKey = "weeklyBackup.lastSuccess"
    private let failureKey = "weeklyBackup.failed"
    private let defaults = UserDefaults.standard
    private(set) var busy = false
    private(set) var isEnabled = false
    private(set) var failed = false
    private(set) var lastBackup: Date?

    init() { readPreferences() }

    func chooseFolder(_ url: URL) throws {
        let container = URL.documentsDirectory.deletingLastPathComponent().resolvingSymlinksInPath()
            .path
        let destination = url.resolvingSymlinksInPath().path
        guard destination != container, !destination.hasPrefix(container + "/"),
            url.startAccessingSecurityScopedResource()
        else { throw ArchiveIssue.unavailable }
        defer { url.stopAccessingSecurityScopedResource() }
        let bookmark = try url.bookmarkData()
        defaults.set(bookmark, forKey: bookmarkKey)
        defaults.removeObject(forKey: lastBackupKey)
        defaults.removeObject(forKey: failureKey)
        readPreferences()
    }

    func disable() {
        guard !busy else { return }
        defaults.removeObject(forKey: bookmarkKey)
        defaults.removeObject(forKey: lastBackupKey)
        defaults.removeObject(forKey: failureKey)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskID)
        readPreferences()
    }

    func runIfDue(storeURL: URL?) async {
        guard !busy, let storeURL, FileManager.default.fileExists(atPath: storeURL.path),
            let bookmark = defaults.data(forKey: bookmarkKey)
        else { return }
        let now = Date.now
        if let lastBackup, now < Self.nextDate(after: lastBackup) {
            schedule(at: Self.nextDate(after: lastBackup))
            return
        }

        busy = true
        defer { busy = false }
        do {
            try await Task.detached(priority: .utility) {
                try Self.write(storeURL: storeURL, bookmark: bookmark)
            }.value
            defaults.set(Date.now, forKey: lastBackupKey)
            defaults.removeObject(forKey: failureKey)
        } catch {
            defaults.set(true, forKey: failureKey)
        }
        readPreferences()
        schedule(
            at: lastBackup.map { max(Self.nextDate(after: $0), now.addingTimeInterval(3_600)) }
                ?? now.addingTimeInterval(3_600))
    }

    nonisolated static func nextDate(after last: Date) -> Date {
        last.addingTimeInterval(7 * 24 * 60 * 60)
    }

    private func readPreferences() {
        isEnabled = defaults.data(forKey: bookmarkKey) != nil
        lastBackup = defaults.object(forKey: lastBackupKey) as? Date
        failed = defaults.bool(forKey: failureKey)
    }

    private func schedule(at date: Date) {
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = date
        try? BGTaskScheduler.shared.submit(request)
    }

    nonisolated private static func write(storeURL: URL, bookmark: Data) throws {
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
        guard !stale, folder.startAccessingSecurityScopedResource() else {
            throw ArchiveIssue.unavailable
        }
        defer { folder.stopAccessingSecurityScopedResource() }

        try replace(archive: StoreRecovery.export(storeURL).encoded(), in: folder)
    }

    nonisolated static func replace(archive: Data, in folder: URL) throws {
        let target = folder.appendingPathComponent(filename, isDirectory: false)
        var coordinationError: NSError?
        var writeResult: Result<Void, any Error> = .failure(ArchiveIssue.unavailable)
        let options: NSFileCoordinator.WritingOptions =
            FileManager.default.fileExists(atPath: target.path) ? .forReplacing : []
        NSFileCoordinator().coordinate(
            writingItemAt: target, options: options, error: &coordinationError
        ) { url in
            writeResult = Result { try archive.write(to: url, options: [.atomic]) }
        }
        if let coordinationError { throw coordinationError }
        try writeResult.get()
    }
}
