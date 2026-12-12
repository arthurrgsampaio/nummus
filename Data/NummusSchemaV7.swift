import SwiftData

enum NummusSchemaV7: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(7, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV6.models + [CashAccount.self, LedgerEntry.self]
    }
}
