import Foundation
import NummusCore
import Testing

@testable import Nummus

@MainActor
@Test
func convertedBalancesKeepOriginalAmountsAndFlagMissingRates() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let eur = CashAccount(
        name: "Sample A", kind: .bank, opening: Money(minorUnits: 1_000, currency: .eur),
        openingDay: day, colorKey: "forest")
    let gbp = CashAccount(
        name: "Sample B", kind: .bank, opening: Money(minorUnits: 1_000, currency: .gbp),
        openingDay: day, colorKey: "forest")
    let fund = SavingsFund(
        accountID: gbp.id, name: "Sample", target: 5_000,
        deadline: nil, colorKey: "forest", iconName: "folder")
    let reserve = FundMovement(id: UUID(), fundID: fund.id, minorUnits: 200, day: day, note: nil)
    let balances = FundBalances(
        accounts: [eur, gbp], entries: [], funds: [fund], movements: [reserve])
    let missing = try ConvertedBalances(balances: balances, reporting: .eur, quotes: [])
    #expect(missing.actual.minorUnits == 1_000)
    #expect(missing.missing == [.gbp])
    let reference = ExchangeQuote(
        source: .gbp, reporting: .eur, rate: Decimal(string: "1.1")!,
        quotedAt: day, fetchedAt: day, manual: false)
    let manual = ExchangeQuote(
        source: .gbp, reporting: .eur, rate: Decimal(string: "1.2")!,
        quotedAt: day, fetchedAt: day, manual: true)
    let converted = try ConvertedBalances(
        balances: balances, reporting: .eur, quotes: [reference, manual])
    #expect(converted.actual.minorUnits == 2_200)
    #expect(converted.reserved.minorUnits == 240)
    #expect(converted.free.minorUnits == 1_960)
    #expect(try balances.totals(for: .gbp).actual.minorUnits == 1_000)
    let url = try #require(ExchangeRates.requestURL(reporting: .eur, sources: [.eur, .gbp]))
    let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    #expect(
        query == [
            URLQueryItem(name: "base", value: "EUR"), URLQueryItem(name: "quotes", value: "GBP"),
        ])
}
