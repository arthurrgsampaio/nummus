import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func buildSixShiftsSurviveAndPaidBreaksPersistAcrossMultidayEdits() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("breaks.store")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
    let start = try #require(
        calendar.date(from: DateComponents(year: 2026, month: 8, day: 12, hour: 9)))
    let end = try #require(calendar.date(byAdding: .day, value: 2, to: start))
    let originalShiftID: UUID

    do {
        let schema = Schema(versionedSchema: NummusSchemaV4.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let oldContainer = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(oldContainer)
        let terms = EmploymentTerms(
            hourlyRate: 15, currency: .eur, effectiveDate: start,
            timeZoneIdentifier: calendar.timeZone.identifier)
        let employer = Employer(
            name: "Sample", colorKey: "forest", iconName: "briefcase", initialTerms: terms)
        let shift = ShiftRecord(
            employerID: employer.id,
            timing: try ShiftTiming(
                start: start, end: start.addingTimeInterval(3600), unpaidBreakMinutes: 15),
            timeZoneIdentifier: calendar.timeZone.identifier, status: .completed, terms: terms)
        originalShiftID = shift.id
        context.insert(employer)
        context.insert(shift)
        try context.save()
    }

    do {
        let container = try NummusStore.makeContainer(storeURL: url)
        let context = ModelContext(container)
        let original = try #require(context.fetch(FetchDescriptor<ShiftRecord>()).first)
        #expect(original.id == originalShiftID)
        #expect(original.unpaidBreakMinutes == 15)
        let employer = try #require(context.fetch(FetchDescriptor<Employer>()).first)
        let rule = try #require(BreakRule(minimumShiftMinutes: 360, breakMinutes: 30, isPaid: true))
        let storedRule = EmployerBreakRule(employerID: employer.id, rule: rule)
        context.insert(storedRule)
        try context.save()

        var multiday = ShiftDraft(employerID: employer.id, day: start, calendar: calendar)
        multiday.start = start.addingTimeInterval(7200)
        multiday.end = end
        let resolved = try multiday.resolve(in: calendar, rules: [rule])
        #expect(resolved.timing.durationMinutes == 2760)
        #expect(resolved.paidBreakMinutes == 30)
        #expect(resolved.timing.paidMinutes == 2760)
        try multiday.save(
            employer: employer, editing: nil, calendar: calendar, rules: [rule], in: context)

        storedRule.update(
            try #require(BreakRule(minimumShiftMinutes: 360, breakMinutes: 45, isPaid: false)))
        try context.save()
    }

    let reopened = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(reopened)
    let paidBreak = try #require(context.fetch(FetchDescriptor<ShiftPaidBreak>()).first)
    let saved = try #require(
        context.fetch(FetchDescriptor<ShiftRecord>()).first { $0.id == paidBreak.shiftID })
    #expect(paidBreak.minutes == 30)
    #expect(saved.unpaidBreakMinutes == 0)
    #expect(saved.end == end)
    let employer = try #require(context.fetch(FetchDescriptor<Employer>()).first)
    let changedRule = try #require(context.fetch(FetchDescriptor<EmployerBreakRule>()).first?.rule)
    var edit = ShiftDraft(
        shift: saved, calendar: calendar, duplicate: false, paidBreakMinutes: paidBreak.minutes)
    let preserved = try edit.resolve(in: calendar, rules: [changedRule])
    #expect(preserved.paidBreakMinutes == 30)

    edit.breakMode = .automatic
    try edit.save(
        employer: employer, editing: saved, calendar: calendar, rules: [changedRule], in: context)
    #expect(saved.unpaidBreakMinutes == 45)
    #expect(try context.fetch(FetchDescriptor<ShiftPaidBreak>()).isEmpty)
}
