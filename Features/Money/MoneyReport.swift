import Foundation
import NummusCore

struct MoneyReport {
    enum Kind: String, CaseIterable {
        case income, expense, transferFee
    }

    struct Item: Identifiable {
        let id: UUID
        let date: Date
        let kind: Kind
        let account: String
        let source: String?
        let employer: String?
        let category: String?
        let minorUnits: Int64
    }

    struct Group: Identifiable {
        let label: String
        let amount: Money
        var id: String { label }
    }

    let currency: Currency
    let items: [Item]

    init(
        currency: Currency, window: DateInterval, accountID: UUID?, accounts: [CashAccount],
        entries: [LedgerEntry], employerByID: [UUID: String], matchedEmployerByLedger: [UUID: UUID]
    ) {
        self.currency = currency
        let byID = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        items = entries.compactMap { entry in
            guard entry.reversedAt == nil, entry.day >= window.start, entry.day < window.end,
                accountID == nil || entry.accountID == accountID,
                let account = byID[entry.accountID], account.currency == currency
            else { return nil }

            let kind: Kind
            let amount: Int64
            switch entry.kind {
            case .income:
                kind = .income
                amount = entry.amount
            case .expense:
                kind = .expense
                amount = -entry.amount
            case .transfer where entry.transferFee > 0:
                kind = .transferFee
                amount = -entry.transferFee
            default:
                return nil
            }

            let employerID = matchedEmployerByLedger[entry.id] ?? entry.employerID
            let employer = employerID.flatMap { employerByID[$0] }
            return Item(
                id: entry.id, date: entry.day, kind: kind, account: account.name,
                source: entry.name, employer: employer, category: entry.category, minorUnits: amount
            )
        }
        .sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }

    func total(_ kind: Kind? = nil) throws -> Money {
        try Money.total(
            minorUnits: items.filter { kind == nil || $0.kind == kind }.map(\.minorUnits),
            currency: currency)
    }

    func breakdown(_ kind: Kind, by label: (Item) -> String) throws -> [Group] {
        let groups = Dictionary(grouping: items.filter { $0.kind == kind }, by: label)
        return try groups.map { name, rows in
            let total = try Money.total(minorUnits: rows.map(\.minorUnits), currency: currency)
            return Group(label: name, amount: total)
        }
        .sorted {
            if $0.amount.minorUnits.magnitude == $1.amount.minorUnits.magnitude {
                return $0.label < $1.label
            }
            return $0.amount.minorUnits.magnitude > $1.amount.minorUnits.magnitude
        }
    }

    func csv(portfolio: Portfolio? = nil) -> String {
        let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateSeparator(
            .dash)
        let invariant = Locale(identifier: "en_US_POSIX")
        let rows = items.map { item in
            let amount = Money(minorUnits: item.minorUnits, currency: currency).entryText(
                locale: invariant)
            return [
                item.date.formatted(style), item.kind.rawValue, Self.csvField(item.account),
                currency.rawValue,
                amount, Self.csvField(item.source ?? ""), Self.csvField(item.employer ?? ""),
                Self.csvField(item.category ?? ""),
            ].joined(separator: ",")
        }
        let summaries =
            portfolio.map { portfolio in
                portfolio.rows.map { kind, amount in
                    [
                        portfolio.day.formatted(style), kind,
                        Self.csvField(portfolio.accountName ?? ""),
                        currency.rawValue, amount.entryText(locale: invariant), "", "", "",
                    ].joined(separator: ",")
                }
            } ?? []
        return (["date,type,account,currency,amount,source,employer,category"] + rows + summaries)
            .joined(separator: "\r\n") + "\r\n"
    }

    struct Portfolio {
        let day: Date
        let accountName: String?
        let balances: FundBalances.Snapshot
        let saved: Money

        var rows: [(String, Money)] {
            [
                ("balance_at_close", balances.actual),
                ("reserved_at_close", balances.reserved),
                ("available_at_close", balances.unreserved),
                ("net_fund_contributions", saved),
            ]
        }
    }

    static func csvField(_ value: String) -> String {
        let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first
        let needsProtection = first.map { "=+-@".contains($0) } ?? false
        let text = (needsProtection ? "'" + value : value).replacingOccurrences(
            of: "\"", with: "\"\"")
        return "\"" + text + "\""
    }
}
