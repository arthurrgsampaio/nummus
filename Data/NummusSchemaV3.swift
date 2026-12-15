import SwiftData

enum NummusSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [InfrastructureCounter.self, Employer.self, EmploymentTerms.self, EmployerArchive.self]
    }
}

enum NummusMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            NummusSchemaV1.self, NummusSchemaV2.self, NummusSchemaV3.self, NummusSchemaV4.self,
            NummusSchemaV5.self, NummusSchemaV6.self, NummusSchemaV7.self, NummusSchemaV8.self,
            NummusSchemaV9.self, NummusSchemaV10.self, NummusSchemaV11.self, NummusSchemaV12.self,
            NummusSchemaV13.self, NummusSchemaV14.self,
        ]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: NummusSchemaV1.self, toVersion: NummusSchemaV2.self),
            .lightweight(fromVersion: NummusSchemaV2.self, toVersion: NummusSchemaV3.self),
            .lightweight(fromVersion: NummusSchemaV3.self, toVersion: NummusSchemaV4.self),
            .lightweight(fromVersion: NummusSchemaV4.self, toVersion: NummusSchemaV5.self),
            .lightweight(fromVersion: NummusSchemaV5.self, toVersion: NummusSchemaV6.self),
            .lightweight(fromVersion: NummusSchemaV6.self, toVersion: NummusSchemaV7.self),
            .lightweight(fromVersion: NummusSchemaV7.self, toVersion: NummusSchemaV8.self),
            .lightweight(fromVersion: NummusSchemaV8.self, toVersion: NummusSchemaV9.self),
            .lightweight(fromVersion: NummusSchemaV9.self, toVersion: NummusSchemaV10.self),
            .lightweight(fromVersion: NummusSchemaV10.self, toVersion: NummusSchemaV11.self),
            .lightweight(fromVersion: NummusSchemaV11.self, toVersion: NummusSchemaV12.self),
            .lightweight(fromVersion: NummusSchemaV12.self, toVersion: NummusSchemaV13.self),
            .lightweight(fromVersion: NummusSchemaV13.self, toVersion: NummusSchemaV14.self),
        ]
    }
}
