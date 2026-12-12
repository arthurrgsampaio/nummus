import Foundation
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func archivedCategorySuggestionsLeaveExistingTransactionsUntouched() throws {
    let schema = Schema(versionedSchema: NummusSchemaV12.self)
    let configuration = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = ModelContext(container)
    let entry = LedgerEntry(
        id: UUID(), kind: .expense, accountID: UUID(), destinationID: nil,
        amount: 100, receivedAmount: nil, transferFee: 0, day: Date(timeIntervalSince1970: 864_000),
        name: nil, category: "Sample Category", note: nil, employerID: nil)
    context.insert(entry)
    try MoneyCategory.set("sample category", kind: .expense, archived: true, in: context)
    try MoneyCategory.set("Sample replacement", kind: .expense, archived: false, in: context)
    try MoneyCategory.set("Sample Category", kind: .income, archived: false, in: context)
    try context.save()
    let preferences = try context.fetch(FetchDescriptor<MoneyCategory>())
    #expect(
        MoneyCategory.names(
            kind: .expense, entries: [entry], preferences: preferences, archived: false) == [
                "Sample replacement"
            ])
    #expect(
        MoneyCategory.names(
            kind: .income, entries: [entry], preferences: preferences, archived: false) == [
                "Sample Category"
            ])
    #expect(entry.category == "Sample Category")
}
