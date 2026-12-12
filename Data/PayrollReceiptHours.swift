import Foundation
import SwiftData

@Model
final class PayrollReceiptHours {
    @Attribute(.unique) private(set) var receiptID: UUID
    private(set) var minutes: Int

    private init(receiptID: UUID, minutes: Int) {
        self.receiptID = receiptID
        self.minutes = minutes
    }

    @MainActor
    static func set(_ minutes: Int?, for receipt: PayrollReceipt, in context: ModelContext) throws {
        guard receipt.isDraft else { throw PayrollIssue.finalized }
        let receiptID = receipt.id
        let query = FetchDescriptor<PayrollReceiptHours>(
            predicate: #Predicate { $0.receiptID == receiptID })
        if let item = try context.fetch(query).first {
            if let minutes { item.minutes = minutes } else { context.delete(item) }
        } else if let minutes {
            context.insert(PayrollReceiptHours(receiptID: receiptID, minutes: minutes))
        }
    }

    static func total(for receipts: [PayrollReceipt], recorded: [PayrollReceiptHours]) -> Int? {
        guard !receipts.isEmpty else { return nil }
        let byReceipt = Dictionary(
            uniqueKeysWithValues: recorded.map { ($0.receiptID, $0.minutes) })
        var total = 0
        for receipt in receipts {
            guard let minutes = byReceipt[receipt.id] else { return nil }
            let (next, overflow) = total.addingReportingOverflow(minutes)
            guard !overflow else { return nil }
            total = next
        }
        return total
    }
}
