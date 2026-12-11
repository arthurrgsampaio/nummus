import Foundation
import NummusCore
import SwiftData

struct EmployerDraft {
    var name = ""
    var hourlyRate = ""
    var currency: Currency?
    var effectiveDate = Date.now
    var color: EmployerColor = .forest
    var icon: EmployerIcon = .briefcase

    @MainActor
    func save(in context: ModelContext, locale: Locale, calendar: Calendar)
        throws(EmployerDraftError)
    {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw EmployerDraftError.missingName }
        let rate = try parseHourlyRate(locale: locale)
        guard let currency else { throw EmployerDraftError.missingCurrency }

        let terms = EmploymentTerms(
            hourlyRate: rate,
            currency: currency,
            effectiveDate: calendar.startOfDay(for: effectiveDate),
            timeZoneIdentifier: calendar.timeZone.identifier)
        let employer = Employer(
            name: trimmedName, colorKey: color.rawValue, iconName: icon.rawValue,
            initialTerms: terms)

        context.insert(employer)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw EmployerDraftError.saveFailed
        }
    }

    private func parseHourlyRate(locale: Locale) throws(EmployerDraftError) -> Decimal {
        let input = hourlyRate.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = input.components(separatedBy: locale.decimalSeparator ?? ".")
        let digits = parts.joined()
        // Check the whole input before parsing. Decimal can accept a numeric prefix.
        guard parts.count <= 2,
            parts.allSatisfy({ !$0.isEmpty }),
            digits.utf8.count <= 38,
            digits.utf8.allSatisfy({ (48...57).contains($0) }),
            let value = Decimal(
                string: parts.joined(separator: "."), locale: Locale(identifier: "en_US_POSIX"))
        else {
            throw EmployerDraftError.invalidHourlyRate
        }
        return value
    }
}

enum EmployerDraftError: Error, Equatable {
    case missingName
    case invalidHourlyRate
    case missingCurrency
    case saveFailed
}
