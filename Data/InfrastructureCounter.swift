import Foundation
import NummusCore
import SwiftData

@Model
final class InfrastructureCounter {
    private static let recordKey = "infrastructure-counter"

    @Attribute(.unique) private(set) var key: String
    private(set) var value: Int

    private init(value: Int) {
        key = Self.recordKey
        self.value = value
    }

    static func makeContainer(storeURL: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: NummusSchemaV1.self)
        let configuration: ModelConfiguration
        if let storeURL {
            configuration = ModelConfiguration(
                schema: schema, url: storeURL, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    static func read(in context: ModelContext) throws -> Int {
        try record(in: context)?.value ?? 0
    }

    static func increment(in context: ModelContext) throws -> Int {
        let existing = try record(in: context)
        guard let value = Counter.increment(existing?.value ?? 0) else {
            throw CounterError.limitReached
        }

        if let existing {
            existing.value = value
        } else {
            context.insert(InfrastructureCounter(value: value))
        }

        do {
            try context.save()
            return value
        } catch {
            // Discard the unsaved increment so a retry starts from the persisted value.
            context.rollback()
            throw error
        }
    }

    private static func record(in context: ModelContext) throws -> InfrastructureCounter? {
        let key = recordKey
        var descriptor = FetchDescriptor<InfrastructureCounter>(
            predicate: #Predicate { $0.key == key }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    enum CounterError: Error {
        case limitReached
    }
}
