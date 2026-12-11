import Foundation
import SwiftData

enum NummusSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [InfrastructureCounter.self, Employer.self, EmploymentTerms.self]
    }

    // Keep the build 4 entity layout available for existing stores.
    @Model
    final class Employer {
        @Attribute(.unique) private(set) var id: UUID
        private(set) var name: String
        private(set) var colorKey: String
        private(set) var iconName: String
        @Relationship(deleteRule: .cascade) private(set) var terms: [EmploymentTerms]

        init(id: UUID, name: String, colorKey: String, iconName: String, terms: [EmploymentTerms]) {
            self.id = id
            self.name = name
            self.colorKey = colorKey
            self.iconName = iconName
            self.terms = terms
        }
    }
}
