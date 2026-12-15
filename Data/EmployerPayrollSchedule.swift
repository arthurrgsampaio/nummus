import Foundation
import NummusCore
import SwiftData

enum PayrollCadence: String, CaseIterable {
    case manual, weekly, fortnightly, monthly

}

enum PayrollWeekendRule: String, CaseIterable {
    case unchanged, before, after
}

@Model
final class EmployerPayrollSchedule {
    @Attribute(.unique) private(set) var employerID: UUID
    private(set) var cadenceCode: String
    private(set) var cutoffAnchor: Date
    private(set) var daysToPay: Int
    private(set) var weekendCode: String

    init(
        employerID: UUID, cadence: PayrollCadence, cutoffAnchor: Date, daysToPay: Int,
        weekend: PayrollWeekendRule
    ) {
        self.employerID = employerID
        cadenceCode = cadence.rawValue
        self.cutoffAnchor = cutoffAnchor
        self.daysToPay = daysToPay
        weekendCode = weekend.rawValue
    }

    var cadence: PayrollCadence { PayrollCadence(rawValue: cadenceCode) ?? .manual }
    var weekend: PayrollWeekendRule { PayrollWeekendRule(rawValue: weekendCode) ?? .unchanged }

    func update(
        cadence: PayrollCadence, cutoffAnchor: Date, daysToPay: Int, weekend: PayrollWeekendRule
    ) {
        cadenceCode = cadence.rawValue
        self.cutoffAnchor = cutoffAnchor
        self.daysToPay = daysToPay
        weekendCode = weekend.rawValue
    }

    var calendarRules: PayrollCalendar {
        PayrollCalendar(
            cycle: PayrollCalendar.Cycle(rawValue: cadenceCode) ?? .manual,
            anchor: cutoffAnchor, offset: daysToPay,
            weekend: PayrollCalendar.WeekendRule(rawValue: weekendCode) ?? .unchanged)
    }

    func suggestions(around today: Date, after lastCutoff: Date?) -> [PayrollPeriodDates] {
        let calendar = LedgerDates.calendar
        guard let end = calendar.date(byAdding: .month, value: 4, to: today),
            (lastCutoff ?? today) < end
        else { return [] }
        return calendarRules.periods(
            cutoffsIn: DateInterval(start: lastCutoff ?? today, end: end), calendar: calendar
        )
        .filter { dates in lastCutoff.map { dates.cutoff > $0 } ?? true }
        .map { PayrollPeriodDates(start: $0.start, cutoff: $0.cutoff, payday: $0.payday) }
    }

}

struct PayrollPeriodDates: Identifiable {
    let start: Date
    let cutoff: Date
    let payday: Date
    var id: Date { cutoff }
}
