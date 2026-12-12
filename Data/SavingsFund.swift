import Foundation
import NummusCore
import SwiftData

@Model
final class SavingsFund {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var accountID: UUID
    private(set) var name: String
    private(set) var target: Int64
    private(set) var deadline: Date?
    private(set) var colorKey: String
    private(set) var iconName: String

    init(
        accountID: UUID, name: String, target: Int64, deadline: Date?, colorKey: String,
        iconName: String
    ) {
        id = UUID()
        self.accountID = accountID
        self.name = name
        self.target = target
        self.deadline = deadline
        self.colorKey = colorKey
        self.iconName = iconName
    }

    func update(name: String, target: Int64, deadline: Date?, colorKey: String, iconName: String) {
        self.name = name
        self.target = target
        self.deadline = deadline
        self.colorKey = colorKey
        self.iconName = iconName
    }

    func reserved(currency: Currency, movements: [FundMovement]) throws -> Money {
        try Money.total(
            minorUnits: movements.filter { $0.fundID == id }.map(\.minorUnits), currency: currency)
    }
}

@Model
final class FundMovement {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var fundID: UUID
    private(set) var minorUnits: Int64
    private(set) var day: Date
    private(set) var createdAt: Date
    private(set) var note: String?

    init(id: UUID, fundID: UUID, minorUnits: Int64, day: Date, note: String?) {
        self.id = id
        self.fundID = fundID
        self.minorUnits = minorUnits
        self.day = day
        createdAt = .now
        self.note = note
    }
}
