import Foundation
import NummusCore
import SwiftData

@Model
final class FundTransfer {
    @Attribute(.unique) private(set) var movementID: UUID
    private(set) var ledgerID: UUID
    private(set) var reversalID: UUID?

    init(movementID: UUID, ledgerID: UUID) {
        self.movementID = movementID
        self.ledgerID = ledgerID
    }

    @MainActor
    static func hasLedgerLink(_ id: UUID, in context: ModelContext) throws -> Bool {
        let query = FetchDescriptor<FundTransfer>(predicate: #Predicate { $0.ledgerID == id })
        return try context.fetchCount(query) > 0
    }

    @MainActor
    func reverse(_ movement: FundMovement, in context: ModelContext) throws {
        guard reversalID == nil, movement.id == movementID else { return }
        let ledger = ledgerID
        let query = FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.id == ledger })
        guard let entry = try context.fetch(query).first else { throw FundIssue.missingTransfer }
        let funds = try context.fetch(FetchDescriptor<SavingsFund>())
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        guard let fund = funds.first(where: { $0.id == movement.fundID }),
            let holding = accounts.first(where: { $0.id == fund.accountID }),
            let currency = holding.currency
        else { throw LedgerIssue.selectAccount }
        let corrective = FundMovement(
            id: UUID(), fundID: movement.fundID, minorUnits: -movement.minorUnits,
            day: movement.day, note: "Transfer reversal")
        let movements = try context.fetch(FetchDescriptor<FundMovement>()) + [corrective]
        try FundMovementDraft.validateWithdrawal(movements, fundID: fund.id, currency: currency)
        do {
            try LedgerDraft.stageReversal(entry, in: context)
            context.insert(corrective)
            reversalID = corrective.id
            try LedgerDraft.commit(in: context)
        } catch {
            context.rollback()
            throw error
        }
    }
}
