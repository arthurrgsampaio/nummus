import SwiftData

enum NummusSchemaV6: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(6, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV5.models + [EstimatedDeduction.self]
    }
}
