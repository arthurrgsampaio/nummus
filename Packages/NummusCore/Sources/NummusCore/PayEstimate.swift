import Foundation

public struct PayEstimate: Equatable, Sendable {
    public let gross: Decimal
    public let net: Decimal?

    public init(gross: Decimal, deductionPercentage: Decimal?) {
        self.gross = gross
        if let percentage = deductionPercentage, !percentage.isNaN, (0...100).contains(percentage) {
            let estimate = gross * (1 - percentage / 100)
            net = estimate.isNaN ? nil : estimate
        } else {
            net = nil
        }
    }
}
