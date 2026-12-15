import CryptoKit
import Foundation
import NummusCore
import SwiftData

@MainActor
enum ForecastReminders {
    static func build(
        in context: ModelContext, enabled: Set<ReminderTopic>, now: Date, minuteOfDay: Int,
        timeZone: TimeZone
    ) throws -> [WorkReminderAgenda.Item] {
        let today = LedgerDates.today(in: timeZone, now: now)
        let calendar = LedgerDates.calendar
        guard let start = calendar.date(byAdding: .day, value: -45, to: today),
            let end = calendar.date(byAdding: .day, value: 32, to: today)
        else { return [] }
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        let agenda = try PaymentAgenda(
            window: DateInterval(start: start, end: end), today: today,
            schedules: context.fetch(FetchDescriptor<EmployerPayrollSchedule>()),
            revisions: context.fetch(FetchDescriptor<PayrollScheduleRevision>()),
            periods: context.fetch(FetchDescriptor<PayrollPeriod>()),
            assignments: context.fetch(FetchDescriptor<PayrollPeriodShift>()),
            receipts: context.fetch(FetchDescriptor<PayrollReceipt>()),
            links: context.fetch(FetchDescriptor<PayrollPeriodReceipt>()),
            shifts: context.fetch(FetchDescriptor<ShiftRecord>()),
            deductions: context.fetch(FetchDescriptor<EstimatedDeduction>()),
            premiums: context.fetch(FetchDescriptor<ShiftPayAddition>()),
            employers: context.fetch(FetchDescriptor<Employer>()), accounts: accounts,
            expectations: context.fetch(FetchDescriptor<ExpectedIncome>()),
            overrides: context.fetch(FetchDescriptor<PaymentDateOverride>()),
            incomeParts: context.fetch(FetchDescriptor<ExpectedIncomePart>()),
            unavailableAccounts: Set(
                context.fetch(FetchDescriptor<AccountArchive>()).map(\.accountID)))
        return agenda.entries.flatMap { entry -> [WorkReminderAgenda.Item] in
            guard !entry.payment.closed, let payday = entry.payment.payday else { return [] }
            if let outstanding = try? entry.payment.outstanding(), outstanding.minorUnits == 0 {
                return []
            }
            let manual = entry.expectationID != nil
            let topics: [(ReminderTopic, Date?)] = [
                (manual ? .expectedIncome : .payrollPayday, payday),
                (
                    manual ? .expectedIncomeOverdue : .payrollOverdue,
                    calendar.date(byAdding: .day, value: 1, to: payday)
                ),
            ]
            return topics.compactMap { topic, day in
                guard enabled.contains(topic), let day,
                    let date = WorkReminderAgenda.instant(
                        on: day, minuteOfDay: minuteOfDay, timeZone: timeZone)
                else { return nil }
                let record = entry.periodID ?? entry.expectationID ?? stableID(entry.id)
                let reference =
                    entry.periodID == nil && entry.expectationID == nil ? "financialCalendar" : nil
                return WorkReminderAgenda.Item(
                    topic: topic, recordID: record, date: date, reference: reference)
            }
        }
    }

    private static func stableID(_ value: String) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(value.utf8)).prefix(16))
        return UUID(
            uuid: (
                bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
            ))
    }
}
