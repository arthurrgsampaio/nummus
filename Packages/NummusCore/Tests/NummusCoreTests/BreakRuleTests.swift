import Testing

@testable import NummusCore

@Test
func breakRuleUsesHighestEligibleThresholdAndHasNoDefault() throws {
    let short = try #require(BreakRule(minimumShiftMinutes: 360, breakMinutes: 30, isPaid: true))
    let long = try #require(BreakRule(minimumShiftMinutes: 480, breakMinutes: 45, isPaid: false))

    #expect(BreakRule.applicable(to: 359, among: [long, short]) == nil)
    #expect(BreakRule.applicable(to: 360, among: [long, short]) == short)
    #expect(BreakRule.applicable(to: 480, among: [long, short]) == long)
    #expect(BreakRule(minimumShiftMinutes: 30, breakMinutes: 31, isPaid: false) == nil)
}
