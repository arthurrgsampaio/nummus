import CryptoKit
import Foundation
import SQLite3
import SwiftData

struct StoreArchive: Codable, Sendable {
    static let storeSchema = 14
    static let maximumFileBytes = 192 * 1024 * 1024

    let format: Int
    let schema: Int
    let created: Date
    let database: Data
    let digest: Data

    init(database: Data, created: Date = .now) {
        format = 1
        schema = Self.storeSchema
        self.created = created
        self.database = database
        digest = Data(SHA256.hash(data: database))
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumFileBytes else { throw ArchiveIssue.tooLarge }
        let archive = try JSONDecoder().decode(Self.self, from: data)
        guard archive.format == 1, (1...storeSchema).contains(archive.schema) else {
            throw ArchiveIssue.unsupported
        }
        guard !archive.database.isEmpty, Data(SHA256.hash(data: archive.database)) == archive.digest
        else { throw ArchiveIssue.corrupt }
        return archive
    }

    func encoded() throws -> Data {
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.maximumFileBytes else { throw ArchiveIssue.tooLarge }
        return data
    }
}

enum ArchiveIssue: Error {
    case corrupt, unsupported, unavailable, tooLarge
}

struct ArchivePreview {
    let archive: StoreArchive
    let employers: Int
    let shifts: Int
    let transactions: Int
}

struct StoreRecovery {
    let folder: URL

    var pending: URL { folder.appendingPathComponent("pending.json") }
    var previous: URL { folder.appendingPathComponent("previous.json") }
    private var applying: URL { folder.appendingPathComponent("applying.json") }

    static func forStore(_ store: URL) -> Self {
        Self(
            folder: store.deletingLastPathComponent().appendingPathComponent(
                "NummusRecovery", isDirectory: true))
    }

    func stage(_ archive: StoreArchive) throws {
        try createFolder()
        try archive.encoded().write(to: pending, options: [.atomic, .completeFileProtection])
    }

    var resetRequest: URL { folder.appendingPathComponent("reset") }

    func queueReset() throws {
        try createFolder()
        try Data().write(to: resetRequest, options: [.atomic, .completeFileProtection])
    }

    func finishReset() throws {
        for file in [pending, previous, applying, resetRequest] {
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
        }
    }

    func clearPending() throws {
        if FileManager.default.fileExists(atPath: pending.path) {
            try FileManager.default.removeItem(at: pending)
        }
    }

    func apply(to liveStore: URL) throws -> RestoreStatus? {
        let files = FileManager.default
        if files.fileExists(atPath: applying.path) {
            try files.removeItem(at: applying)
            return .interrupted
        }
        guard files.fileExists(atPath: pending.path) else { return nil }

        let archive = try StoreArchive.decode(Data(contentsOf: pending))
        let workspace = try Self.temporaryFolder()
        defer { try? files.removeItem(at: workspace) }
        let source = workspace.appendingPathComponent("incoming.sqlite")
        try archive.database.write(to: source, options: .completeFileProtection)
        try SQLiteStoreSnapshot.check(source)
        if files.fileExists(atPath: liveStore.path) {
            let backup = try Self.export(liveStore)
            try backup.encoded().write(to: previous, options: [.atomic, .completeFileProtection])
        }
        try files.moveItem(at: pending, to: applying)
        do {
            try SQLiteStoreSnapshot.copy(from: source, to: liveStore)
        } catch {
            try? files.removeItem(at: applying)
            throw error
        }
        try files.removeItem(at: applying)
        return .restored
    }

    static func export(_ store: URL) throws -> StoreArchive {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let copy = folder.appendingPathComponent("snapshot.sqlite")
        try SQLiteStoreSnapshot.copy(from: store, to: copy, portable: true)
        try SQLiteStoreSnapshot.check(copy)
        return StoreArchive(database: try Data(contentsOf: copy))
    }

    @MainActor
    static func preview(_ data: Data) throws -> ArchivePreview {
        let archive = try StoreArchive.decode(data)
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let staged = folder.appendingPathComponent("staged.sqlite")
        try archive.database.write(to: staged, options: .completeFileProtection)
        try SQLiteStoreSnapshot.check(staged)
        return try preview(archive, staged: staged)
    }

    @MainActor
    private static func preview(_ archive: StoreArchive, staged: URL) throws -> ArchivePreview {
        let container = try NummusStore.makeContainer(storeURL: staged)
        let context = ModelContext(container)
        let employers = try context.fetchCount(FetchDescriptor<Employer>())
        let shifts = try context.fetchCount(FetchDescriptor<ShiftRecord>())
        let transactions = try context.fetchCount(FetchDescriptor<LedgerEntry>())
        let snapshot = try export(staged)
        return ArchivePreview(
            archive: StoreArchive(database: snapshot.database, created: archive.created),
            employers: employers, shifts: shifts, transactions: transactions)
    }

    private func createFolder() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private static func temporaryFolder() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}

enum RestoreStatus: Equatable {
    case restored, interrupted, failed
}

private enum SQLiteStoreSnapshot {
    static func copy(from source: URL, to destination: URL, portable: Bool = false) throws {
        let input = try open(source, flags: SQLITE_OPEN_READONLY)
        defer { sqlite3_close(input) }
        let output = try open(destination, flags: SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        defer { sqlite3_close(output) }
        guard let backup = sqlite3_backup_init(output, "main", input, "main") else {
            throw ArchiveIssue.unavailable
        }
        // SQLite rolls back the destination transaction if the copy does not finish.
        let step = sqlite3_backup_step(backup, -1)
        let finish = sqlite3_backup_finish(backup)
        guard step == SQLITE_DONE, finish == SQLITE_OK else { throw ArchiveIssue.unavailable }
        if portable {
            // The archive contains a single file, so discard WAL mode on the isolated copy.
            guard sqlite3_exec(output, "PRAGMA journal_mode=DELETE", nil, nil, nil) == SQLITE_OK
            else {
                throw ArchiveIssue.unavailable
            }
        }
    }

    static func check(_ url: URL) throws {
        let db = try open(url, flags: SQLITE_OPEN_READWRITE)
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA quick_check", -1, &statement, nil) == SQLITE_OK else {
            throw ArchiveIssue.corrupt
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0),
            String(cString: text) == "ok", sqlite3_step(statement) == SQLITE_DONE
        else { throw ArchiveIssue.corrupt }
    }

    private static func open(_ url: URL, flags: Int32) throws -> OpaquePointer {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw ArchiveIssue.unavailable
        }
        sqlite3_busy_timeout(handle, 1_000)
        return handle
    }
}
