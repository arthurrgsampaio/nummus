import Foundation
import NummusCore
import SwiftData

@MainActor
enum PlanningReminders {
    private static let monthlyID = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    static func build(
        in context: ModelContext, enabled: Set<ReminderTopic>, now: Date, minuteOfDay: Int,
        timeZone: TimeZone
    ) throws -> [WorkReminderAgenda.Item] {
        let calendar = LedgerDates.calendar
        let today = LedgerDates.today(in: timeZone, now: now)
        guard let month = calendar.dateInterval(of: .month, for: today),
            let lastDay = calendar.date(byAdding: .day, value: -1, to: month.end)
        else { return [] }

        func instant(_ day: Date) -> Date? {
            WorkReminderAgenda.instant(on: day, minuteOfDay: minuteOfDay, timeZone: timeZone)
        }

        var items: [WorkReminderAgenda.Item] = []
        if enabled.contains(.backup) {
            for monthStart in [month.start, month.end] {
                if let interval = calendar.dateInterval(of: .month, for: monthStart),
                    let day = calendar.date(byAdding: .day, value: -1, to: interval.end),
                    let date = instant(day)
                {
                    items.append(.init(topic: .backup, recordID: monthlyID, date: date))
                }
            }
        }

        guard enabled.contains(.projectedShortfall) || enabled.contains(.monthlySavings) else {
            return items
        }
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        let funds = try context.fetch(FetchDescriptor<SavingsFund>())
        let movements = try context.fetch(FetchDescriptor<FundMovement>())
        if enabled.contains(.monthlySavings), let date = instant(lastDay),
            try belowSavingsTarget(
                in: context, month: month, accounts: accounts, funds: funds, movements: movements)
        {
            items.append(.init(topic: .monthlySavings, recordID: monthlyID, date: date))
        }
        if enabled.contains(.projectedShortfall) {
            let pending = try BillOccurrence.pending(
                plans: context.fetch(FetchDescriptor<BillPlan>()),
                events: context.fetch(FetchDescriptor<BillEvent>()),
                revisions: context.fetch(FetchDescriptor<BillScheduleRevision>()),
                installments: context.fetch(FetchDescriptor<BillInstallment>()), before: month.end)
            let balances = try FundBalances(
                accounts: accounts, entries: context.fetch(FetchDescriptor<LedgerEntry>()),
                funds: funds, movements: movements)
            for account in accounts {
                guard let opening = try? balances.snapshot(for: account, through: today).unreserved,
                    let forecast = try? BillCashFlow(
                        account: account, opening: opening, pending: pending,
                        today: today, end: month.end),
                    let shortfall = forecast.firstShortfall,
                    let date = instant(shortfall.day)
                else { continue }
                items.append(.init(topic: .projectedShortfall, recordID: account.id, date: date))
            }
        }
        return items
    }

    private static func belowSavingsTarget(
        in context: ModelContext, month: DateInterval, accounts: [CashAccount],
        funds: [SavingsFund],
        movements: [FundMovement]
    ) throws -> Bool {
        let budgets = try context.fetch(FetchDescriptor<MonthlyBudget>())
        for currency in Set(accounts.compactMap(\.currency)) {
            let plan = budgets.filter {
                $0.currencyCode == currency.rawValue && $0.month <= month.start
            }
            .max { $0.month < $1.month }
            guard let plan, plan.savings > 0 else { continue }
            let activity = MonthlyPlanActivity(
                currency: currency, window: month, accounts: accounts, entries: [],
                assignments: [], billEvents: [], funds: funds, movements: movements)
            if try activity.netContributions().minorUnits < plan.savings { return true }
        }
        return false
    }
}
