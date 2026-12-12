import Foundation

public enum BillRecurrence: String, CaseIterable, Sendable {
    case once, weekly, fortnightly, monthly, quarterly, yearly

    public func dates(
        anchoredAt anchor: Date, in window: DateInterval, calendar: Calendar
    ) -> [Date] {
        if self == .once {
            return anchor >= window.start && anchor < window.end ? [anchor] : []
        }

        let component: Calendar.Component = self == .weekly || self == .fortnightly ? .day : .month
        let step: Int
        switch self {
        case .once: step = 1
        case .weekly: step = 7
        case .fortnightly: step = 14
        case .monthly: step = 1
        case .quarterly: step = 3
        case .yearly: step = 12
        }
        let base =
            component == .month
            ? calendar.dateInterval(of: .month, for: anchor)?.start ?? anchor : anchor
        var offset = max(
            0,
            (calendar.dateComponents([component], from: base, to: window.start).value(
                for: component) ?? 0) / step)
        var dates: [Date] = []

        while let date = dueDate(
            anchor: anchor, base: base, offset: offset * step, component: component,
            calendar: calendar),
            date < window.end
        {
            if date >= window.start { dates.append(date) }
            offset += 1
        }
        return dates
    }

    private func dueDate(
        anchor: Date, base: Date, offset: Int, component: Calendar.Component, calendar: Calendar
    ) -> Date? {
        guard let candidate = calendar.date(byAdding: component, value: offset, to: base) else {
            return nil
        }
        guard component == .month, let days = calendar.range(of: .day, in: .month, for: candidate)
        else { return candidate }
        let day = min(calendar.component(.day, from: anchor), days.upperBound - 1)
        return calendar.date(byAdding: .day, value: day - 1, to: candidate)
    }
}
