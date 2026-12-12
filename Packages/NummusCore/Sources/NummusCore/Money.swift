import Foundation

/// A signed amount stored exactly in the currency's smallest standard unit.
public struct Money: Equatable, Sendable {
    public let minorUnits: Int64
    public let currency: Currency

    public init(minorUnits: Int64, currency: Currency) {
        self.minorUnits = minorUnits
        self.currency = currency
    }

    /// Converts a decimal amount only when it fits exactly in the currency's minor units.
    public init(exactly majorUnits: Decimal, currency: Currency) throws {
        guard !majorUnits.isNaN else {
            throw MoneyError.invalidAmount
        }

        var amount = majorUnits
        var scaled = Decimal()
        let scalingResult = NSDecimalMultiplyByPowerOf10(
            &scaled, &amount, Int16(currency.minorUnitDigits), .plain)
        guard scalingResult == .noError else {
            throw MoneyError.amountOutOfRange
        }

        var integral = Decimal()
        NSDecimalRound(&integral, &scaled, 0, .down)
        guard integral == scaled else {
            throw MoneyError.fractionalMinorUnits
        }

        // Parse the integral decimal directly to avoid a binary floating-point conversion.
        let wholeUnits = NSDecimalString(&integral, Locale(identifier: "en_US_POSIX"))
        guard let minorUnits = Int64(wholeUnits) else {
            throw MoneyError.amountOutOfRange
        }
        self.init(minorUnits: minorUnits, currency: currency)
    }

    public var majorUnits: Decimal {
        let scale = Decimal(sign: .plus, exponent: currency.minorUnitDigits, significand: 1)
        return Decimal(minorUnits) / scale
    }

    public func adding(_ other: Money) throws -> Money {
        guard currency == other.currency else {
            throw MoneyError.currencyMismatch
        }
        let (result, overflow) = minorUnits.addingReportingOverflow(other.minorUnits)
        guard !overflow else {
            throw MoneyError.amountOutOfRange
        }
        return Money(minorUnits: result, currency: currency)
    }

    public func subtracting(_ other: Money) throws -> Money {
        guard currency == other.currency else {
            throw MoneyError.currencyMismatch
        }
        let (result, overflow) = minorUnits.subtractingReportingOverflow(other.minorUnits)
        guard !overflow else {
            throw MoneyError.amountOutOfRange
        }
        return Money(minorUnits: result, currency: currency)
    }

    public static func total(minorUnits amounts: some Sequence<Int64>, currency: Currency) throws
        -> Money
    {
        // Accumulate exactly without overflowing Int64 before offsetting movements are applied.
        var total = amounts.reduce(Decimal.zero) { $0 + Decimal($1) }
        let text = NSDecimalString(&total, Locale(identifier: "en_US_POSIX"))
        guard let minorUnits = Int64(text) else { throw MoneyError.amountOutOfRange }
        return Money(minorUnits: minorUnits, currency: currency)
    }
}

public enum MoneyError: Error, Equatable, Sendable {
    case invalidAmount
    case fractionalMinorUnits
    case amountOutOfRange
    case currencyMismatch
}
