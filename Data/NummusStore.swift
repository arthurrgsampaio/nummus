import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class NummusStore {
    private(set) var result: Result<ModelContainer, any Error>?

    func open() {
        if case .success = result { return }
        result = Result { try Self.makeContainer() }
    }

    static func makeContainer(storeURL: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NummusSchemaV2.self)
        let configuration: ModelConfiguration
        if let storeURL {
            configuration = ModelConfiguration(
                schema: schema, url: storeURL, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        }
        return try ModelContainer(
            for: schema, migrationPlan: NummusMigrationPlan.self, configurations: [configuration])
    }
}
