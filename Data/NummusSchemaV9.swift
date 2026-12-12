import SwiftData

enum NummusSchemaV9: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(9, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV8.models + [ShiftPaySource.self, PayTermsRevision.self, PayrollReceipt.self]
    }
}
