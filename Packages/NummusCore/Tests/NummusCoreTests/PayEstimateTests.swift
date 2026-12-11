import Foundation
import Testing

@testable import NummusCore

@Test
func estimatedNetUsesExactDecimalPercentageAndRemainsOptional() {
    let gross = Decimal(12050) / 100
    let estimate = PayEstimate(gross: gross, deductionPercentage: Decimal(125) / 10)

    #expect(estimate.gross == gross)
    #expect(estimate.net == Decimal(1_054_375) / 10000)
    #expect(PayEstimate(gross: gross, deductionPercentage: nil).net == nil)
    #expect(PayEstimate(gross: gross, deductionPercentage: 0).net == gross)
    #expect(PayEstimate(gross: gross, deductionPercentage: 100).net == 0)
    #expect(PayEstimate(gross: gross, deductionPercentage: 101).net == nil)
}
