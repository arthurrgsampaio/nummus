import Foundation
import NummusCore
import SwiftData

enum AccountKind: String, CaseIterable {
    case bank, cash, other

    var iconName: String {
        switch self {
        case .bank: "building.columns"
        case .cash: "banknote"
        case .other: "wallet.bifold"
        }
    }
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
    // Kept in the store schema for accounts created before icons followed the account type.
    private var iconName: String

    init(
        name: String, kind: AccountKind, opening: Money, openingDay: Date,
        colorKey: String
    ) {
        id = UUID()
        self.name = name
        kindCode = kind.rawValue
        currencyCode = opening.currency.rawValue
        openingMinorUnits = opening.minorUnits
        self.openingDay = openingDay
        self.colorKey = colorKey
        iconName = kind.iconName
    }

    var currency: Currency? {
        Currency(rawValue: currencyCode)
    }

    var kind: AccountKind {
        AccountKind(rawValue: kindCode) ?? .other
    }

    func updateProfile(name: String, kind: AccountKind, colorKey: String) {
        self.name = name
        kindCode = kind.rawValue
        self.colorKey = colorKey
        iconName = kind.iconName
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
