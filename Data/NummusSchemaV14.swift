import SwiftData

enum NummusSchemaV14: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(14, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV13.models + [
            PayrollScheduleRevision.self, PaymentDateOverride.self, ExpectedIncomePart.self,
        ]
    }
}
