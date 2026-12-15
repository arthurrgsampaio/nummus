import Foundation
import NummusCore

struct MonthlyBudgetOutlook {
    let postedIncome: Money
    let postedOutflows: Money
    let datedReceipts: Money
    let unpaidBills: Money
    let remainingSpending: Money
    let remainingSavings: Money
    let afterSavings: Money

    @MainActor
    init(
        activity: MonthlyPlanActivity, pendingBills: [BillOccurrence],
        expectations: [ExpectedIncome],
        payroll: [PayrollPeriod], links: [PayrollPeriodReceipt], receipts: [PayrollReceipt],
        plan: MonthlyBudget, today: Date, forecastReceipts: [BillCashFlow.Receipt]? = nil
    ) throws {
        let currency = activity.currency
        let window = activity.window
        let report = MoneyReport(
            currency: currency, window: window, accountID: nil, accounts: activity.accounts,
            entries: activity.entries, employerByID: [:], matchedEmployerByLedger: [:])
        let firstForecastDay = max(window.start, today)
        let accountIDs = Set(activity.accounts.filter { $0.currency == currency }.map(\.id))
        let openBills = pendingBills.filter {
            $0.isOpen && $0.day >= window.start && $0.day < window.end
                && accountIDs.contains($0.plan.accountID)
        }
        let manual = expectations.filter {
            $0.isOpen && accountIDs.contains($0.accountID)
                && $0.dueDay.map { $0 >= firstForecastDay && $0 < window.end } == true
        }
        let pay = payroll.compactMap { period -> Money? in
            guard period.currency == currency, period.payday >= firstForecastDay,
                period.payday < window.end, period.accountID.map(accountIDs.contains) == true
            else { return nil }
            return PayrollPeriods.outstanding(for: period, links: links, receipts: receipts)
        }

        postedIncome = try report.total(.income)
        let signedOutflows = try report.total(.expense).adding(report.total(.transferFee))
        postedOutflows = try Money(minorUnits: 0, currency: currency).subtracting(signedOutflows)
        datedReceipts = try Money.total(
            minorUnits: forecastReceipts.map { rows in
                rows.filter { accountIDs.contains($0.accountID) }.map(\.amount)
            } ?? (manual.map(\.amount) + pay.map(\.minorUnits)), currency: currency)
        unpaidBills = try Money.total(minorUnits: openBills.map(\.remaining), currency: currency)
        func remaining(_ target: Int64, after actual: Money) throws -> Money {
            let difference = try Money(minorUnits: target, currency: currency).subtracting(actual)
            return Money(minorUnits: max(0, difference.minorUnits), currency: currency)
        }

        let essential = try remaining(plan.essential, after: activity.spending(.essential))
        let discretionary = try remaining(
            plan.discretionary, after: activity.spending(.discretionary))
        remainingSpending = try essential.adding(discretionary)
        let saved = try activity.netContributions()
        remainingSavings = try remaining(plan.savings, after: saved)
        let income = try postedIncome.adding(datedReceipts)
        let spending = try postedOutflows.adding(unpaidBills).adding(remainingSpending)
        let plannedSavings = try saved.adding(remainingSavings)
        afterSavings = try income.subtracting(spending).subtracting(plannedSavings)
    }
}
