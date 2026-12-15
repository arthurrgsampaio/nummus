import Foundation
import SwiftData

enum LocalDataReset {
    @MainActor
    static func erase(in context: ModelContext) throws {
        do {
            for type in NummusSchemaV14.models {
                try delete(type, in: context)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    @MainActor
    private static func delete<T: PersistentModel>(_ type: T.Type, in context: ModelContext) throws
    {
        for record in try context.fetch(FetchDescriptor<T>()) {
            context.delete(record)
        }
    }
}
