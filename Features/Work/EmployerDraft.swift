import Foundation
import NummusCore
import SwiftData

struct EmployerDraft {
    var name = ""
    var hourlyRate = ""
    var deductionPercentage = ""
    var refreshScheduledShifts = false
    var currency: Currency = .eur
    var effectiveDate = Date.now
    var color: AccentColor = .indigo
    var icon: EmployerIcon = .briefcase

    @MainActor
    func save(in context: ModelContext, locale: Locale, calendar: Calendar)
        throws(EmployerDraftError)
    {
        let trimmedName = try validatedName()
        let terms = try makeTerms(locale: locale, calendar: calendar)
        let deduction = try estimatedDeduction(locale: locale)
        let employer = Employer(
            name: trimmedName, colorKey: color.rawValue, iconName: icon.rawValue,
            initialTerms: terms)

        context.insert(employer)
        try saveChanges(in: context, terms: terms, deduction: deduction)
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
        let deduction = try estimatedDeduction(locale: locale)
        guard
            !employer.terms.contains(where: {
                calendar.isDate($0.effectiveDate, inSameDayAs: newTerms.effectiveDate)
            })
        else {
            throw EmployerDraftError.duplicateEffectiveDate
        }
        employer.appendTerms(newTerms)
        try saveChanges(in: context, terms: newTerms, deduction: deduction)
    }

    @MainActor
    func correctTerms(
        _ terms: EmploymentTerms, for employer: Employer, in context: ModelContext,
        locale: Locale, calendar: Calendar
    ) throws(EmployerDraftError) {
        let replacement = try makeTerms(locale: locale, calendar: calendar)
        let deduction = try estimatedDeduction(locale: locale)
        guard
            !employer.terms.contains(where: {
                $0.id != terms.id
                    && calendar.isDate($0.effectiveDate, inSameDayAs: replacement.effectiveDate)
            })
        else { throw EmployerDraftError.duplicateEffectiveDate }

        do {
            let shifts = try Self.shifts(for: employer, in: context)
            let previous = try EstimatedDeduction.find(.terms(terms.id), in: context)?.percentage
            let used = try Self.wasUsed(terms, employer: employer, shifts: shifts, in: context)
            let originallyMatching = Set(
                shifts.filter {
                    employer.termsEffective(at: $0.start)?.id == terms.id
                }.map(\.id))
            if terms.hourlyRate != replacement.hourlyRate
                || terms.currencyCode != replacement.currencyCode
                || terms.effectiveDate != replacement.effectiveDate || previous != deduction
            {
                context.insert(PayTermsRevision(terms: terms, deduction: previous, wasUsed: used))
                terms.applyCorrection(replacement)
                try EstimatedDeduction.apply(deduction, to: .terms(terms.id), in: context)
            }
            if refreshScheduledShifts {
                var refreshed = Set<UUID>()
                for shift in shifts where shift.status == .scheduled {
                    let applicable = employer.termsEffective(at: shift.start)
                    guard originallyMatching.contains(shift.id) || applicable?.id == terms.id else {
                        continue
                    }
                    shift.replacePaySnapshot(with: applicable)
                    try ShiftPaySource.apply(applicable?.id, to: shift.id, in: context)
                    let percentage = try applicable.flatMap {
                        try EstimatedDeduction.find(.terms($0.id), in: context)?.percentage
                    }
                    try EstimatedDeduction.apply(percentage, to: .shift(shift.id), in: context)
                    refreshed.insert(shift.id)
                }
                try PayrollPeriods.refreshOpenForecasts(affectedShifts: refreshed, in: context)
            }
            try context.save()
        } catch {
            context.rollback()
            throw EmployerDraftError.saveFailed
        }
    }

    @MainActor
    static func deleteTerms(
        _ terms: EmploymentTerms, for employer: Employer, in context: ModelContext
    ) throws(EmployerDraftError) {
        guard employer.terms.count > 1 else { throw EmployerDraftError.lastTerms }
        do {
            let shifts = try shifts(for: employer, in: context)
            let id = terms.id
            let revisions = try context.fetch(
                FetchDescriptor<PayTermsRevision>(
                    predicate: #Predicate { $0.termsID == id }))
            guard !revisions.contains(where: \.wasUsed),
                try !wasUsed(terms, employer: employer, shifts: shifts, in: context)
            else { throw EmployerDraftError.usedTerms }

            try EstimatedDeduction.apply(nil, to: .terms(id), in: context)
            for revision in revisions {
                context.delete(revision)
            }
            employer.removeTerms(id: id)
            context.delete(terms)
            try context.save()
        } catch let error as EmployerDraftError {
            throw error
        } catch {
            context.rollback()
            throw EmployerDraftError.saveFailed
        }
    }

    @MainActor
    private static func shifts(for employer: Employer, in context: ModelContext) throws
        -> [ShiftRecord]
    {
        let id = employer.id
        return try context.fetch(
            FetchDescriptor<ShiftRecord>(predicate: #Predicate { $0.employerID == id }))
    }

    @MainActor
    private static func wasUsed(
        _ terms: EmploymentTerms, employer: Employer, shifts: [ShiftRecord],
        in context: ModelContext
    ) throws -> Bool {
        let sources = try context.fetch(FetchDescriptor<ShiftPaySource>())
        if sources.contains(where: { $0.termsID == terms.id }) { return true }
        let knownShifts = Set(sources.map(\.shiftID))
        // Earlier app versions saved the rate and currency but omitted the source ID.
        return shifts.contains { shift in
            !knownShifts.contains(shift.id) && shift.start >= terms.effectiveDate
                && (employer.termsEffective(at: shift.start)?.id == terms.id
                    || (shift.hourlyRate == terms.hourlyRate
                        && shift.currencyCode == terms.currencyCode))
        }
    }

    @MainActor
    private func saveChanges(
        in context: ModelContext, terms: EmploymentTerms? = nil, deduction: Decimal? = nil
    ) throws(EmployerDraftError) {
        do {
            if let terms, let deduction {
                try EstimatedDeduction.apply(deduction, to: .terms(terms.id), in: context)
            }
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
        guard let rate = parseDecimal(hourlyRate, locale: locale) else {
            throw EmployerDraftError.invalidHourlyRate
        }
        return EmploymentTerms(
            hourlyRate: rate,
            currency: currency,
            effectiveDate: calendar.startOfDay(for: effectiveDate),
            timeZoneIdentifier: calendar.timeZone.identifier)
    }

    private func estimatedDeduction(locale: Locale) throws(EmployerDraftError) -> Decimal? {
        guard !deductionPercentage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        guard let percentage = parseDecimal(deductionPercentage, locale: locale), percentage <= 100
        else {
            throw EmployerDraftError.invalidDeduction
        }
        return percentage
    }

    private func parseDecimal(_ text: String, locale: Locale) -> Decimal? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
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
            return nil
        }
        return value
    }
}
enum EmployerDraftError: Error, Equatable {
    case missingName
    case invalidHourlyRate
    case invalidDeduction
    case duplicateEffectiveDate
    case lastTerms
    case usedTerms
    case saveFailed
}
