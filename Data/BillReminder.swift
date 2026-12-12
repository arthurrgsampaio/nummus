import Foundation
import SwiftData

@Model
final class BillReminder {
    @Attribute(.unique) private(set) var planID: UUID
    private(set) var leadDays: Int
    private(set) var minuteOfDay: Int
    private(set) var followsUp: Bool

    init(planID: UUID, leadDays: Int, minuteOfDay: Int, followsUp: Bool) {
        self.planID = planID
        self.leadDays = leadDays
        self.minuteOfDay = minuteOfDay
        self.followsUp = followsUp
    }

    func update(leadDays: Int, minuteOfDay: Int, followsUp: Bool) {
        self.leadDays = leadDays
        self.minuteOfDay = minuteOfDay
        self.followsUp = followsUp
    }
}
