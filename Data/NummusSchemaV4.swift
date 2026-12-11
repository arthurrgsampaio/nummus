import SwiftData

enum NummusSchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            InfrastructureCounter.self, Employer.self, EmploymentTerms.self, EmployerArchive.self,
            ShiftRecord.self,
        ]
    }
}
