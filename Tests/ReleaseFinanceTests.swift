import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func combinedCashFlowStillShowsAnIndividualAccountShortfall() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let end = day.addingTimeInterval(86_400)
    func account(_ name: String, _ amount: Int64) -> CashAccount {
        CashAccount(
            name: name, kind: .bank, opening: Money(minorUnits: amount, currency: .eur),
            openingDay: day, colorKey: "forest")
    }
    let first = account("Sample", 1_000)
    let second = account("Reserve", 10_000)
    let plan = BillPlan(
        name: "Sample bill", accountID: first.id, amount: 2_000, anchor: day,
        endDay: nil, recurrence: .once, method: .manual, category: nil)
    let pending = BillOccurrence.pending(plans: [plan], events: [], before: end)
    let summaries = try [first, second].map { account in
        let opening = Money(minorUnits: account.openingMinorUnits, currency: .eur)
        let flow = try BillCashFlow(
            account: account, opening: opening, pending: pending, today: day, end: end)
        return CombinedCashFlow.AccountFlow(account: account, opening: opening, flow: flow)
    }
    let consolidated = try CombinedCashFlow(currency: .eur, accounts: summaries)
    #expect(consolidated.points.last?.unreserved.minorUnits == 9_000)
    #expect(consolidated.atRisk.map(\.account.id) == [first.id])
    #expect(consolidated.atRisk.first?.flow.firstShortfall?.lowest.minorUnits == -1_000)
}

@MainActor
@Test
func selectedHourlyPremiumAndReportedHoursAreKeptSeparate() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let schema = Schema(versionedSchema: NummusSchemaV13.self)
    let config = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [config])
    let context = ModelContext(container)
    let locale = Locale(identifier: "en_IE")
    var draft = PayrollDraft(currency: .eur, receivedDay: day)
    draft.net = "60"
    draft.paidHours = "4"
    draft.paidMinutes = "30"
    let employerID = UUID()
    try draft.save(employerID: employerID, editing: nil, today: day, locale: locale, in: context)
    let receipt = try #require(context.fetch(FetchDescriptor<PayrollReceipt>()).first)
    let amounts = try context.fetch(FetchDescriptor<PayrollReceiptHours>())
    #expect(PayrollReceiptHours.total(for: [receipt], recorded: amounts) == 270)
    #expect(receipt.net == 6_000)

    let terms = EmploymentTerms(
        hourlyRate: 12, currency: .eur, effectiveDate: day, timeZoneIdentifier: "GMT")
    let shift = ShiftRecord(
        employerID: employerID,
        timing: try ShiftTiming(
            start: day, end: day.addingTimeInterval(14_400), unpaidBreakMinutes: 0),
        timeZoneIdentifier: "GMT", status: .completed, terms: terms)
    let premium = try ShiftPayAddition.rateAmount(
        rate: Money(minorUnits: 450, currency: .eur), for: 90)
    let addition = ShiftPayAddition(shiftID: shift.id, amount: premium, title: "Sample premium")
    let estimate = try PayrollPeriodEstimate(
        shifts: [shift], deductions: [], currency: .eur, addition: 0, premiums: [addition])
    #expect(estimate.minutes == 240)
    #expect(estimate.gross == 5_475)
    #expect(estimate.net == nil)
}
