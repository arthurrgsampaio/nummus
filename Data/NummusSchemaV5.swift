import SwiftData

enum NummusSchemaV5: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            InfrastructureCounter.self, Employer.self, EmploymentTerms.self, EmployerArchive.self,
            ShiftRecord.self, EmployerBreakRule.self, ShiftPaidBreak.self,
        ]
    }
}
