import Foundation

public struct PayrollCalendar: Sendable {
    public enum Cycle: String, CaseIterable, Sendable {
        case manual, weekly, fortnightly, twiceMonthly, monthly
    }

    public enum WeekendRule: String, CaseIterable, Sendable {
        case unchanged, before, after
    }

    public struct Period: Identifiable, Sendable {
        public let start: Date
        public let cutoff: Date
        public let payday: Date
        public var id: Date { cutoff }
    }

    public let cycle: Cycle
    public let anchor: Date
    public let secondCutoff: Int
    public let offset: Int
    public let weekend: WeekendRule

    public init(
        cycle: Cycle, anchor: Date, secondCutoff: Int = 31, offset: Int, weekend: WeekendRule
    ) {
        self.cycle = cycle
        self.anchor = anchor
        self.secondCutoff = secondCutoff
        self.offset = offset
        self.weekend = weekend
    }

    public func periods(paidIn window: DateInterval, calendar: Calendar) -> [Period] {
        guard (-31...60).contains(offset),
            let lower = calendar.date(byAdding: .day, value: -offset - 40, to: window.start),
            let upper = calendar.date(byAdding: .day, value: -offset + 3, to: window.end),
            lower < upper
        else { return [] }
        return periods(
            using: cutoffs(in: DateInterval(start: lower, end: upper), calendar: calendar),
            calendar: calendar
        ).filter { window.start <= $0.payday && $0.payday < window.end }
    }

    public func periods(cutoffsIn window: DateInterval, calendar: Calendar) -> [Period] {
        guard let lower = calendar.date(byAdding: .day, value: -40, to: window.start) else {
            return []
        }
        return periods(
            using: cutoffs(in: DateInterval(start: lower, end: window.end), calendar: calendar),
            calendar: calendar
        ).filter { window.start <= $0.cutoff && $0.cutoff < window.end }
    }

    private func periods(using cutoffs: [Date], calendar: Calendar) -> [Period] {
        zip(cutoffs, cutoffs.dropFirst()).compactMap { previous, cutoff in
            guard let start = calendar.date(byAdding: .day, value: 1, to: previous),
                var payday = calendar.date(byAdding: .day, value: offset, to: cutoff)
            else { return nil }
            while weekend != .unchanged, calendar.isDateInWeekend(payday) {
                guard
                    let next = calendar.date(
                        byAdding: .day, value: weekend == .before ? -1 : 1, to: payday)
                else { return nil }
                payday = next
            }
            return Period(start: start, cutoff: cutoff, payday: payday)
        }
    }

    private func cutoffs(in window: DateInterval, calendar: Calendar) -> [Date] {
        switch cycle {
        case .manual: []
        case .weekly:
            BillRecurrence.weekly.dates(anchoredAt: anchor, in: window, calendar: calendar)
        case .fortnightly:
            BillRecurrence.fortnightly.dates(anchoredAt: anchor, in: window, calendar: calendar)
        case .monthly:
            BillRecurrence.monthly.dates(anchoredAt: anchor, in: window, calendar: calendar)
        case .twiceMonthly: twiceMonthly(in: window, calendar: calendar)
        }
    }

    private func twiceMonthly(in window: DateInterval, calendar: Calendar) -> [Date] {
        let first = calendar.component(.day, from: anchor)
        guard (1...27).contains(first), (first + 1...31).contains(secondCutoff),
            var month = calendar.dateInterval(of: .month, for: max(window.start, anchor))?.start
        else { return [] }
        var dates: [Date] = []
        while month < window.end {
            guard let days = calendar.range(of: .day, in: .month, for: month),
                let next = calendar.date(byAdding: .month, value: 1, to: month)
            else { break }
            for day in [first, min(secondCutoff, days.count)] {
                if let date = calendar.date(byAdding: .day, value: day - 1, to: month),
                    date >= anchor, window.start <= date, date < window.end
                {
                    dates.append(date)
                }
            }
            month = next
        }
        return dates
    }
}
