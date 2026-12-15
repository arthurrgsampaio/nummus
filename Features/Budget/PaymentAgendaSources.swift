import SwiftData
import SwiftUI

@MainActor
struct PaymentAgendaSources: DynamicProperty {
    @Query private var schedules: [EmployerPayrollSchedule]
    @Query private var revisions: [PayrollScheduleRevision]
    @Query var periods: [PayrollPeriod]
    @Query private var assignments: [PayrollPeriodShift]
    @Query private var receipts: [PayrollReceipt]
    @Query private var links: [PayrollPeriodReceipt]
    @Query private var shifts: [ShiftRecord]
    @Query private var deductions: [EstimatedDeduction]
    @Query private var premiums: [ShiftPayAddition]
    @Query var employers: [Employer]
    @Query var accounts: [CashAccount]
    @Query private var archives: [AccountArchive]
    @Query var expectations: [ExpectedIncome]
    @Query var overrides: [PaymentDateOverride]
    @Query private var incomeParts: [ExpectedIncomePart]

    var activeAccounts: [CashAccount] {
        let ids = Set(archives.map(\.accountID))
        return accounts.filter { !ids.contains($0.id) }
    }

    @MainActor
    func agenda(from start: Date, until end: Date, today: Date) -> PaymentAgenda? {
        guard start < end else { return nil }
        return try? PaymentAgenda(
            window: DateInterval(start: start, end: end), today: today, schedules: schedules,
            revisions: revisions, periods: periods, assignments: assignments, receipts: receipts,
            links: links, shifts: shifts, deductions: deductions, premiums: premiums,
            employers: employers, accounts: accounts, expectations: expectations,
            overrides: overrides, incomeParts: incomeParts,
            unavailableAccounts: Set(archives.map(\.accountID)))
    }
}
