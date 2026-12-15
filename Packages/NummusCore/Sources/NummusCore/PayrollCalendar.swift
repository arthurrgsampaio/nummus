import Foundation

public struct PayrollCalendar: Sendable {
    public enum Cycle: String, CaseIterable, Sendable {
        case manual, weekly, fortnightly, twiceMonthly, monthly, customDays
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
    public let intervalDays: Int
    public let fixedPayday: Int?
    public let offset: Int
    public let weekend: WeekendRule

    public init(
        cycle: Cycle, anchor: Date, secondCutoff: Int = 31, offset: Int, weekend: WeekendRule,
        intervalDays: Int = 21, fixedPayday: Int? = nil
    ) {
        self.cycle = cycle
        self.anchor = anchor
        self.secondCutoff = secondCutoff
        self.intervalDays = intervalDays
        self.fixedPayday = fixedPayday
        self.offset = offset
        self.weekend = weekend
    }

    public func periods(paidIn window: DateInterval, calendar: Calendar) -> [Period] {
        let maxOffset = fixedPayday == nil ? offset : 31
        let minOffset = fixedPayday == nil ? offset : 0
        guard (-31...60).contains(offset),
            let lower = calendar.date(
                byAdding: .day, value: -maxOffset - lookback, to: window.start),
            let upper = calendar.date(byAdding: .day, value: -minOffset + 3, to: window.end),
            lower < upper
        else { return [] }
        return periods(
            using: cutoffs(in: DateInterval(start: lower, end: upper), calendar: calendar),
            calendar: calendar
        ).filter { window.start <= $0.payday && $0.payday < window.end }
    }

    public func periods(cutoffsIn window: DateInterval, calendar: Calendar) -> [Period] {
        guard let lower = calendar.date(byAdding: .day, value: -lookback, to: window.start) else {
            return []
        }
        return periods(
            using: cutoffs(in: DateInterval(start: lower, end: window.end), calendar: calendar),
            calendar: calendar
        ).filter { window.start <= $0.cutoff && $0.cutoff < window.end }
    }

    private var lookback: Int {
        cycle == .customDays && (1...120).contains(intervalDays) ? max(40, intervalDays + 3) : 40
    }

    private func paymentDate(for cutoff: Date, calendar: Calendar) -> Date? {
        guard cycle == .monthly, let day = fixedPayday, (1...31).contains(day) else {
            return calendar.date(byAdding: .day, value: offset, to: cutoff)
        }
        guard let month = calendar.dateInterval(of: .month, for: cutoff),
            let candidate = date(on: day, in: month.start, calendar: calendar)
        else { return nil }
        return candidate >= cutoff ? candidate : date(on: day, in: month.end, calendar: calendar)
    }

    private func date(on day: Int, in monthStart: Date, calendar: Calendar) -> Date? {
        guard let days = calendar.range(of: .day, in: .month, for: monthStart) else { return nil }
        return calendar.date(byAdding: .day, value: min(day, days.count) - 1, to: monthStart)
    }

    private func periods(using cutoffs: [Date], calendar: Calendar) -> [Period] {
        zip(cutoffs, cutoffs.dropFirst()).compactMap { previous, cutoff in
            guard let start = calendar.date(byAdding: .day, value: 1, to: previous),
                var payday = paymentDate(for: cutoff, calendar: calendar)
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
        case .customDays: customCutoffs(in: window, calendar: calendar)
        }
    }

    private func customCutoffs(in window: DateInterval, calendar: Calendar) -> [Date] {
        guard (1...120).contains(intervalDays) else { return [] }
        let elapsed = calendar.dateComponents([.day], from: anchor, to: window.start).day ?? 0
        var distance = max(0, elapsed / intervalDays) * intervalDays
        var dates: [Date] = []
        while let date = calendar.date(byAdding: .day, value: distance, to: anchor),
            date < window.end
        {
            if window.start <= date { dates.append(date) }
            distance += intervalDays
        }
        return dates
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
