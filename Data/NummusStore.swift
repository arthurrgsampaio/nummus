import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class NummusStore {
    private(set) var result: Result<ModelContainer, any Error>?
    private(set) var restoreStatus: RestoreStatus?

    var archiveURL: URL? { Self.inMemory ? nil : Self.defaultConfiguration.url }

    var recovery: StoreRecovery? { archiveURL.map(StoreRecovery.forStore) }

    func open() {
        if case .success = result { return }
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
            schema: Schema(versionedSchema: NummusSchemaV13.self),
            isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
    }

    static func makeContainer(storeURL: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NummusSchemaV13.self)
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
