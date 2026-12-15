import Foundation
import NummusCore
import SwiftData

@Model
final class PayrollScheduleRevision {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var employerID: UUID
    private(set) var effectiveDay: Date
    private(set) var cycleCode: String
    private(set) var anchor: Date
    private(set) var secondCutoff: Int
    private(set) var offset: Int
    private(set) var weekendCode: String
    private(set) var accountID: UUID?

    init(employerID: UUID, effectiveDay: Date, rules: PayrollCalendar, accountID: UUID?) {
        id = UUID()
        self.employerID = employerID
        self.effectiveDay = effectiveDay
        cycleCode = rules.cycle.rawValue
        anchor = rules.anchor
        secondCutoff = rules.secondCutoff
        offset = rules.offset
        weekendCode = rules.weekend.rawValue
        self.accountID = accountID
    }

    var rules: PayrollCalendar {
        PayrollCalendar(
            cycle: PayrollCalendar.Cycle(rawValue: cycleCode) ?? .manual,
            anchor: anchor, secondCutoff: secondCutoff, offset: offset,
            weekend: PayrollCalendar.WeekendRule(rawValue: weekendCode) ?? .unchanged)
    }
}
