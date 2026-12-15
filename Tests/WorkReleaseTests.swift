import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func completingAShiftPreservesItsOriginalScheduleAndReportsWorkedHours() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("work.store")
    let calendar = LedgerDates.calendar
    let day = Date(timeIntervalSince1970: 864_000)

    do {
        let schema = Schema(versionedSchema: NummusSchemaV11.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let employer = sampleEmployer(day)
        let timing = try ShiftTiming(
            start: day, end: day.addingTimeInterval(28_800), unpaidBreakMinutes: 45)
        let shift = ShiftRecord(
            employerID: employer.id, timing: timing, timeZoneIdentifier: "GMT",
            status: .scheduled, terms: employer.termsEffective(at: day))
        context.insert(employer)
        context.insert(shift)
        try context.save()
    }

    let current = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(current)
    let employer = try #require(context.fetch(FetchDescriptor<Employer>()).first)
    let shift = try #require(context.fetch(FetchDescriptor<ShiftRecord>()).first)
    var draft = ShiftDraft(shift: shift, calendar: calendar, duplicate: false)
    draft.status = .completed
    draft.end = day.addingTimeInterval(21_600)
    draft.breakText = "30"
    try draft.save(employer: employer, editing: shift, calendar: calendar, in: context)
    let original = try #require(context.fetch(FetchDescriptor<ShiftPlanSnapshot>()).first)
    #expect(original.end == day.addingTimeInterval(28_800))
    #expect(original.unpaidMinutes == 45)
    let summary = WorkActivity(
        shifts: [shift], deductions: [],
        window: DateInterval(start: day, end: day.addingTimeInterval(86_400)), status: .completed)
    #expect(summary.paid == 330)
    #expect(summary.estimates[.eur]?.gross == 66)
    try shift.delete(in: context)
    #expect(try context.fetchCount(FetchDescriptor<ShiftPlanSnapshot>()) == 0)
}

@MainActor
@Test
func generatedPayrollPeriodsReconcileInstallmentsWithoutPostingIncomeAgain() throws {
    let schema = Schema(versionedSchema: NummusSchemaV14.self)
    let config = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [config])
    let context = ModelContext(container)
    let day = Date(timeIntervalSince1970: 864_000)
    let schedule = EmployerPayrollSchedule(
        employerID: UUID(), cadence: .fortnightly,
        cutoffAnchor: day, daysToPay: 2, weekend: .unchanged)
    let next = try #require(schedule.suggestions(around: day, after: nil).first)
    #expect(next.start == day.addingTimeInterval(86_400))
    #expect(next.cutoff == day.addingTimeInterval(14 * 86_400))
    #expect(next.payday == day.addingTimeInterval(16 * 86_400))
    let employer = sampleEmployer(day)
    let timing = try ShiftTiming(
        start: next.start, end: next.start.addingTimeInterval(21_600), unpaidBreakMinutes: 60)
    let shift = ShiftRecord(
        employerID: employer.id, timing: timing, timeZoneIdentifier: "GMT", status: .completed,
        terms: employer.termsEffective(at: day))
    context.insert(employer)
    context.insert(shift)
    try EstimatedDeduction.apply(10, to: .shift(shift.id), in: context)
    try context.save()

    let destination = CashAccount(
        name: "Forecast", kind: .bank, opening: Money(minorUnits: 0, currency: .eur),
        openingDay: day, colorKey: "forest")
    context.insert(destination)
    try context.save()
    try PayrollPeriods.save(
        nil, employer: employer, dates: next, shiftIDs: [shift.id],
        currency: .eur, addition: 0, accountID: destination.id, in: context)
    let period = try #require(context.fetch(FetchDescriptor<PayrollPeriod>()).first)
    #expect(period.expectedNet == 5_400)
    #expect(period.accountID == destination.id)
    #expect(throws: LedgerIssue.accountHasHistory) {
        try AccountArchive.deleteUnused(destination, in: context)
    }
    #expect(throws: PayPeriodIssue.overlap) {
        try PayrollPeriods.save(
            nil, employer: employer, dates: next, shiftIDs: [],
            currency: .eur, addition: 0, in: context)
    }
    let account = CashAccount(
        name: "Sample", kind: .bank, opening: Money(minorUnits: 0, currency: .eur),
        openingDay: day, colorKey: "forest")
    context.insert(account)
    func receive(_ units: Int64, reference: String) throws -> PayrollReceipt {
        let details = PayrollDetails(
            currency: .eur, receivedDay: next.payday,
            periodStart: next.start, periodEnd: next.cutoff, net: units,
            gross: nil, paye: nil, usc: nil, prsi: nil, otherDeductions: nil, expectedNet: nil,
            reference: reference, note: nil)
        let receipt = PayrollReceipt(employerID: employer.id, details: details)
        context.insert(receipt)
        try PayrollPosting.confirm(
            receipt, account: account, match: nil,
            today: next.payday, locale: Locale(identifier: "en_IE"), in: context)
        return receipt
    }
    let first = try receive(2_000, reference: "sample-one")
    try PayrollPeriods.attach(first, to: period, final: false, in: context)
    let second = try receive(3_200, reference: "sample-two")
    try PayrollPeriods.attach(second, to: period, final: true, in: context)
    #expect(try context.fetchCount(FetchDescriptor<LedgerEntry>()) == 2)
    let links = try context.fetch(FetchDescriptor<PayrollPeriodReceipt>())
    #expect(
        PayrollPeriods.received(for: period, links: links, receipts: [first, second]).count == 2)
    try PayrollPosting.reverse(second, in: context)
    #expect(
        PayrollPeriods.received(for: period, links: links, receipts: [first, second]).count == 1)
    #expect(
        try account.balance(entries: context.fetch(FetchDescriptor<LedgerEntry>())).minorUnits
            == 2_000)
}

@MainActor
@Test
func workRemindersExcludeCompletedShiftsAndClosedPayroll() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let employer = sampleEmployer(day)
    let shift = ShiftRecord(
        employerID: employer.id,
        timing: try ShiftTiming(
            start: day, end: day.addingTimeInterval(3_600), unpaidBreakMinutes: 0),
        timeZoneIdentifier: "GMT", status: .scheduled, terms: employer.termsEffective(at: day))
    let period = try PayrollPeriod(
        employerID: employer.id, dates: PayrollPeriodDates(start: day, cutoff: day, payday: day),
        forecast: PayrollPeriodEstimate(
            shifts: [], deductions: [], currency: .eur, addition: 1_000), accountID: nil)
    let receipt = PayrollReceipt(
        employerID: employer.id,
        details: PayrollDetails(
            currency: .eur, receivedDay: day, periodStart: day, periodEnd: day, net: 1_000,
            gross: nil, paye: nil, usc: nil, prsi: nil, otherDeductions: nil, expectedNet: nil,
            reference: nil, note: nil))
    receipt.attachPayment(UUID(), ownsEntry: true)
    let link = PayrollPeriodReceipt(receiptID: receipt.id, periodID: period.id, isFinal: true)
    let reminders = WorkReminderAgenda.build(
        shifts: [shift], periods: [period], links: [link], receipts: [receipt],
        expectations: [
            ExpectedIncome(name: "Undated", accountID: UUID(), amount: 1_000, dueDay: nil)
        ],
        enabled: Set(ReminderTopic.allCases), lead: 30, minuteOfDay: 540, timeZone: .gmt)
    #expect(reminders.map(\.topic) == [.shiftStart, .shiftEnd])
    #expect(reminders.first?.date == day.addingTimeInterval(-1_800))
    let completed = ShiftRecord(
        employerID: employer.id, timing: try #require(shift.timing), timeZoneIdentifier: "GMT",
        status: .completed, terms: employer.termsEffective(at: day))
    #expect(
        WorkReminderAgenda.build(
            shifts: [completed], periods: [], links: [], receipts: [], expectations: [],
            enabled: [.shiftStart, .shiftEnd], lead: 30, minuteOfDay: 540, timeZone: .gmt
        ).isEmpty)
}

private func sampleEmployer(_ day: Date) -> Employer {
    Employer(
        name: "Sample employer", colorKey: "forest", iconName: "briefcase",
        initialTerms: EmploymentTerms(
            hourlyRate: 12, currency: .eur, effectiveDate: day, timeZoneIdentifier: "GMT"))
}
