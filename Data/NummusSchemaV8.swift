import SwiftData

enum NummusSchemaV8: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(8, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV7.models + [BillPlan.self, BillEvent.self]
    }
}
