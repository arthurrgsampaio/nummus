import Foundation
import NummusCore

struct BudgetSpendingScenario {
    static func allocate(
        _ remaining: Money, from start: Date, until end: Date, calendar: Calendar
    ) -> [Date: Money] {
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        guard days > 0, remaining.minorUnits > 0 else { return [:] }
        let daily = remaining.minorUnits / Int64(days)
        let remainder = remaining.minorUnits % Int64(days)
        var allocation: [Date: Money] = [:]

        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else {
                continue
            }
            // Assign the extra minor units to earlier days to preserve the exact target.
            let amount = daily + (Int64(offset) < remainder ? 1 : 0)
            if amount > 0 {
                allocation[day] = Money(minorUnits: amount, currency: remaining.currency)
            }
        }
        return allocation
    }

    static func make(
        for currency: Currency, plans: [MonthlyBudget], today: Date, end: Date,
        actual: (DateInterval, SpendingBucket) throws -> Money
    ) throws -> [Date: Money] {
        let calendar = LedgerDates.calendar
        let plans = plans.filter { $0.currencyCode == currency.rawValue }.sorted {
            $0.month > $1.month
        }
        var allocation: [Date: Money] = [:]
        var start = today

        while start < end, let month = calendar.dateInterval(of: .month, for: start) {
            if let plan = plans.first(where: { $0.month <= month.start }) {
                let essential = max(0, plan.essential - (try actual(month, .essential).minorUnits))
                let discretionary = max(
                    0, plan.discretionary - (try actual(month, .discretionary).minorUnits))
                let remaining = try Money.total(
                    minorUnits: [essential, discretionary], currency: currency)
                allocation.merge(
                    allocate(remaining, from: start, until: month.end, calendar: calendar)
                ) { _, current in current }
            }
            start = month.end
        }

        return allocation.filter { $0.key < end }
    }
}
