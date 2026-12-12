import Foundation
import NummusCore
import Testing

@Test
func balancesSumExactlyBeforeCheckingTheStoredRange() throws {
    #expect(
        try Money.total(minorUnits: [Int64.max, 10, -11], currency: .eur).minorUnits == Int64.max
            - 1)
    #expect(throws: MoneyError.amountOutOfRange) {
        try Money.total(minorUnits: [Int64.max, 1], currency: .eur)
    }
}

@Test
func convertsExactAmountsUsingCurrencyPrecision() throws {
    let euros = try decimal("12.34")
    let yen = try decimal("12")
    let dinars = try decimal("12.345")
    let expense = try decimal("-12.34")
    #expect(try Money(exactly: euros, currency: .eur).minorUnits == 1_234)
    #expect(try Money(exactly: yen, currency: .jpy).minorUnits == 12)
    #expect(try Money(exactly: dinars, currency: .kwd).minorUnits == 12_345)
    #expect(try Money(exactly: expense, currency: .brl).minorUnits == -1_234)
    #expect(Money(minorUnits: 12_345, currency: .kwd).majorUnits == dinars)
}

@Test
func rejectsUnrepresentableDecimalAmounts() throws {
    let fractional = try decimal("-0.001")
    let fractionalYen = try decimal("1.1")
    let aboveLimit = try decimal("92233720368547758.08")
    #expect(throws: MoneyError.fractionalMinorUnits) {
        try Money(exactly: fractional, currency: .eur)
    }
    #expect(throws: MoneyError.fractionalMinorUnits) {
        try Money(exactly: fractionalYen, currency: .jpy)
    }
    #expect(throws: MoneyError.invalidAmount) {
        try Money(exactly: .nan, currency: .usd)
    }
    #expect(throws: MoneyError.amountOutOfRange) {
        try Money(exactly: aboveLimit, currency: .usd)
    }
}

@Test(arguments: [Int64.min, Int64.max])
func roundTripsTheIntegerBoundaries(_ units: Int64) throws {
    let original = Money(minorUnits: units, currency: .eur)
    #expect(try Money(exactly: original.majorUnits, currency: .eur) == original)
}

@Test
func addsAndSubtractsSignedAmountsExactly() throws {
    let first = Money(minorUnits: 10, currency: .gbp)
    let second = Money(minorUnits: 20, currency: .gbp)
    #expect(try first.adding(second) == Money(minorUnits: 30, currency: .gbp))
    #expect(try first.subtracting(second) == Money(minorUnits: -10, currency: .gbp))
}

@Test
func rejectsMixedCurrencyArithmeticAndIntegerOverflow() {
    let euro = Money(minorUnits: 1, currency: .eur)
    let dollar = Money(minorUnits: 1, currency: .usd)
    let maximum = Money(minorUnits: .max, currency: .eur)
    let minimum = Money(minorUnits: .min, currency: .eur)
    #expect(throws: MoneyError.currencyMismatch) { try euro.adding(dollar) }
    #expect(throws: MoneyError.currencyMismatch) { try euro.subtracting(dollar) }
    #expect(throws: MoneyError.amountOutOfRange) { try maximum.adding(euro) }
    #expect(throws: MoneyError.amountOutOfRange) { try minimum.subtracting(euro) }
}

private func decimal(_ value: String) throws -> Decimal {
    try #require(Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")))
}
