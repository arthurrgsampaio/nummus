import Foundation
import SwiftData

@Model
final class ShiftPlanSnapshot {
    @Attribute(.unique) private(set) var shiftID: UUID
    private(set) var employerID: UUID
    private(set) var start: Date
    private(set) var end: Date
    private(set) var unpaidMinutes: Int
    private(set) var paidBreakMinutes: Int
    private(set) var timeZoneIdentifier: String

    private init(shift: ShiftRecord, paidBreakMinutes: Int) {
        shiftID = shift.id
        employerID = shift.employerID
        start = shift.start
        end = shift.end
        unpaidMinutes = shift.unpaidBreakMinutes
        self.paidBreakMinutes = paidBreakMinutes
        timeZoneIdentifier = shift.timeZoneIdentifier
    }

    @MainActor
    static func capture(_ shift: ShiftRecord, in context: ModelContext) throws {
        let id = shift.id
        let query = FetchDescriptor<ShiftPlanSnapshot>(predicate: #Predicate { $0.shiftID == id })
        guard try context.fetch(query).isEmpty else { return }
        let paid = FetchDescriptor<ShiftPaidBreak>(predicate: #Predicate { $0.shiftID == id })
        context.insert(
            ShiftPlanSnapshot(
                shift: shift, paidBreakMinutes: try context.fetch(paid).first?.minutes ?? 0))
    }

    @MainActor
    static func remove(for id: UUID, in context: ModelContext) throws {
        let query = FetchDescriptor<ShiftPlanSnapshot>(predicate: #Predicate { $0.shiftID == id })
        for item in try context.fetch(query) { context.delete(item) }
    }
}
