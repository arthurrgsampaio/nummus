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
        switch rules.cycle {
        case .customDays: cycleCode = "customDays:\(rules.intervalDays)"
        case .monthly:
            cycleCode = rules.fixedPayday.map { "monthly:\($0)" } ?? "monthly"
        default: cycleCode = rules.cycle.rawValue
        }
        anchor = rules.anchor
        secondCutoff = rules.secondCutoff
        offset = rules.offset
        weekendCode = rules.weekend.rawValue
        self.accountID = accountID
    }

    var rules: PayrollCalendar {
        let code = cycleCode.split(separator: ":", maxSplits: 1)
        let cycle = code.first.flatMap { PayrollCalendar.Cycle(rawValue: String($0)) } ?? .manual
        let value = code.count == 2 ? Int(code[1]) : nil
        return PayrollCalendar(
            cycle: cycle, anchor: anchor, secondCutoff: secondCutoff, offset: offset,
            weekend: PayrollCalendar.WeekendRule(rawValue: weekendCode) ?? .unchanged,
            intervalDays: value ?? 21, fixedPayday: cycle == .monthly ? value : nil)
    }
}
