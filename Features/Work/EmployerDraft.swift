import Foundation
import NummusCore
import SwiftData

struct EmployerDraft {
    var name = ""
    var hourlyRate = ""
    var currency: Currency = .eur
    var effectiveDate = Date.now
    var color: EmployerColor = .forest
    var icon: EmployerIcon = .briefcase

    @MainActor
    func save(in context: ModelContext, locale: Locale, calendar: Calendar)
        throws(EmployerDraftError)
    {
        let trimmedName = try validatedName()
        let terms = try makeTerms(locale: locale, calendar: calendar)
        let employer = Employer(
            name: trimmedName, colorKey: color.rawValue, iconName: icon.rawValue,
            initialTerms: terms)

        context.insert(employer)
        try saveChanges(in: context)
    }

    @MainActor
    func updateProfile(of employer: Employer, in context: ModelContext) throws(EmployerDraftError) {
        let trimmedName = try validatedName()
        employer.updateProfile(name: trimmedName, colorKey: color.rawValue, iconName: icon.rawValue)
        try saveChanges(in: context)
    }

    @MainActor
    func addTerms(
        to employer: Employer, in context: ModelContext, locale: Locale, calendar: Calendar
    )
        throws(EmployerDraftError)
    {
        let newTerms = try makeTerms(locale: locale, calendar: calendar)
        guard
            !employer.terms.contains(where: {
                calendar.isDate($0.effectiveDate, inSameDayAs: newTerms.effectiveDate)
            })
        else {
            throw EmployerDraftError.duplicateEffectiveDate
        }
        employer.appendTerms(newTerms)
        try saveChanges(in: context)
    }

    @MainActor
    private func saveChanges(in context: ModelContext) throws(EmployerDraftError) {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw EmployerDraftError.saveFailed
        }
    }

    private func validatedName() throws(EmployerDraftError) -> String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { throw EmployerDraftError.missingName }
        return trimmedName
    }

    private func makeTerms(locale: Locale, calendar: Calendar) throws(EmployerDraftError)
        -> EmploymentTerms
    {
        let rate = try parseHourlyRate(locale: locale)
        return EmploymentTerms(
            hourlyRate: rate,
            currency: currency,
            effectiveDate: calendar.startOfDay(for: effectiveDate),
            timeZoneIdentifier: calendar.timeZone.identifier)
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
    case duplicateEffectiveDate
    case saveFailed
}
