import Foundation
import NummusCore
import SwiftData

enum AccountKind: String, CaseIterable {
    case bank, cash, other
}

@Model
final class CashAccount {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var name: String
    private(set) var kindCode: String
    private(set) var currencyCode: String
    private(set) var openingMinorUnits: Int64
    private(set) var openingDay: Date
    private(set) var colorKey: String
    private(set) var iconName: String

    init(
        name: String, kind: AccountKind, opening: Money, openingDay: Date,
        colorKey: String, iconName: String
    ) {
        id = UUID()
        self.name = name
        kindCode = kind.rawValue
        currencyCode = opening.currency.rawValue
        openingMinorUnits = opening.minorUnits
        self.openingDay = openingDay
        self.colorKey = colorKey
        self.iconName = iconName
    }

    var currency: Currency? {
        Currency(rawValue: currencyCode)
    }

    var kind: AccountKind {
        AccountKind(rawValue: kindCode) ?? .other
    }

    func updateProfile(name: String, kind: AccountKind, colorKey: String, iconName: String) {
        self.name = name
        kindCode = kind.rawValue
        self.colorKey = colorKey
        self.iconName = iconName
    }

    func balance(entries: [LedgerEntry]) throws -> Money {
        guard let currency else { throw MoneyError.currencyMismatch }
        let amounts =
            entries
            .filter { $0.reversedAt == nil && $0.day >= openingDay }
            .compactMap { $0.movement(in: id) }
        return try Money.total(minorUnits: [openingMinorUnits] + amounts, currency: currency)
    }
}
