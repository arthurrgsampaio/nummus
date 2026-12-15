import Foundation
import SwiftData

@Model
final class ExpectedIncomePart {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var expectationID: UUID
    private(set) var ledgerID: UUID
    private(set) var amount: Int64
    private(set) var day: Date
    private(set) var ownsEntry: Bool
    private(set) var reversedAt: Date?

    init(id: UUID, expectationID: UUID, ledgerID: UUID, amount: Int64, day: Date, ownsEntry: Bool) {
        self.id = id
        self.expectationID = expectationID
        self.ledgerID = ledgerID
        self.amount = amount
        self.day = day
        self.ownsEntry = ownsEntry
    }

    @MainActor
    func reverse(in context: ModelContext) throws {
        guard reversedAt == nil else { return }
        if ownsEntry {
            let id = ledgerID
            let descriptor = FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.id == id })
            guard let entry = try context.fetch(descriptor).first else {
                throw ExpectedIncomeIssue.invalidMatch
            }
            try LedgerDraft.stageReversal(entry, in: context)
        }
        reversedAt = .now
        try LedgerDraft.commit(in: context)
        WorkReminders.updateAfterSave(in: context)
    }

    static func linkedIDs(_ parts: [ExpectedIncomePart]) -> Set<UUID> {
        Set(parts.filter { $0.reversedAt == nil }.map(\.ledgerID))
    }
}
