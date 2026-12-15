import SwiftData

enum NummusSchemaV13: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(13, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV12.models + [PayrollReceiptHours.self, ShiftPayAddition.self]
    }
}
