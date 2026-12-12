import Foundation

struct BillReminderSchedule {
    let occurrenceID: String
    let method: BillMethod
    let date: Date

    static func make(
        open: [BillOccurrence], reminders: [BillReminder], now: Date, today: Date, end: Date,
        timeZone: TimeZone
    ) -> [Self] {
        let byPlan = Dictionary(uniqueKeysWithValues: reminders.map { ($0.planID, $0) })
        let calendar = LedgerDates.calendar
        var local = calendar
        local.timeZone = timeZone

        return open.flatMap { bill -> [Self] in
            guard let rule = byPlan[bill.plan.id] else { return [] }
            var days: [Date] = []
            if let advance = calendar.date(byAdding: .day, value: -rule.leadDays, to: bill.day) {
                days.append(advance)
            }
            if rule.followsUp {
                let elapsed = calendar.dateComponents([.day], from: bill.day, to: today).day ?? 0
                let firstWeek = max(1, (max(0, elapsed) + 6) / 7)
                var week = firstWeek
                while let day = calendar.date(byAdding: .day, value: 7 * week, to: bill.day),
                    day < end
                {
                    days.append(day)
                    week += 1
                }
            }

            return days.compactMap { day in
                var components = calendar.dateComponents([.year, .month, .day], from: day)
                components.hour = rule.minuteOfDay / 60
                components.minute = rule.minuteOfDay % 60
                guard let date = local.date(from: components), date > now else { return nil }
                return Self(occurrenceID: bill.id, method: bill.method, date: date)
            }
        }.sorted { ($0.date, $0.occurrenceID) < ($1.date, $1.occurrenceID) }
    }
}
