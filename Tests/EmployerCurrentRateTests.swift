import Foundation
import Testing

@testable import Nummus

@MainActor
@Test
func employerRateUsesLatestEffectiveTermAndFindsFirstFutureTerm() throws {
    let firstDay = Date(timeIntervalSince1970: 0)
    let changeDay = firstDay.addingTimeInterval(86_400)
    let futureDay = changeDay.addingTimeInterval(86_400)
    let first = EmploymentTerms(
        hourlyRate: 14, currency: .eur, effectiveDate: firstDay,
        timeZoneIdentifier: "Europe/Dublin")
    let latest = EmploymentTerms(
        hourlyRate: 16, currency: .eur, effectiveDate: changeDay,
        timeZoneIdentifier: "Europe/Dublin")
    let future = EmploymentTerms(
        hourlyRate: 19, currency: .eur, effectiveDate: futureDay,
        timeZoneIdentifier: "Europe/Dublin")
    let employer = Employer(
        name: "Sample", colorKey: "forest", iconName: "briefcase", initialTerms: first)
    employer.appendTerms(future)
    employer.appendTerms(latest)

    let beforeFirst = firstDay.addingTimeInterval(-1)
    #expect(employer.termsEffective(at: beforeFirst) == nil)
    #expect(employer.nextTerms(after: beforeFirst)?.hourlyRate == 14)
    #expect(employer.termsEffective(at: changeDay)?.hourlyRate == 16)
    #expect(employer.termsEffective(at: futureDay.addingTimeInterval(-1))?.hourlyRate == 16)
    #expect(employer.termsEffective(at: futureDay)?.hourlyRate == 19)
}
