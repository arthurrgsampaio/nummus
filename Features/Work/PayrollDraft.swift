import Foundation
import NummusCore
import SwiftData

struct PayrollDraft {
    var currency: Currency
    var receivedDay: Date
    var net = ""
    var gross = ""
    var paye = ""
    var usc = ""
    var prsi = ""
    var otherDeductions = ""
    var paidHours = ""
    var paidMinutes = ""
    var expectedNet = ""
    var reference = ""
    var note = ""
    var hasPeriod = false
    var periodStart: Date
    var periodEnd: Date

    init(currency: Currency, receivedDay: Date) {
        self.currency = currency
        self.receivedDay = receivedDay
        periodStart = receivedDay
        periodEnd = receivedDay
    }

    init(receipt: PayrollReceipt, locale: Locale, paid: Int? = nil) {
        self.init(currency: receipt.currency ?? .eur, receivedDay: receipt.receivedDay)
        net = entryText(receipt.net, locale: locale)
        gross = entryText(receipt.gross, locale: locale)
        paye = entryText(receipt.paye, locale: locale)
        usc = entryText(receipt.usc, locale: locale)
        prsi = entryText(receipt.prsi, locale: locale)
        otherDeductions = entryText(receipt.otherDeductions, locale: locale)
        expectedNet = entryText(receipt.expectedNet, locale: locale)
        reference = receipt.reference ?? ""
        note = receipt.note ?? ""
        if let paid {
            paidHours = String(paid / 60)
            paidMinutes = String(paid % 60)
        }
        if let start = receipt.periodStart, let end = receipt.periodEnd {
            hasPeriod = true
            periodStart = start
            periodEnd = end
        }
    }

    @MainActor
    func save(
        employerID: UUID, editing: PayrollReceipt?, today: Date, locale: Locale,
        in context: ModelContext
    ) throws {
        if let editing, !editing.isDraft { throw PayrollIssue.finalized }
        let calendar = LedgerDates.calendar
        let date = calendar.startOfDay(for: receivedDay)
        guard date <= today else { throw PayrollIssue.futureReceipt }
        let start = calendar.startOfDay(for: periodStart)
        let end = calendar.startOfDay(for: periodEnd)
        guard !hasPeriod || start <= end else { throw PayrollIssue.invalidPeriod }
        let net = try Money(entered: net, currency: currency, locale: locale).minorUnits
        let gross = try amount(gross, locale: locale)
        let expected = try amount(expectedNet, locale: locale)
        guard net >= 0, (gross ?? 0) >= 0, (expected ?? 0) >= 0 else {
            throw LedgerIssue.invalidAmount
        }

        let details = PayrollDetails(
            currency: currency, receivedDay: date, periodStart: hasPeriod ? start : nil,
            periodEnd: hasPeriod ? end : nil, net: net, gross: gross,
            paye: try amount(paye, locale: locale),
            usc: try amount(usc, locale: locale), prsi: try amount(prsi, locale: locale),
            otherDeductions: try amount(otherDeductions, locale: locale), expectedNet: expected,
            reference: nonblank(reference), note: nonblank(note))
        let minutes = try itemizedMinutes()
        do {
            let receipt: PayrollReceipt
            if let editing {
                editing.update(details)
                receipt = editing
            } else {
                receipt = PayrollReceipt(employerID: employerID, details: details)
                context.insert(receipt)
            }
            try PayrollReceiptHours.set(minutes, for: receipt, in: context)
            try LedgerDraft.commit(in: context)
        } catch {
            context.rollback()
            throw error
        }
    }

    private func itemizedMinutes() throws -> Int? {
        let hours = nonblank(paidHours)
        let minutes = nonblank(paidMinutes)
        guard hours != nil || minutes != nil else { return nil }
        guard let h = Int(hours ?? "0"), h >= 0, let m = Int(minutes ?? "0"),
            (0..<60).contains(m), h <= (Int.max - m) / 60
        else { throw PayrollIssue.invalidPaidTime }
        return h * 60 + m
    }

    private func amount(_ value: String, locale: Locale) throws -> Int64? {
        guard let value = nonblank(value) else { return nil }
        return try Money(entered: value, currency: currency, locale: locale).minorUnits
    }

    private func entryText(_ amount: Int64?, locale: Locale) -> String {
        amount.map { Money(minorUnits: $0, currency: currency).entryText(locale: locale) } ?? ""
    }

    private func nonblank(_ value: String) -> String? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}

enum PayrollIssue: Error {
    case finalized
    case futureReceipt
    case invalidPeriod
    case invalidPaidTime
    case currencyMismatch
    case duplicateReceipt
    case existingIncomeAvailable
    case invalidMatch
    case missingPayment
}

enum PayrollPosting {
    static func matches(
        _ entry: LedgerEntry, receipt: PayrollReceipt, account: CashAccount, linkedIDs: Set<UUID>
    ) -> Bool {
        entry.reversedAt == nil && entry.kind == .income && entry.accountID == account.id
            && entry.day == receipt.receivedDay && entry.amount == receipt.net
            && (entry.employerID == nil || entry.employerID == receipt.employerID)
            && !linkedIDs.contains(entry.id)
    }

    static func linkedIDs(_ receipts: [PayrollReceipt]) -> Set<UUID> {
        Set(receipts.filter(\.wasReceived).compactMap(\.ledgerID))
    }

    @MainActor
    static func confirm(
        _ receipt: PayrollReceipt, account: CashAccount, match: LedgerEntry?,
        recordSeparately: Bool = false, today: Date, locale: Locale, in context: ModelContext
    ) throws {
        if receipt.wasReceived { return }
        guard receipt.isDraft else { throw PayrollIssue.finalized }
        guard let currency = receipt.currency, account.currency == currency else {
            throw PayrollIssue.currencyMismatch
        }
        guard receipt.net > 0 else { throw LedgerIssue.invalidAmount }
        guard receipt.receivedDay <= today else { throw PayrollIssue.futureReceipt }
        let receipts = try context.fetch(FetchDescriptor<PayrollReceipt>())
        if receipts.contains(where: {
            $0.id != receipt.id && $0.wasReceived && $0.employerID == receipt.employerID
                && $0.receivedDay == receipt.receivedDay && $0.currencyCode == receipt.currencyCode
                && $0.net == receipt.net
                && ($0.reference == receipt.reference || receipt.reference == nil)
        }) {
            throw PayrollIssue.duplicateReceipt
        }

        let expectations = try context.fetch(FetchDescriptor<ExpectedIncome>())
        let parts = try context.fetch(FetchDescriptor<ExpectedIncomePart>())
        let linked = linkedIDs(receipts).union(ExpectedIncome.linkedIDs(expectations))
            .union(ExpectedIncomePart.linkedIDs(parts))
        if let match {
            guard matches(match, receipt: receipt, account: account, linkedIDs: linked) else {
                throw PayrollIssue.invalidMatch
            }
            receipt.attachPayment(match.id, ownsEntry: false)
        } else {
            let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
            if !recordSeparately,
                entries.contains(where: {
                    matches($0, receipt: receipt, account: account, linkedIDs: linked)
                })
            {
                throw PayrollIssue.existingIncomeAvailable
            }
            var posting = LedgerDraft(
                kind: .income, accountID: account.id, day: receipt.receivedDay)
            posting.amount = Money(minorUnits: receipt.net, currency: currency).entryText(
                locale: locale)
            posting.employerID = receipt.employerID
            let employerID = receipt.employerID
            let descriptor = FetchDescriptor<Employer>(
                predicate: #Predicate { $0.id == employerID })
            posting.name = try context.fetch(descriptor).first?.name ?? ""
            try posting.stage(locale: locale, today: today, in: context)
            receipt.attachPayment(posting.id, ownsEntry: true)
        }
        try LedgerDraft.commit(in: context)
    }

    @MainActor
    static func reverse(_ receipt: PayrollReceipt, in context: ModelContext) throws {
        guard receipt.wasReceived, let id = receipt.ledgerID else { return }
        if receipt.ownsLedgerEntry {
            let descriptor = FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.id == id })
            guard let entry = try context.fetch(descriptor).first else {
                throw PayrollIssue.missingPayment
            }
            try LedgerDraft.stageReversal(entry, in: context)
        }
        receipt.markReversed()
        try LedgerDraft.commit(in: context)
        WorkReminders.updateAfterSave(in: context)
    }
}
