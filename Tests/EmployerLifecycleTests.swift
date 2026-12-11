import Foundation
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func migratesExistingEmployersThenEditsArchivesAndRestoresWithoutLosingTerms() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storeURL = directory.appendingPathComponent("employers.store")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
    let initialDate = try #require(
        calendar.date(from: DateComponents(year: 2026, month: 7, day: 1)))
    let raiseDate = try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 1)))
    let employerID: UUID

    do {
        let schema = Schema(versionedSchema: NummusSchemaV2.self)
        let configuration = ModelConfiguration(
            schema: schema, url: storeURL, cloudKitDatabase: .none)
        let oldContainer = try ModelContainer(for: schema, configurations: [configuration])
        let oldContext = ModelContext(oldContainer)
        let initialTerms = EmploymentTerms(
            hourlyRate: 14, currency: .gbp, effectiveDate: initialDate,
            timeZoneIdentifier: calendar.timeZone.identifier)
        let original = Employer(
            name: "Original", colorKey: "forest", iconName: "briefcase", initialTerms: initialTerms)
        employerID = original.id
        oldContext.insert(original)
        try oldContext.save()
        #expect(try InfrastructureCounter.increment(in: oldContext) == 1)
    }

    do {
        let container = try NummusStore.makeContainer(storeURL: storeURL)
        let context = ModelContext(container)
        let employer = try #require(try context.fetch(FetchDescriptor<Employer>()).first)
        #expect(employer.id == employerID)
        #expect(try context.fetch(FetchDescriptor<EmployerArchive>()).isEmpty)
        #expect(try InfrastructureCounter.read(in: context) == 1)

        var draft = EmployerDraft()
        draft.name = "Renamed"
        draft.color = .blue
        draft.icon = .building
        try draft.updateProfile(of: employer, in: context)
        draft.hourlyRate = "16.25"
        draft.effectiveDate = raiseDate
        try draft.addTerms(
            to: employer, in: context, locale: Locale(identifier: "en_IE"), calendar: calendar)
        #expect(throws: EmployerDraftError.duplicateEffectiveDate) {
            try draft.addTerms(
                to: employer, in: context, locale: Locale(identifier: "en_IE"), calendar: calendar)
        }
        try EmployerArchive.setArchived(true, employerID: employerID, in: context, at: raiseDate)
    }

    let reopened = try NummusStore.makeContainer(storeURL: storeURL)
    let context = ModelContext(reopened)
    let employer = try #require(try context.fetch(FetchDescriptor<Employer>()).first)
    #expect(employer.name == "Renamed")
    #expect(employer.colorKey == "blue")
    #expect(employer.iconName == "building.2")
    let archived = try #require(try context.fetch(FetchDescriptor<EmployerArchive>()).first)
    #expect(archived.employerID == employerID)
    #expect(archived.archivedAt == raiseDate)
    #expect(employer.termsByNewestDate.map(\.currencyCode) == ["EUR", "GBP"])
    #expect(employer.termsByNewestDate.map(\.effectiveDate) == [raiseDate, initialDate])
    let originalTerms = try #require(employer.termsByNewestDate.last)
    #expect(originalTerms.hourlyRate == 14)
    #expect(originalTerms.timeZoneIdentifier == calendar.timeZone.identifier)
    try EmployerArchive.setArchived(false, employerID: employerID, in: context)
    #expect(try context.fetch(FetchDescriptor<EmployerArchive>()).isEmpty)
    #expect(employer.terms.count == 2)
}
