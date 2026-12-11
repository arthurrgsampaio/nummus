import Foundation
import NummusCore
import SwiftData

@Model
final class EmployerBreakRule {
    private(set) var employerID: UUID
    private(set) var minimumShiftMinutes: Int
    private(set) var breakMinutes: Int
    private(set) var isPaid: Bool

    init(employerID: UUID, rule: BreakRule) {
        self.employerID = employerID
        minimumShiftMinutes = rule.minimumShiftMinutes
        breakMinutes = rule.breakMinutes
        isPaid = rule.isPaid
    }

    var rule: BreakRule? {
        BreakRule(
            minimumShiftMinutes: minimumShiftMinutes, breakMinutes: breakMinutes, isPaid: isPaid)
    }

    func update(_ rule: BreakRule) {
        minimumShiftMinutes = rule.minimumShiftMinutes
        breakMinutes = rule.breakMinutes
        isPaid = rule.isPaid
    }

    static func matching(_ employerID: UUID) -> Predicate<EmployerBreakRule> {
        #Predicate { $0.employerID == employerID }
    }
}
