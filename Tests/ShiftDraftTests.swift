import Foundation
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func workStoreUpgradesFromBuildFiveAndKeepsArchivedEmployersAndShiftHistory() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("work.store")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
    let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 12)))
    let nextDay = try #require(calendar.date(byAdding: .day, value: 1, to: day))
    let nightID: UUID
    let dayID: UUID

    do {
        let schema = Schema(versionedSchema: NummusSchemaV3.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let oldContainer = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(oldContainer)
        var employerDraft = EmployerDraft()
        employerDraft.hourlyRate = "15"
        employerDraft.effectiveDate = try #require(
            calendar.date(byAdding: .day, value: -1, to: day))
        employerDraft.name = "Night"
        try employerDraft.save(in: context, locale: Locale(identifier: "en_IE"), calendar: calendar)
        employerDraft.name = "Day"
        try employerDraft.save(in: context, locale: Locale(identifier: "en_IE"), calendar: calendar)
        let existing = try context.fetch(FetchDescriptor<Employer>())
        nightID = try #require(existing.first { $0.name == "Night" }).id
        dayID = try #require(existing.first { $0.name == "Day" }).id
        try EmployerArchive.setArchived(true, employerID: dayID, in: context)
    }

    do {
        let container = try NummusStore.makeContainer(storeURL: url)
        let context = ModelContext(container)
        let employers = try context.fetch(FetchDescriptor<Employer>())
        let nightEmployer = try #require(employers.first { $0.id == nightID })
        let dayEmployer = try #require(employers.first { $0.id == dayID })
        #expect(try context.fetch(FetchDescriptor<EmployerArchive>()).map(\.employerID) == [dayID])

        var overnight = ShiftDraft(employerID: nightID, day: day, calendar: calendar)
        overnight.startTime = try #require(
            calendar.date(bySettingHour: 22, minute: 0, second: 0, of: day))
        overnight.endTime = try #require(
            calendar.date(bySettingHour: 3, minute: 0, second: 0, of: day))
        overnight.endsNextDay = true
        overnight.breakText = "30"
        try overnight.save(employer: nightEmployer, editing: nil, calendar: calendar, in: context)
        #expect(throws: ShiftDraftError.duplicate) {
            try overnight.save(
                employer: nightEmployer, editing: nil, calendar: calendar,
                allowOverlap: true, in: context)
        }

        var early = ShiftDraft(employerID: dayID, day: nextDay, calendar: calendar)
        early.startTime = try #require(
            calendar.date(bySettingHour: 2, minute: 0, second: 0, of: nextDay))
        #expect(throws: ShiftDraftError.archivedEmployer) {
            try early.save(employer: dayEmployer, editing: nil, calendar: calendar, in: context)
        }
        try EmployerArchive.setArchived(false, employerID: dayID, in: context)
        #expect(throws: ShiftDraftError.overlap([nightID])) {
            try early.save(employer: dayEmployer, editing: nil, calendar: calendar, in: context)
        }
        try early.save(
            employer: dayEmployer, editing: nil, calendar: calendar,
            allowOverlap: true, in: context)

        let shifts = try context.fetch(FetchDescriptor<ShiftRecord>())
        let savedNight = try #require(shifts.first { $0.employerID == nightID })
        let savedDay = try #require(shifts.first { $0.employerID == dayID })
        nightEmployer.appendTerms(
            EmploymentTerms(
                hourlyRate: 20, currency: .gbp, effectiveDate: day,
                timeZoneIdentifier: calendar.timeZone.identifier))
        try context.save()
        early.status = .cancelled
        try early.save(employer: dayEmployer, editing: savedDay, calendar: calendar, in: context)
        overnight.status = .completed
        try overnight.save(
            employer: nightEmployer, editing: savedNight, calendar: calendar, in: context)
        var duplicate = ShiftDraft(shift: savedNight, calendar: calendar, duplicateOn: nextDay)
        #expect(duplicate.status == .scheduled)
        duplicate.breakText = "15"
        try duplicate.save(employer: nightEmployer, editing: nil, calendar: calendar, in: context)
        try EmployerArchive.setArchived(true, employerID: nightID, in: context)
    }

    let reopened = try NummusStore.makeContainer(storeURL: url)
    let context = ModelContext(reopened)
    let shifts = try context.fetch(FetchDescriptor<ShiftRecord>())
    #expect(shifts.count == 3)
    let completed = try #require(shifts.first { $0.status == .completed })
    #expect(completed.timing?.paidMinutes == 270)
    #expect(completed.estimatedGross == Decimal(675) / 10)
    #expect(completed.currencyCode == "EUR")
    let duplicate = try #require(shifts.first { $0.status == .scheduled })
    #expect(duplicate.currencyCode == "GBP")
    #expect(shifts.first { $0.status == .cancelled }?.estimatedGross == nil)
    #expect(try context.fetch(FetchDescriptor<EmployerArchive>()).map(\.employerID) == [nightID])
}
