import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func payrollDraftsKeepActualTaxesAndLinkOrPostIncomeOnlyOnce() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("payroll.store")
    let day = Date(timeIntervalSince1970: 86_400)
    let locale = Locale(identifier: "en_IE")

    do {
        let schema = Schema(versionedSchema: NummusSchemaV8.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let oldContext = ModelContext(container)
        let account = CashAccount(
            name: "Sample bank", kind: .bank,
            opening: Money(minorUnits: 10_000, currency: .eur), openingDay: day, colorKey: "forest")
        oldContext.insert(account)
        try oldContext.save()
    }

    let container = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(container)
    let account = try #require(context.fetch(FetchDescriptor<CashAccount>()).first)
    var employerDraft = EmployerDraft()
    employerDraft.name = "Sample employer"
    employerDraft.hourlyRate = "15"
    employerDraft.effectiveDate = day
    try employerDraft.save(in: context, locale: locale, calendar: LedgerDates.calendar)
    let employer = try #require(context.fetch(FetchDescriptor<Employer>()).first)
    var slip = PayrollDraft(currency: .eur, receivedDay: day)
    slip.net = "120.50"
    slip.gross = "150"
    slip.paye = "20"
    slip.usc = "4.50"
    slip.prsi = "5"
    slip.expectedNet = "115"
    try slip.save(employerID: employer.id, editing: nil, today: day, locale: locale, in: context)
    let receipt = try #require(context.fetch(FetchDescriptor<PayrollReceipt>()).first)
    #expect(receipt.isDraft)
    #expect(receipt.paye == 2_000)
    #expect(receipt.usc == 450)
    #expect(receipt.expectedNet == 11_500)
    #expect(try context.fetch(FetchDescriptor<LedgerEntry>()).isEmpty)

    try PayrollPosting.confirm(
        receipt, account: account, match: nil, today: day, locale: locale, in: context)
    try PayrollPosting.confirm(
        receipt, account: account, match: nil, today: day, locale: locale, in: context)
    let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
    #expect(entries.count == 1)
    #expect(try account.balance(entries: entries).minorUnits == 22_050)
    let posted = try #require(entries.first)
    #expect(throws: LedgerIssue.payrollPayment) { try LedgerDraft.reverse(posted, in: context) }
    try PayrollPosting.reverse(receipt, in: context)
    #expect(try account.balance(entries: entries).minorUnits == 10_000)
    #expect(posted.reversedAt != nil)

    var existing = LedgerDraft(kind: .income, accountID: account.id, day: day)
    existing.amount = "120.50"
    try existing.save(locale: locale, today: day, in: context)
    try slip.save(employerID: employer.id, editing: nil, today: day, locale: locale, in: context)
    let next = try #require(context.fetch(FetchDescriptor<PayrollReceipt>()).first { $0.isDraft })
    #expect(throws: PayrollIssue.existingIncomeAvailable) {
        try PayrollPosting.confirm(
            next, account: account, match: nil, today: day, locale: locale, in: context)
    }
    let manual = try #require(
        context.fetch(FetchDescriptor<LedgerEntry>()).first { $0.id == existing.id })
    try PayrollPosting.confirm(
        next, account: account, match: manual, today: day, locale: locale, in: context)
    #expect(try context.fetch(FetchDescriptor<LedgerEntry>()).count == 2)
    try PayrollPosting.reverse(next, in: context)
    #expect(manual.reversedAt == nil)
    #expect(next.reversedAt != nil)
}
