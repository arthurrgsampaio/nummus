import SwiftData

enum NummusSchemaV10: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(10, 0, 0) }

    static var models: [any PersistentModel.Type] {
        NummusSchemaV9.models + [
            SavingsFund.self, FundMovement.self, AccountArchive.self, MonthlyBudget.self,
            SpendingAssignment.self,
        ]
    }
}
