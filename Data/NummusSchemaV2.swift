import SwiftData

enum NummusSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [InfrastructureCounter.self, Employer.self, EmploymentTerms.self]
    }
}

enum NummusMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [NummusSchemaV1.self, NummusSchemaV2.self]
    }

    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: NummusSchemaV1.self, toVersion: NummusSchemaV2.self)]
    }
}
