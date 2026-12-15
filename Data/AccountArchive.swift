import Foundation
import SwiftData

@Model
final class AccountArchive {
    @Attribute(.unique) private(set) var accountID: UUID

    private init(accountID: UUID) {
        self.accountID = accountID
    }

    @MainActor
    static func setArchived(_ archived: Bool, accountID: UUID, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<AccountArchive>(
            predicate: #Predicate { $0.accountID == accountID })
        let existing = try context.fetch(descriptor).first
        if archived, existing == nil {
            context.insert(AccountArchive(accountID: accountID))
        } else if !archived, let existing {
            context.delete(existing)
        }
    }

    @MainActor
    static func deleteUnused(_ account: CashAccount, in context: ModelContext) throws {
        let id = account.id
        var entries = FetchDescriptor<LedgerEntry>(
            predicate: #Predicate { $0.accountID == id || $0.destinationID == id })
        var bills = FetchDescriptor<BillPlan>(predicate: #Predicate { $0.accountID == id })
        var funds = FetchDescriptor<SavingsFund>(predicate: #Predicate { $0.accountID == id })
        var expectations = FetchDescriptor<ExpectedIncome>(
            predicate: #Predicate { $0.accountID == id })
        var payroll = FetchDescriptor<PayrollPeriod>(predicate: #Predicate { $0.accountID == id })
        var schedules = FetchDescriptor<PayrollScheduleRevision>(
            predicate: #Predicate { $0.accountID == id })
        schedules.fetchLimit = 1
        payroll.fetchLimit = 1
        expectations.fetchLimit = 1
        entries.fetchLimit = 1
        bills.fetchLimit = 1
        funds.fetchLimit = 1
        guard try context.fetch(entries).isEmpty,
            try context.fetch(bills).isEmpty,
            try context.fetch(funds).isEmpty,
            try context.fetch(expectations).isEmpty,
            try context.fetch(payroll).isEmpty,
            try context.fetch(schedules).isEmpty
        else { throw LedgerIssue.accountHasHistory }

        try setArchived(false, accountID: id, in: context)
        context.delete(account)
        try LedgerDraft.commit(in: context)
    }
}
