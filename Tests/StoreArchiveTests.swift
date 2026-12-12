import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func restoreValidatesAnArchiveAndKeepsThePreviousStoreRecoverable() throws {
    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: folder) }
    let source = folder.appendingPathComponent("source.store")
    let live = folder.appendingPathComponent("live.store")
    let day = Date(timeIntervalSince1970: 864_000)

    func populate(_ url: URL, name: String) throws {
        let container = try NummusStore.makeContainer(storeURL: url)
        let context = ModelContext(container)
        let employer = Employer(
            name: name, colorKey: "forest", iconName: "briefcase",
            initialTerms:
                EmploymentTerms(
                    hourlyRate: 12, currency: .eur, effectiveDate: day, timeZoneIdentifier: "GMT"))
        context.insert(employer)
        try context.save()
    }

    try populate(source, name: "Synthetic backup")
    try populate(live, name: "Synthetic previous")
    let archive = try StoreRecovery.export(source)
    let preview = try StoreRecovery.preview(archive.encoded())
    #expect(preview.employers == 1)
    #expect(preview.transactions == 0)
    #expect(throws: ArchiveIssue.corrupt) {
        try StoreRecovery.preview(StoreArchive(database: Data([1, 2, 3])).encoded())
    }

    let recovery = StoreRecovery(folder: folder.appendingPathComponent("recovery"))
    try recovery.stage(preview.archive)
    #expect(try recovery.apply(to: live) == .restored)
    #expect(try recovery.apply(to: live) == nil)
    do {
        let restored = try NummusStore.makeContainer(storeURL: live)
        let context = ModelContext(restored)
        #expect(try context.fetch(FetchDescriptor<Employer>()).first?.name == "Synthetic backup")
    }

    let previous = try StoreRecovery.preview(Data(contentsOf: recovery.previous))
    try recovery.stage(previous.archive)
    #expect(try recovery.apply(to: live) == .restored)
    let reopened = try NummusStore.makeContainer(storeURL: live)
    let final = ModelContext(reopened)
    #expect(try final.fetch(FetchDescriptor<Employer>()).first?.name == "Synthetic previous")
}
