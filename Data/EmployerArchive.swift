import Foundation
import SwiftData

@Model
final class EmployerArchive {
    @Attribute(.unique) private(set) var employerID: UUID
    private(set) var archivedAt: Date

    private init(employerID: UUID, archivedAt: Date) {
        self.employerID = employerID
        self.archivedAt = archivedAt
    }

    static func matching(_ employerID: UUID) -> Predicate<EmployerArchive> {
        #Predicate { $0.employerID == employerID }
    }

    @MainActor
    static func setArchived(
        _ archived: Bool, employerID: UUID, in context: ModelContext, at date: Date = .now
    ) throws {
        let descriptor = FetchDescriptor<EmployerArchive>(predicate: matching(employerID))
        let existing = try context.fetch(descriptor).first

        if archived {
            guard existing == nil else { return }
            context.insert(EmployerArchive(employerID: employerID, archivedAt: date))
        } else {
            guard let existing else { return }
            context.delete(existing)
        }

        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
