import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func updatesBuildNineStoreAndDeletesOnlyTheChosenShiftAndItsSnapshots() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("net.store")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
    let locale = Locale(identifier: "en_IE")
    let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 12)))
    let nextDay = try #require(calendar.date(byAdding: .day, value: 1, to: day))
    let finalDay = try #require(calendar.date(byAdding: .day, value: 2, to: day))
    let removedShiftID: UUID

    do {
        let schema = Schema(versionedSchema: NummusSchemaV5.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let oldContainer = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(oldContainer)
        let terms = EmploymentTerms(
            hourlyRate: 14, currency: .eur, effectiveDate: day,
            timeZoneIdentifier: calendar.timeZone.identifier)
        let employer = Employer(
            name: "Original", colorKey: "forest", iconName: "briefcase", initialTerms: terms)
        let start = day.addingTimeInterval(9 * 3600)
        let oldShift = ShiftRecord(
            employerID: employer.id,
            timing: try ShiftTiming(
                start: start, end: start.addingTimeInterval(8 * 3600), unpaidBreakMinutes: 45),
            timeZoneIdentifier: calendar.timeZone.identifier, status: .completed, terms: terms)
        context.insert(employer)
        context.insert(oldShift)
        try context.save()
    }

    do {
        let container = try NummusStore.makeContainer(storeURL: url)
        let context = ModelContext(container)
        let original = try #require(context.fetch(FetchDescriptor<ShiftRecord>()).first)
        #expect(original.unpaidBreakMinutes == 45)
        #expect(try EstimatedDeduction.find(.shift(original.id), in: context) == nil)
        let employer = try #require(context.fetch(FetchDescriptor<Employer>()).first)

        var terms = EmployerDraft()
        terms.hourlyRate = "16"
        terms.effectiveDate = nextDay
        terms.deductionPercentage = "20"
        try terms.addTerms(to: employer, in: context, locale: locale, calendar: calendar)

        var shift = ShiftDraft(employerID: employer.id, day: finalDay, calendar: calendar)
        shift.breakMode = .paid
        shift.breakText = "30"
        let shiftStart = try shift.save(
            employer: employer, editing: nil, calendar: calendar, in: context)
        let saved = try #require(
            context.fetch(FetchDescriptor<ShiftRecord>()).first { $0.start == shiftStart })
        removedShiftID = saved.id
        #expect(try EstimatedDeduction.find(.shift(saved.id), in: context)?.percentage == 20)

        terms.effectiveDate = finalDay
        terms.deductionPercentage = "30"
        try terms.addTerms(to: employer, in: context, locale: locale, calendar: calendar)
        shift.status = .completed
        try shift.save(employer: employer, editing: saved, calendar: calendar, in: context)
        #expect(try EstimatedDeduction.find(.shift(saved.id), in: context)?.percentage == 20)
        try saved.delete(in: context)
    }

    let reopened = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(reopened)
    let shifts = try context.fetch(FetchDescriptor<ShiftRecord>())
    #expect(shifts.count == 1)
    let surviving = try #require(shifts.first)
    #expect(surviving.start < nextDay)
    #expect(try context.fetch(FetchDescriptor<ShiftPaidBreak>()).isEmpty)
    #expect(try EstimatedDeduction.find(.shift(removedShiftID), in: context) == nil)
    #expect(try context.fetch(FetchDescriptor<EstimatedDeduction>()).count == 2)
}
