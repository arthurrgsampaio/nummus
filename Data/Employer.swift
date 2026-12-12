import Foundation
import NummusCore
import SwiftData

@Model
final class Employer {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var name: String
    private(set) var colorKey: String
    private(set) var iconName: String
    @Relationship(deleteRule: .cascade) private(set) var terms: [EmploymentTerms]

    init(name: String, colorKey: String, iconName: String, initialTerms: EmploymentTerms) {
        id = UUID()
        self.name = name
        self.colorKey = colorKey
        self.iconName = iconName
        terms = [initialTerms]
    }

    var termsByNewestDate: [EmploymentTerms] {
        terms.sorted { $0.effectiveDate > $1.effectiveDate }
    }

    func termsEffective(at date: Date) -> EmploymentTerms? {
        termsByNewestDate.first { $0.effectiveDate <= date }
    }

    func nextTerms(after date: Date) -> EmploymentTerms? {
        termsByNewestDate.last { $0.effectiveDate > date }
    }

    func updateProfile(name: String, colorKey: String, iconName: String) {
        self.name = name
        self.colorKey = colorKey
        self.iconName = iconName
    }

    func appendTerms(_ newTerms: EmploymentTerms) {
        terms.append(newTerms)
    }

    func removeTerms(id: UUID) {
        terms.removeAll { $0.id == id }
    }
}

@Model
final class EmploymentTerms {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var hourlyRate: Decimal
    private(set) var currencyCode: String
    private(set) var effectiveDate: Date
    private(set) var timeZoneIdentifier: String

    init(hourlyRate: Decimal, currency: Currency, effectiveDate: Date, timeZoneIdentifier: String) {
        id = UUID()
        self.hourlyRate = hourlyRate
        currencyCode = currency.rawValue
        self.effectiveDate = effectiveDate
        self.timeZoneIdentifier = timeZoneIdentifier
    }

    func applyCorrection(_ replacement: EmploymentTerms) {
        hourlyRate = replacement.hourlyRate
        currencyCode = replacement.currencyCode
        effectiveDate = replacement.effectiveDate
        timeZoneIdentifier = replacement.timeZoneIdentifier
    }
}
