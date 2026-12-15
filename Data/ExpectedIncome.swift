import Foundation
import NummusCore
import SwiftData

@Model
final class ExpectedIncome {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var name: String
    private(set) var accountID: UUID
    private(set) var amount: Int64
    private(set) var dueDay: Date?
    private(set) var ledgerID: UUID?
    private(set) var ownsEntry = false
    private(set) var cancelledAt: Date?
    private(set) var reversedAt: Date?

    init(name: String, accountID: UUID, amount: Int64, dueDay: Date?) {
        id = UUID()
        self.name = name
        self.accountID = accountID
        self.amount = amount
        self.dueDay = dueDay
    }

    var isOpen: Bool { ledgerID == nil && cancelledAt == nil }
    var isReceived: Bool { ledgerID != nil && reversedAt == nil }

    func update(name: String, accountID: UUID, amount: Int64, dueDay: Date?) {
        guard isOpen else { return }
        self.name = name
        self.accountID = accountID
        self.amount = amount
        self.dueDay = dueDay
    }

    func setCancelled(_ value: Bool) {
        guard ledgerID == nil else { return }
        cancelledAt = value ? .now : nil
    }

    @MainActor
    func receive(
        amount: Int64, day: Date, using match: LedgerEntry? = nil, separately: Bool = false,
        today: Date, locale: Locale, in context: ModelContext, installmentID: UUID? = nil
    ) throws {
        let parts = try context.fetch(FetchDescriptor<ExpectedIncomePart>())
        if let installmentID, parts.contains(where: { $0.id == installmentID }) { return }
        if isReceived { return }
        guard isOpen else { throw ExpectedIncomeIssue.closed }
        let accountID = self.accountID
        let descriptor = FetchDescriptor<CashAccount>(predicate: #Predicate { $0.id == accountID })
        guard let account = try context.fetch(descriptor).first, let currency = account.currency
        else {
            throw LedgerIssue.selectAccount
        }

        let allExpectations = try context.fetch(FetchDescriptor<ExpectedIncome>())
        let receipts = try context.fetch(FetchDescriptor<PayrollReceipt>())
        let used = Self.linkedIDs(allExpectations).union(PayrollPosting.linkedIDs(receipts))
            .union(ExpectedIncomePart.linkedIDs(parts))
        let depositDay = match?.day ?? LedgerDates.calendar.startOfDay(for: day)
        let units = match?.amount ?? amount
        if installmentID != nil {
            let paid = try Money.total(
                minorUnits: parts.filter {
                    $0.expectationID == id && $0.reversedAt == nil
                }.map(\.amount), currency: currency)
            guard units > 0, units < max(0, self.amount - paid.minorUnits) else {
                throw ExpectedIncomeIssue.invalidInstallment
            }
        }
        let depositID: UUID
        let owned: Bool
        let availability: (LedgerEntry) -> Bool = { entry in
            Self.canMatch(entry, accountID: accountID, excluding: used)
        }

        if let match {
            guard availability(match) else { throw ExpectedIncomeIssue.invalidMatch }
            depositID = match.id
            owned = false
        } else {
            let entries = try context.fetch(FetchDescriptor<LedgerEntry>())
            if !separately,
                entries.contains(where: {
                    availability($0) && $0.amount == amount && $0.day == depositDay
                })
            {
                throw ExpectedIncomeIssue.existingIncome
            }
            var posting = LedgerDraft(kind: .income, accountID: accountID, day: depositDay)
            posting.amount = Money(minorUnits: amount, currency: currency).entryText(locale: locale)
            posting.name = name
            try posting.stage(locale: locale, today: today, in: context)
            depositID = posting.id
            owned = true
        }
        if let installmentID {
            context.insert(
                ExpectedIncomePart(
                    id: installmentID, expectationID: id, ledgerID: depositID,
                    amount: units, day: depositDay, ownsEntry: owned))
        } else {
            ledgerID = depositID
            ownsEntry = owned
        }
        try LedgerDraft.commit(in: context)
        WorkReminders.updateAfterSave(in: context)
    }

    @MainActor
    func reverse(in context: ModelContext) throws {
        guard isReceived, let ledgerID else { return }
        if ownsEntry {
            let descriptor = FetchDescriptor<LedgerEntry>(
                predicate: #Predicate { $0.id == ledgerID })
            guard let entry = try context.fetch(descriptor).first else {
                throw ExpectedIncomeIssue.invalidMatch
            }
            try LedgerDraft.stageReversal(entry, in: context)
        }
        reversedAt = .now
        try LedgerDraft.commit(in: context)
        WorkReminders.updateAfterSave(in: context)
    }

    static func canMatch(_ entry: LedgerEntry, accountID: UUID, excluding used: Set<UUID>) -> Bool {
        entry.kind == .income && entry.reversedAt == nil && entry.accountID == accountID
            && !used.contains(entry.id)
    }

    static func linkedIDs(_ expectations: [ExpectedIncome]) -> Set<UUID> {
        Set(expectations.filter(\.isReceived).compactMap(\.ledgerID))
    }

    @MainActor
    static func hasLedgerLink(_ id: UUID, in context: ModelContext) throws -> Bool {
        let descriptor = FetchDescriptor<ExpectedIncome>(
            predicate: #Predicate { $0.ledgerID == id && $0.reversedAt == nil })
        let parts = FetchDescriptor<ExpectedIncomePart>(
            predicate: #Predicate { $0.ledgerID == id && $0.reversedAt == nil })
        return try context.fetchCount(descriptor) > 0 || context.fetchCount(parts) > 0
    }
}

enum ExpectedIncomeIssue: Error {
    case closed
    case invalidMatch
    case existingIncome
    case invalidInstallment
}
