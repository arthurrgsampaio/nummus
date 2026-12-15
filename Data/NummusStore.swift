import Foundation
import Observation
import SwiftData
import UserNotifications

@MainActor
@Observable
final class NummusStore {
    private(set) var result: Result<ModelContainer, any Error>?
    private(set) var restoreStatus: RestoreStatus?

    var archiveURL: URL? { Self.inMemory ? nil : Self.defaultConfiguration.url }

    var recovery: StoreRecovery? { archiveURL.map(StoreRecovery.forStore) }

    var backupSource: URL? {
        guard !resetQueued, let archiveURL,
            recovery.map({ !FileManager.default.fileExists(atPath: $0.pending.path) }) == true
        else { return nil }
        let key = "weeklyBackup.hasLocalRecords"
        if case .success(let container) = result {
            let context = container.mainContext
            let accounts = (try? context.fetchCount(FetchDescriptor<CashAccount>())) ?? 0
            let employers = (try? context.fetchCount(FetchDescriptor<Employer>())) ?? 0
            let hasRecords = accounts > 0 || employers > 0
            UserDefaults.standard.set(hasRecords, forKey: key)
        } else if case .failure = result {
            return nil
        }
        // A newly installed or erased store must never replace a usable external backup.
        return UserDefaults.standard.bool(forKey: key) ? archiveURL : nil
    }

    var resetQueued: Bool {
        recovery.map { FileManager.default.fileExists(atPath: $0.resetRequest.path) } ?? false
    }

    func open() {
        if case .success = result { return }
        if resetQueued, let recovery {
            result = Result {
                let container = try Self.makeContainer()
                try LocalDataReset.erase(in: container.mainContext)
                UserDefaults.standard.removeObject(forKey: "weeklyBackup.hasLocalRecords")
                for topic in ReminderTopic.allCases {
                    UserDefaults.standard.removeObject(forKey: topic.key)
                }
                let notifications = UNUserNotificationCenter.current()
                notifications.removeAllPendingNotificationRequests()
                notifications.removeAllDeliveredNotifications()
                try recovery.finishReset()
                restoreStatus = nil
                return container
            }
            return
        }
        if let archiveURL, let recovery {
            do {
                if let status = try recovery.apply(to: archiveURL) { restoreStatus = status }
            } catch {
                restoreStatus = .failed
            }
        }
        result = Result {
            if let archiveURL {
                try FileManager.default.createDirectory(
                    at: archiveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            return try Self.makeContainer()
        }
    }

    private static var inMemory: Bool {
        #if DEBUG
            ProcessInfo.processInfo.arguments.contains("--ui-testing-in-memory")
        #else
            false
        #endif
    }

    private static var defaultConfiguration: ModelConfiguration {
        ModelConfiguration(
            schema: Schema(versionedSchema: NummusSchemaV14.self),
            isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
    }

    static func makeContainer(storeURL: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NummusSchemaV14.self)
        let configuration: ModelConfiguration
        if let storeURL {
            configuration = ModelConfiguration(
                schema: schema, url: storeURL, cloudKitDatabase: .none)
        } else {
            configuration = defaultConfiguration
        }
        return try ModelContainer(
            for: schema, migrationPlan: NummusMigrationPlan.self, configurations: [configuration])
    }
}
