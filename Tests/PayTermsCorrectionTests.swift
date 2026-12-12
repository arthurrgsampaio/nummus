import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func termsCorrectionCanRefreshScheduledShiftsAndProtectsCompletedHistory() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let container = try NummusStore.makeContainer(
        storeURL: directory.appendingPathComponent("terms.store"))
    let context = ModelContext(container)
    let calendar = LedgerDates.calendar
    let day = Date(timeIntervalSince1970: 86_400)
    let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: day))
    let locale = Locale(identifier: "en_IE")
    var draft = EmployerDraft()
    draft.name = "Sample"
    draft.hourlyRate = "15"
    draft.deductionPercentage = "20"
    draft.effectiveDate = day
    try draft.save(in: context, locale: locale, calendar: calendar)

    let employer = try #require(context.fetch(FetchDescriptor<Employer>()).first)
    let original = try #require(employer.terms.first)
    #expect(throws: EmployerDraftError.lastTerms) {
        try EmployerDraft.deleteTerms(original, for: employer, in: context)
    }

    var completed = ShiftDraft(employerID: employer.id, day: day, calendar: calendar)
    completed.status = .completed
    try completed.save(employer: employer, editing: nil, calendar: calendar, in: context)
    let scheduled = ShiftDraft(employerID: employer.id, day: tomorrow, calendar: calendar)
    try scheduled.save(employer: employer, editing: nil, calendar: calendar, in: context)

    draft.hourlyRate = "17"
    draft.deductionPercentage = "25"
    draft.refreshScheduledShifts = true
    try draft.correctTerms(original, for: employer, in: context, locale: locale, calendar: calendar)

    let shifts = try context.fetch(FetchDescriptor<ShiftRecord>())
    let old = try #require(shifts.first { $0.status == .completed })
    let planned = try #require(shifts.first { $0.status == .scheduled })
    #expect(old.hourlyRate == 15)
    #expect(try EstimatedDeduction.find(.shift(old.id), in: context)?.percentage == 20)
    #expect(planned.hourlyRate == 17)
    #expect(try EstimatedDeduction.find(.shift(planned.id), in: context)?.percentage == 25)
    let revision = try #require(context.fetch(FetchDescriptor<PayTermsRevision>()).first)
    #expect(revision.hourlyRate == 15)
    #expect(revision.deduction == 20)

    draft.effectiveDate = try #require(calendar.date(byAdding: .day, value: 7, to: day))
    try draft.addTerms(to: employer, in: context, locale: locale, calendar: calendar)
    let unused = try #require(employer.terms.first { $0.id != original.id })
    let unusedID = unused.id
    #expect(throws: EmployerDraftError.usedTerms) {
        try EmployerDraft.deleteTerms(original, for: employer, in: context)
    }
    try EmployerDraft.deleteTerms(unused, for: employer, in: context)
    #expect(employer.terms.map(\.id) == [original.id])
    #expect(try EstimatedDeduction.find(.terms(unusedID), in: context) == nil)
}
