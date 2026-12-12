import Foundation
import SwiftData

@Model
final class BillInstallment {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var occurrenceKey: String
    private(set) var ledgerID: UUID
    private(set) var amount: Int64
    private(set) var day: Date
    private(set) var reversedAt: Date?

    init(id: UUID, occurrenceKey: String, ledgerID: UUID, amount: Int64, day: Date) {
        self.id = id
        self.occurrenceKey = occurrenceKey
        self.ledgerID = ledgerID
        self.amount = amount
        self.day = day
    }

    func reverse() { reversedAt = .now }

    @MainActor
    static func forOccurrence(_ key: String, in context: ModelContext) throws -> [BillInstallment] {
        let descriptor = FetchDescriptor<BillInstallment>(
            predicate: #Predicate { $0.occurrenceKey == key })
        return try context.fetch(descriptor)
    }

    @MainActor
    static func hasLedgerLink(_ id: UUID, in context: ModelContext) throws -> Bool {
        var descriptor = FetchDescriptor<BillInstallment>(
            predicate: #Predicate { $0.ledgerID == id })
        descriptor.fetchLimit = 1
        return try context.fetchCount(descriptor) > 0
    }

    static func remaining(_ amount: Int64, after installments: [BillInstallment]) -> Int64 {
        // Each installment is smaller than the unpaid amount when posted.
        installments.filter { $0.reversedAt == nil }.reduce(amount) { $0 - $1.amount }
    }
}
