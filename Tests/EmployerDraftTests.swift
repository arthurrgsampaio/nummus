import Foundation
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func savesEmployerWithExactInitialTermsAndReopensStore() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storeURL = directory.appendingPathComponent("employers.store")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
    let date = try #require(
        calendar.date(from: DateComponents(year: 2026, month: 7, day: 1, hour: 15)))

    do {
        let container = try NummusStore.makeContainer(storeURL: storeURL)
        var draft = EmployerDraft()
        draft.name = "  Example employer  "
        draft.hourlyRate = "14,155"
        draft.currency = .eur
        draft.effectiveDate = date
        draft.color = .blue
        draft.icon = .building
        try draft.save(
            in: ModelContext(container), locale: Locale(identifier: "pt_BR"), calendar: calendar)
    }

    let reopenedContainer = try NummusStore.makeContainer(storeURL: storeURL)
    let context = ModelContext(reopenedContainer)
    let employers = try context.fetch(FetchDescriptor<Employer>())
    #expect(employers.count == 1)
    let employer = try #require(employers.first)
    let terms = try #require(employer.terms.first)
    #expect(employer.terms.count == 1)
    #expect(employer.name == "Example employer")
    #expect(employer.colorKey == EmployerColor.blue.rawValue)
    #expect(employer.iconName == EmployerIcon.building.rawValue)
    #expect(
        terms.hourlyRate == Decimal(string: "14.155", locale: Locale(identifier: "en_US_POSIX")))
    #expect(terms.currencyCode == "EUR")
    #expect(terms.effectiveDate == calendar.startOfDay(for: date))
    #expect(terms.timeZoneIdentifier == calendar.timeZone.identifier)
}

@MainActor
@Test
func rejectsInvalidEmployerInputWithoutWritingRecords() throws {
    let schema = Schema(versionedSchema: NummusSchemaV2.self)
    let configuration = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = ModelContext(container)
    let locale = Locale(identifier: "en_IE")
    let calendar = Calendar(identifier: .gregorian)
    var draft = EmployerDraft()

    #expect(throws: EmployerDraftError.missingName) {
        try draft.save(in: context, locale: locale, calendar: calendar)
    }
    draft.name = "Example employer"
    for input in ["-12", "12oops", "14,155", "12.3.4"] {
        draft.hourlyRate = input
        #expect(throws: EmployerDraftError.invalidHourlyRate) {
            try draft.save(in: context, locale: locale, calendar: calendar)
        }
    }
    draft.hourlyRate = "14.15"
    #expect(throws: EmployerDraftError.missingCurrency) {
        try draft.save(in: context, locale: locale, calendar: calendar)
    }

    let employers = try context.fetch(FetchDescriptor<Employer>())
    let terms = try context.fetch(FetchDescriptor<EmploymentTerms>())
    #expect(employers.isEmpty)
    #expect(terms.isEmpty)
}
