import Foundation
import SwiftData

@Model
final class ShiftPaySource {
    @Attribute(.unique) private(set) var shiftID: UUID
    private(set) var termsID: UUID

    private init(shiftID: UUID, termsID: UUID) {
        self.shiftID = shiftID
        self.termsID = termsID
    }

    @MainActor
    static func apply(_ termsID: UUID?, to shiftID: UUID, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<ShiftPaySource>(
            predicate: #Predicate { $0.shiftID == shiftID })
        if let source = try context.fetch(descriptor).first {
            if let termsID {
                source.termsID = termsID
            } else {
                context.delete(source)
            }
        } else if let termsID {
            context.insert(ShiftPaySource(shiftID: shiftID, termsID: termsID))
        }
    }
}

@Model
final class PayTermsRevision {
    private(set) var termsID: UUID
    private(set) var hourlyRate: Decimal
    private(set) var currencyCode: String
    private(set) var effectiveDate: Date
    private(set) var timeZoneIdentifier: String
    private(set) var deduction: Decimal?
    private(set) var correctedOn: Date
    private(set) var wasUsed: Bool

    init(terms: EmploymentTerms, deduction: Decimal?, wasUsed: Bool) {
        termsID = terms.id
        hourlyRate = terms.hourlyRate
        currencyCode = terms.currencyCode
        effectiveDate = terms.effectiveDate
        timeZoneIdentifier = terms.timeZoneIdentifier
        self.deduction = deduction
        correctedOn = .now
        self.wasUsed = wasUsed
    }
}
