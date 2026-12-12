import Foundation
import NummusCore

struct MonthlyPlanActivity {
    let currency: Currency
    let window: DateInterval
    let accounts: [CashAccount]
    let entries: [LedgerEntry]
    let assignments: [SpendingAssignment]
    let billEvents: [BillEvent]
    var billInstallments: [BillInstallment] = []
    let funds: [SavingsFund]
    let movements: [FundMovement]

    func spending(_ bucket: SpendingBucket?) throws -> Money {
        let billPayments = Set(billEvents.compactMap(\.ledgerID) + billInstallments.map(\.ledgerID))
        let assigned = Dictionary(
            uniqueKeysWithValues: assignments.compactMap { assignment in
                assignment.bucket.map { (assignment.ledgerID, $0) }
            })
        let eligibleAccounts = accountIDs
        let amounts = entries.filter { entry in
            entry.kind == .expense && entry.reversedAt == nil && contains(entry.day)
                && eligibleAccounts.contains(entry.accountID) && !billPayments.contains(entry.id)
                && assigned[entry.id] == bucket
        }.map(\.amount)
        return try Money.total(minorUnits: amounts, currency: currency)
    }

    func netContributions() throws -> Money {
        let eligibleAccounts = accountIDs
        let fundIDs = Set(funds.filter { eligibleAccounts.contains($0.accountID) }.map(\.id))
        let amounts = movements.filter { fundIDs.contains($0.fundID) && contains($0.day) }
            .map(\.minorUnits)
        return try Money.total(minorUnits: amounts, currency: currency)
    }

    private var accountIDs: Set<UUID> {
        Set(accounts.filter { $0.currency == currency }.map(\.id))
    }

    private func contains(_ day: Date) -> Bool {
        day >= window.start && day < window.end
    }
}
