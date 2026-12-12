import Foundation
import NummusCore
import SwiftData

enum SpendingBucket: String, CaseIterable {
    case essential, discretionary
}

@Model
final class MonthlyBudget {
    @Attribute(.unique) private(set) var key: String
    private(set) var month: Date
    private(set) var currencyCode: String
    private(set) var essential: Int64
    private(set) var discretionary: Int64
    private(set) var savings: Int64

    init(month: Date, currency: Currency, essential: Int64, discretionary: Int64, savings: Int64) {
        key = Self.identity(month: month, currency: currency)
        self.month = month
        currencyCode = currency.rawValue
        self.essential = essential
        self.discretionary = discretionary
        self.savings = savings
    }

    static func identity(month: Date, currency: Currency) -> String {
        "\(Int64(month.timeIntervalSince1970)):\(currency.rawValue)"
    }

    func update(essential: Int64, discretionary: Int64, savings: Int64) {
        self.essential = essential
        self.discretionary = discretionary
        self.savings = savings
    }
}

@Model
final class SpendingAssignment {
    @Attribute(.unique) private(set) var ledgerID: UUID
    private(set) var bucketCode: String

    private init(ledgerID: UUID, bucket: SpendingBucket) {
        self.ledgerID = ledgerID
        bucketCode = bucket.rawValue
    }

    var bucket: SpendingBucket? { SpendingBucket(rawValue: bucketCode) }

    @MainActor
    static func assign(_ bucket: SpendingBucket, to id: UUID, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<SpendingAssignment>(
            predicate: #Predicate { $0.ledgerID == id })
        if let existing = try context.fetch(descriptor).first {
            existing.bucketCode = bucket.rawValue
        } else {
            context.insert(SpendingAssignment(ledgerID: id, bucket: bucket))
        }
    }
}
