import Foundation
import NummusCore
import SwiftData

@MainActor
enum ExchangeRates {
    static let onlineKey = "updatesReferenceExchangeRates"
    private static let refreshInterval: TimeInterval = 86_400
    private static var lastAttempts: [Currency: Date] = [:]
    private static var refreshing: Set<Currency> = []

    struct ReferenceRate: Decodable, Sendable {
        let date: String
        let base: String
        let quote: String
        let rate: Decimal
    }

    static func requestURL(reporting: Currency, sources: Set<Currency>) -> URL? {
        let codes = sources.subtracting([reporting]).map(\.rawValue).sorted()
        guard !codes.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.frankfurter.dev"
        components.path = "/v2/rates"
        components.queryItems = [
            URLQueryItem(name: "base", value: reporting.rawValue),
            URLQueryItem(name: "quotes", value: codes.joined(separator: ",")),
        ]
        return components.url
    }

    static func refresh(reporting: Currency, force: Bool = false, in context: ModelContext)
        async throws
    {
        let now = Date.now
        guard !refreshing.contains(reporting),
            force || (lastAttempts[reporting].map { now.timeIntervalSince($0) >= 300 } ?? true)
        else { return }
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        let available = Set(accounts.compactMap(\.currency)).subtracting([reporting])
        let quotes = try context.fetch(FetchDescriptor<ExchangeQuote>())
        let sources = available.filter { source in
            if force { return true }
            guard let quote = select(source: source, reporting: reporting, from: quotes) else {
                return true
            }
            return !quote.isManual && now.timeIntervalSince(quote.fetchedAt) >= refreshInterval
        }
        guard let url = requestURL(reporting: reporting, sources: sources) else { return }
        refreshing.insert(reporting)
        lastAttempts[reporting] = now
        defer { refreshing.remove(reporting) }
        let request = URLRequest(
            url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw ExchangeRateIssue.unavailable
        }
        let rates = try JSONDecoder().decode([ReferenceRate].self, from: data)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]
        iso.timeZone = .gmt
        var fetched = false
        for row in rates
        where row.base.uppercased() == reporting.rawValue && row.rate > 0 && !row.rate.isNaN {
            guard let source = Currency(rawValue: row.quote.uppercased()), sources.contains(source),
                let day = iso.date(from: row.date)
            else { continue }
            let rate = 1 / row.rate
            guard rate > 0, !rate.isNaN else { continue }
            try store(
                source: source, reporting: reporting, rate: rate, date: day, now: now,
                manual: false, in: context)
            fetched = true
        }
        guard fetched else { throw ExchangeRateIssue.unavailable }
        try LedgerDraft.commit(in: context)
    }

    static func store(
        source: Currency, reporting: Currency, rate: Decimal, date: Date, now: Date, manual: Bool,
        in context: ModelContext
    ) throws {
        guard source != reporting, rate > 0, !rate.isNaN else {
            throw ExchangeRateIssue.invalidRate
        }
        let key = ExchangeQuote.identity(source: source, reporting: reporting, manual: manual)
        let query = FetchDescriptor<ExchangeQuote>(predicate: #Predicate { $0.key == key })
        if let prior = try context.fetch(query).first {
            if manual || date >= prior.quotedAt {
                prior.update(rate: rate, quotedAt: date, fetchedAt: now)
            }
        } else {
            context.insert(
                ExchangeQuote(
                    source: source, reporting: reporting, rate: rate,
                    quotedAt: date, fetchedAt: now, manual: manual))
        }
    }

    nonisolated static func select(
        source: Currency, reporting: Currency, from quotes: [ExchangeQuote]
    ) -> ExchangeQuote? {
        let matching = quotes.filter {
            $0.sourceCode == source.rawValue && $0.reportingCode == reporting.rawValue
        }
        return matching.first { $0.isManual } ?? matching.first
    }
}

enum ExchangeRateIssue: Error { case unavailable, invalidRate }

struct ConvertedBalances {
    let actual: Money
    let reserved: Money
    let free: Money
    let usedQuotes: [ExchangeQuote]
    let missing: [Currency]

    init(balances: FundBalances, reporting: Currency, quotes: [ExchangeQuote]) throws {
        let codeSet = Set(balances.accounts.compactMap(\.currency)).sorted {
            $0.rawValue < $1.rawValue
        }
        var actual: Decimal = 0
        var reserved: Decimal = 0
        var missing: [Currency] = []
        var used: [ExchangeQuote] = []
        for source in codeSet {
            let quote = ExchangeRates.select(source: source, reporting: reporting, from: quotes)
            guard let rate = source == reporting ? Decimal(1) : quote?.rate else {
                missing.append(source)
                continue
            }
            if let quote { used.append(quote) }
            let snapshot = try balances.totals(for: source)
            actual += snapshot.actual.majorUnits * rate
            reserved += snapshot.reserved.majorUnits * rate
        }
        self.actual = try Self.amount(actual, reporting: reporting)
        self.reserved = try Self.amount(reserved, reporting: reporting)
        free = try self.actual.subtracting(self.reserved)
        usedQuotes = used
        self.missing = missing
    }

    private static func amount(_ value: Decimal, reporting: Currency) throws -> Money {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, reporting.minorUnitDigits, .plain)
        return try Money(exactly: output, currency: reporting)
    }
}
