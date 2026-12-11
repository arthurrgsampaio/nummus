import Foundation
import SwiftData

@Model
final class ShiftPaidBreak {
    @Attribute(.unique) private(set) var shiftID: UUID
    private(set) var minutes: Int

    private init(shiftID: UUID, minutes: Int) {
        self.shiftID = shiftID
        self.minutes = minutes
    }

    @MainActor
    static func apply(minutes: Int, to shiftID: UUID, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<ShiftPaidBreak>(
            predicate: #Predicate { $0.shiftID == shiftID })
        if let existing = try context.fetch(descriptor).first {
            if minutes > 0 {
                existing.minutes = minutes
            } else {
                context.delete(existing)
            }
        } else if minutes > 0 {
            context.insert(ShiftPaidBreak(shiftID: shiftID, minutes: minutes))
        }
    }
}
