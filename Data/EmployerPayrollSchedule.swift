import Foundation
import NummusCore
import SwiftData

enum PayrollCadence: String, CaseIterable {
    case manual, weekly, fortnightly, monthly

    var recurrence: BillRecurrence? {
        switch self {
        case .manual: nil
        case .weekly: .weekly
        case .fortnightly: .fortnightly
        case .monthly: .monthly
        }
    }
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

    func suggestions(around today: Date, after lastCutoff: Date?) -> [PayrollPeriodDates] {
        let calendar = LedgerDates.calendar
        guard let recurrence = cadence.recurrence,
            let end = calendar.date(byAdding: .month, value: 4, to: today),
            let lower = calendar.date(byAdding: .month, value: -3, to: lastCutoff ?? today),
            max(lower, cutoffAnchor) < end
        else { return [] }
        let cutoffs = recurrence.dates(
            anchoredAt: cutoffAnchor, in: DateInterval(start: max(lower, cutoffAnchor), end: end),
            calendar: calendar)
        return zip(cutoffs, cutoffs.dropFirst()).compactMap { previous, cutoff in
            guard lastCutoff.map({ cutoff > $0 }) ?? (cutoff >= today),
                let start = calendar.date(byAdding: .day, value: 1, to: previous),
                let rawPayday = calendar.date(byAdding: .day, value: daysToPay, to: cutoff)
            else { return nil }

            var day = rawPayday
            if weekend != .unchanged {
                while calendar.isDateInWeekend(day),
                    let next = calendar.date(
                        byAdding: .day, value: weekend == .before ? -1 : 1, to: day)
                {
                    day = next
                }
            }
            return PayrollPeriodDates(start: start, cutoff: cutoff, payday: day)
        }
    }
}

struct PayrollPeriodDates: Identifiable {
    let start: Date
    let cutoff: Date
    let payday: Date
    var id: Date { cutoff }
}
