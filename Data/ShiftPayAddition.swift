import Foundation
import NummusCore
import SwiftData

@Model
final class ShiftPayAddition {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var shiftID: UUID
    private(set) var currencyCode: String
    private(set) var title: String
    private(set) var gross: Int64

    init(shiftID: UUID, amount: Money, title: String) {
        id = UUID()
        self.shiftID = shiftID
        currencyCode = amount.currency.rawValue
        self.title = title
        gross = amount.minorUnits
    }

    static func rateAmount(rate: Money, for minutes: Int) throws -> Money {
        guard minutes > 0 else { throw LedgerIssue.invalidAmount }
        var gross = rate.majorUnits * Decimal(minutes) / 60
        var rounded = Decimal()
        NSDecimalRound(&rounded, &gross, rate.currency.minorUnitDigits, .plain)
        return try Money(exactly: rounded, currency: rate.currency)
    }

    @MainActor
    static func entries(for shiftID: UUID, in context: ModelContext) throws -> [ShiftPayAddition] {
        let query = FetchDescriptor<ShiftPayAddition>(
            predicate: #Predicate { $0.shiftID == shiftID })
        return try context.fetch(query)
    }
}
