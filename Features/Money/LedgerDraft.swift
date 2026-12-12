import Foundation
import NummusCore
import SwiftData

enum LedgerDates {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    static func today(in timeZone: TimeZone, now: Date = .now) -> Date {
        var local = calendar
        local.timeZone = timeZone
        let date = local.dateComponents([.year, .month, .day], from: now)
        return calendar.date(from: date) ?? calendar.startOfDay(for: now)
    }
}

struct LedgerDraft {
    let id = UUID()
    let kind: LedgerKind
    var accountID: UUID
    var destinationID: UUID?
    var amount = ""
    var received = ""
    var fee = ""
    var day: Date
    var name = ""
    var category = ""
    var note = ""
    var employerID: UUID?
    var spendingBucket: SpendingBucket?

    init(kind: LedgerKind, accountID: UUID, day: Date) {
        self.kind = kind
        self.accountID = accountID
        self.day = day
    }

    init(
        entry: LedgerEntry, accounts: [CashAccount], locale: Locale,
        spendingBucket: SpendingBucket? = nil
    ) {
        kind = entry.kind ?? .adjustment
        accountID = entry.accountID
        destinationID = entry.destinationID
        day = entry.day
        name = entry.name ?? ""
        category = entry.category ?? ""
        note = entry.note ?? ""
        employerID = entry.employerID
        self.spendingBucket = spendingBucket

        if let source = accounts.first(where: { $0.id == entry.accountID })?.currency {
            amount = Money(minorUnits: entry.amount, currency: source).entryText(locale: locale)
            if entry.transferFee > 0 {
                fee = Money(minorUnits: entry.transferFee, currency: source).entryText(
                    locale: locale)
            }
        }
        if let destination = accounts.first(where: { $0.id == entry.destinationID })?.currency,
            let receivedAmount = entry.receivedAmount
        {
            received = Money(minorUnits: receivedAmount, currency: destination).entryText(
                locale: locale)
        }
    }

    @MainActor
    func save(
        replacing original: LedgerEntry? = nil, locale: Locale, today: Date,
        in context: ModelContext
    ) throws {
        if let original, try Self.isBillPayment(original.id, in: context) {
            throw LedgerIssue.billPayment
        }
        if let original, try PayrollReceipt.paymentLink(for: original.id, in: context) != nil {
            throw LedgerIssue.payrollPayment
        }
        if let original, try FundTransfer.hasLedgerLink(original.id, in: context) {
            throw LedgerIssue.fundTransfer
        }
        if let original, try ExpectedIncome.hasLedgerLink(original.id, in: context) {
            throw LedgerIssue.expectedIncomePayment
        }
        do {
            try stage(replacing: original, locale: locale, today: today, in: context)
            try Self.commit(in: context)
        } catch {
            context.rollback()
            throw error
        }
    }

    @MainActor
    func stage(
        replacing original: LedgerEntry? = nil, locale: Locale, today: Date,
        in context: ModelContext
    ) throws {
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
        guard !entries.contains(where: { $0.id == id }) else { return }
        guard original == nil || original?.reversedAt == nil else {
            throw LedgerIssue.alreadyReversed
        }
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        let archived = Set(try context.fetch(FetchDescriptor<AccountArchive>()).map(\.accountID))
        if archived.contains(accountID), accountID != original?.accountID {
            throw LedgerIssue.archivedAccount
        }
        if kind == .transfer, let destinationID,
            archived.contains(destinationID), destinationID != original?.destinationID
        {
            throw LedgerIssue.archivedAccount
        }
        let entry = try makeEntry(accounts: accounts, locale: locale, today: today)
        let affected = Set(entry.accountIDs + (original?.accountIDs ?? []))
        let candidate = entries.filter { $0.id != original?.id } + [entry]
        try Self.validateBalances(accounts: accounts, affected: affected, entries: candidate)

        original?.reverse(replacementID: id)
        context.insert(entry)
        if kind == .expense, let spendingBucket {
            try SpendingAssignment.assign(spendingBucket, to: id, in: context)
        }
    }

    @MainActor
    static func reverse(_ entry: LedgerEntry, in context: ModelContext) throws {
        if try isBillPayment(entry.id, in: context) {
            throw LedgerIssue.billPayment
        }
        if try PayrollReceipt.paymentLink(for: entry.id, in: context) != nil {
            throw LedgerIssue.payrollPayment
        }
        if try FundTransfer.hasLedgerLink(entry.id, in: context) {
            throw LedgerIssue.fundTransfer
        }
        if try ExpectedIncome.hasLedgerLink(entry.id, in: context) {
            throw LedgerIssue.expectedIncomePayment
        }
        try stageReversal(entry, in: context)
        try commit(in: context)
    }

    @MainActor
    private static func isBillPayment(_ id: UUID, in context: ModelContext) throws -> Bool {
        try BillEvent.paymentLink(for: id, in: context) != nil
            || BillInstallment.hasLedgerLink(id, in: context)
    }

    @MainActor
    static func stageReversal(_ entry: LedgerEntry, in context: ModelContext) throws {
        guard entry.reversedAt == nil else { return }
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        let entries = try context.fetch(FetchDescriptor<LedgerEntry>()).filter { $0.id != entry.id }
        try validateBalances(accounts: accounts, affected: Set(entry.accountIDs), entries: entries)
        entry.reverse()
    }

    private func makeEntry(accounts: [CashAccount], locale: Locale, today: Date) throws
        -> LedgerEntry
    {
        guard let source = accounts.first(where: { $0.id == accountID }),
            let currency = source.currency
        else { throw LedgerIssue.selectAccount }
        let date = LedgerDates.calendar.startOfDay(for: day)
        guard date <= today, date >= source.openingDay else { throw LedgerIssue.invalidDate }
        let amount = try Money(entered: amount, currency: currency, locale: locale)
        guard kind == .adjustment ? amount.minorUnits != 0 : amount.minorUnits > 0
        else { throw LedgerIssue.invalidAmount }

        var incoming: Money?
        var feeAmount: Int64 = 0
        if kind == .transfer {
            guard let target = accounts.first(where: { $0.id == destinationID }),
                target.id != source.id,
                let targetCurrency = target.currency
            else { throw LedgerIssue.selectDestination }
            guard date >= target.openingDay else { throw LedgerIssue.invalidDate }
            incoming =
                targetCurrency == currency
                ? amount
                : try Money(
                    entered: received, currency: targetCurrency, locale: locale)
            guard let incoming, incoming.minorUnits > 0 else { throw LedgerIssue.invalidAmount }
            if !fee.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let charge = try Money(entered: fee, currency: currency, locale: locale)
                guard charge.minorUnits >= 0 else { throw LedgerIssue.invalidAmount }
                _ = try amount.adding(charge)
                feeAmount = charge.minorUnits
            }
        }
        let note = note.nilIfBlank
        if kind == .adjustment, note == nil { throw LedgerIssue.reasonRequired }

        return LedgerEntry(
            id: id, kind: kind, accountID: source.id,
            destinationID: kind == .transfer ? destinationID : nil,
            amount: amount.minorUnits, receivedAmount: incoming?.minorUnits, transferFee: feeAmount,
            day: date, name: name.nilIfBlank, category: category.nilIfBlank, note: note,
            employerID: kind == .income ? employerID : nil)
    }

    private static func validateBalances(
        accounts: [CashAccount], affected: Set<UUID>, entries: [LedgerEntry]
    ) throws {
        for account in accounts where affected.contains(account.id) {
            _ = try account.balance(entries: entries)
        }
    }

    @MainActor
    static func commit(in context: ModelContext) throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        if [ReminderTopic.projectedShortfall, .monthlySavings].contains(where: {
            UserDefaults.standard.bool(forKey: $0.key)
        }) {
            WorkReminders.updateAfterSave(in: context)
        }
    }
}

extension Money {
    init(entered text: String, currency: Currency, locale: Locale) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let negative = trimmed.hasPrefix("-")
        let magnitude = negative ? String(trimmed.dropFirst()) : trimmed
        let parts = magnitude.components(separatedBy: locale.decimalSeparator ?? ".")
        guard parts.count <= 2, parts.allSatisfy({ !$0.isEmpty }), parts.joined().count <= 38,
            parts.joined().utf8.allSatisfy({ (48...57).contains($0) }),
            let decimal = Decimal(
                string: (negative ? "-" : "") + parts.joined(separator: "."),
                locale: Locale(identifier: "en_US_POSIX"))
        else { throw LedgerIssue.invalidAmount }
        try self.init(exactly: decimal, currency: currency)
    }

    func entryText(locale: Locale) -> String {
        majorUnits.formatted(
            .number.locale(locale).grouping(.never).precision(
                .fractionLength(0...currency.minorUnitDigits)))
    }

    func displayText(locale: Locale) -> String {
        majorUnits.formatted(
            .currency(code: currency.rawValue).locale(locale)
                .precision(.fractionLength(currency.minorUnitDigits)))
    }
}

enum LedgerIssue: Error, Equatable {
    case nameRequired
    case selectAccount
    case selectDestination
    case invalidDate
    case invalidAmount
    case reasonRequired
    case alreadyReversed
    case billPayment
    case payrollPayment
    case expectedIncomePayment
    case fundTransfer
    case archivedAccount
    case accountHasHistory
}

extension String {
    fileprivate var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
