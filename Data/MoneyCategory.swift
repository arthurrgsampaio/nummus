import Foundation
import SwiftData

@Model
final class MoneyCategory {
    @Attribute(.unique) private(set) var key: String
    private(set) var kindCode: String
    private(set) var name: String
    private(set) var archived: Bool

    private init(name: String, kind: LedgerKind, archived: Bool) {
        key = Self.identity(name, kind: kind)
        kindCode = kind.rawValue
        self.name = name
        self.archived = archived
    }

    static func identity(_ name: String, kind: LedgerKind) -> String {
        let normalized = name.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "en_US_POSIX"))
        return "\(kind.rawValue):\(normalized)"
    }

    @MainActor
    static func set(_ name: String, kind: LedgerKind, archived: Bool, in context: ModelContext)
        throws
    {
        let key = identity(name, kind: kind)
        let query = FetchDescriptor<MoneyCategory>(predicate: #Predicate { $0.key == key })
        if let item = try context.fetch(query).first {
            item.name = name
            item.archived = archived
        } else {
            context.insert(MoneyCategory(name: name, kind: kind, archived: archived))
        }
    }

    static func names(
        kind: LedgerKind, entries: [LedgerEntry], preferences: [MoneyCategory], archived: Bool
    ) -> [String] {
        let matching = preferences.filter { $0.kindCode == kind.rawValue }
        let hidden = Set(matching.filter(\.archived).map(\.key))
        let custom = matching.filter { $0.archived == archived }.map(\.name)
        guard !archived else { return custom.sorted() }
        let recent = entries.filter { $0.kind == kind && $0.reversedAt == nil }
            .sorted { $0.createdAt > $1.createdAt }.compactMap(\.category)
        var seen = hidden
        return (custom.sorted() + recent).filter { seen.insert(identity($0, kind: kind)).inserted }
    }
}
