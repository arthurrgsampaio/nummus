import Foundation
import SwiftData

enum LedgerKind: String, CaseIterable {
    case income, expense, transfer, adjustment
}

@Model
final class LedgerEntry {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var kindCode: String
    private(set) var accountID: UUID
    private(set) var destinationID: UUID?
    private(set) var amount: Int64
    private(set) var receivedAmount: Int64?
    private(set) var transferFee: Int64
    private(set) var day: Date
    private(set) var createdAt: Date
    private(set) var name: String?
    private(set) var category: String?
    private(set) var note: String?
    private(set) var employerID: UUID?
    private(set) var reversedAt: Date?
    private(set) var replacementID: UUID?

    init(
        id: UUID, kind: LedgerKind, accountID: UUID, destinationID: UUID?,
        amount: Int64, receivedAmount: Int64?, transferFee: Int64, day: Date,
        name: String?, category: String?, note: String?, employerID: UUID?
    ) {
        self.id = id
        kindCode = kind.rawValue
        self.accountID = accountID
        self.destinationID = destinationID
        self.amount = amount
        self.receivedAmount = receivedAmount
        self.transferFee = transferFee
        self.day = day
        createdAt = .now
        self.name = name
        self.category = category
        self.note = note
        self.employerID = employerID
    }

    var kind: LedgerKind? {
        LedgerKind(rawValue: kindCode)
    }

    var accountIDs: [UUID] {
        [accountID] + (destinationID.map { [$0] } ?? [])
    }

    func movement(in account: UUID) -> Int64? {
        if account == destinationID { return receivedAmount }
        guard account == accountID, let kind else { return nil }
        switch kind {
        case .income, .adjustment: return amount
        case .expense: return -amount
        case .transfer: return -(amount + transferFee)
        }
    }

    func reverse(replacementID: UUID? = nil) {
        reversedAt = .now
        self.replacementID = replacementID
    }
}
