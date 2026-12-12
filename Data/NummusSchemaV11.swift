import SwiftData

enum NummusSchemaV11: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(11, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV10.models + [
            BillReminder.self, BillScheduleRevision.self, BillInstallment.self, ExpectedIncome.self,
        ]
    }
}
