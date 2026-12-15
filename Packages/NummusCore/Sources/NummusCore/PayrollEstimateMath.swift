import Foundation

public enum PayrollEstimateMath {
    public struct Line: Sendable {
        public let gross: Decimal
        public let deductionPercentage: Decimal?

        public init(gross: Decimal, deductionPercentage: Decimal?) {
            self.gross = gross
            self.deductionPercentage = deductionPercentage
        }
    }

    public static func totals(
        _ lines: [Line], currency: Currency, netAddition: Int64
    ) throws -> (gross: Int64, net: Int64?) {
        var gross: Decimal = 0
        var net: Decimal? = 0
        for line in lines {
            let estimate = PayEstimate(
                gross: line.gross, deductionPercentage: line.deductionPercentage)
            gross += estimate.gross
            net = net.flatMap { accumulated in estimate.net.map { $0 + accumulated } }
        }
        let addition = Money(minorUnits: netAddition, currency: currency).majorUnits
        return (
            try units(gross, currency: currency),
            try net.map { try units(max(0, $0 + addition), currency: currency) }
        )
    }

    private static func units(_ amount: Decimal, currency: Currency) throws -> Int64 {
        var input = amount
        var rounded = Decimal()
        // Sum the shift estimates before rounding the period to the currency precision.
        NSDecimalRound(&rounded, &input, currency.minorUnitDigits, .plain)
        return try Money(exactly: rounded, currency: currency).minorUnits
    }
}
