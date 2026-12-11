import Foundation
import SwiftData

@Model
final class EstimatedDeduction {
    @Attribute(.unique) private(set) var key: String
    private(set) var percentage: Decimal

    enum Owner {
        case terms(UUID)
        case shift(UUID)

        var key: String {
            switch self {
            case .terms(let id): "terms:\(id.uuidString)"
            case .shift(let id): "shift:\(id.uuidString)"
            }
        }
    }

    private init(key: String, percentage: Decimal) {
        self.key = key
        self.percentage = percentage
    }

    @MainActor
    static func find(_ owner: Owner, in context: ModelContext) throws -> EstimatedDeduction? {
        let key = owner.key
        let descriptor = FetchDescriptor<EstimatedDeduction>(
            predicate: #Predicate { $0.key == key })
        return try context.fetch(descriptor).first
    }

    @MainActor
    static func apply(_ percentage: Decimal?, to owner: Owner, in context: ModelContext) throws {
        if let existing = try find(owner, in: context) {
            if let percentage {
                existing.percentage = percentage
            } else {
                context.delete(existing)
            }
        } else if let percentage {
            context.insert(EstimatedDeduction(key: owner.key, percentage: percentage))
        }
    }
}
