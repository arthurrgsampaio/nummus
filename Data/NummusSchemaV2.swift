import SwiftData

enum NummusSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [InfrastructureCounter.self, Employer.self, EmploymentTerms.self]
    }
}
