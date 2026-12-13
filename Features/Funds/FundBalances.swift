import Foundation
import NummusCore
import SwiftData

struct FundBalances {
    let accounts: [CashAccount]
    let entries: [LedgerEntry]
    let funds: [SavingsFund]
    let movements: [FundMovement]

    func reserved(in account: CashAccount, through day: Date? = nil) throws -> Money {
        guard let currency = account.currency else { throw MoneyError.currencyMismatch }
        let ids = Set(funds.filter { $0.accountID == account.id }.map(\.id))
        let amounts = movements.filter { movement in
            ids.contains(movement.fundID) && (day.map { movement.day <= $0 } ?? true)
        }.map(\.minorUnits)
        return try Money.total(minorUnits: amounts, currency: currency)
    }

    func snapshot(for account: CashAccount, through day: Date? = nil) throws -> Snapshot {
        let datedEntries = day.map { date in entries.filter { $0.day <= date } } ?? entries
        let actual = try account.balance(entries: datedEntries)
        let reserved = try reserved(in: account, through: day)
        return Snapshot(
            actual: actual, reserved: reserved, unreserved: try actual.subtracting(reserved))
    }

    func netContributions(for currency: Currency, during window: DateInterval) throws -> Money {
        let accountIDs = Set(accounts.filter { $0.currency == currency }.map(\.id))
        let fundIDs = Set(funds.filter { accountIDs.contains($0.accountID) }.map(\.id))
        let included = movements.filter {
            fundIDs.contains($0.fundID) && $0.day >= window.start && $0.day < window.end
        }
        return try Money.total(minorUnits: included.map(\.minorUnits), currency: currency)
    }

    func totals(for currency: Currency, through day: Date? = nil) throws -> Snapshot {
        let matching = try accounts.filter { account in
            account.currency == currency && (day.map { account.openingDay <= $0 } ?? true)
        }.map { try snapshot(for: $0, through: day) }
        return try Snapshot(
            actual: Money.total(minorUnits: matching.map(\.actual.minorUnits), currency: currency),
            reserved: Money.total(
                minorUnits: matching.map(\.reserved.minorUnits), currency: currency),
            unreserved: Money.total(
                minorUnits: matching.map(\.unreserved.minorUnits), currency: currency))
    }

    struct Snapshot {
        let actual: Money
        let reserved: Money
        let unreserved: Money
    }
}

struct FundMovementDraft {
    let id = UUID()
    let isWithdrawal: Bool
    var amount = ""
    var day: Date
    var note = ""
    var counterpartID: UUID?
    var counterpartAmount = ""
    var transferFee = ""

    @MainActor
    func save(to fund: SavingsFund, today: Date, locale: Locale, in context: ModelContext) throws {
        let movements = try context.fetch(FetchDescriptor<FundMovement>())
        guard !movements.contains(where: { $0.id == id }) else { return }
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        guard let account = accounts.first(where: { $0.id == fund.accountID }),
            let currency = account.currency
        else { throw LedgerIssue.selectAccount }
        let date = LedgerDates.calendar.startOfDay(for: day)
        guard date >= account.openingDay, date <= today else { throw LedgerIssue.invalidDate }
        let units = try Money(entered: amount, currency: currency, locale: locale).minorUnits
        guard units > 0 else { throw LedgerIssue.invalidAmount }

        let cleanedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let movement = FundMovement(
            id: id, fundID: fund.id, minorUnits: isWithdrawal ? -units : units,
            day: date, note: cleanedNote.isEmpty ? nil : cleanedNote)
        let candidate = movements + [movement]
        if isWithdrawal {
            try Self.validateWithdrawal(candidate, fundID: fund.id, currency: currency)
        }
        let affected: [CashAccount]
        do {
            if let counterpartID {
                guard let other = accounts.first(where: { $0.id == counterpartID }),
                    other.id != account.id, let otherCurrency = other.currency
                else { throw LedgerIssue.selectDestination }
                let sender = isWithdrawal ? account : other
                let receiver = isWithdrawal ? other : account
                let otherAmount = currency == otherCurrency ? amount : counterpartAmount
                var posting = LedgerDraft(kind: .transfer, accountID: sender.id, day: date)
                posting.destinationID = receiver.id
                posting.amount = isWithdrawal ? amount : otherAmount
                posting.received = isWithdrawal ? otherAmount : amount
                posting.fee = transferFee
                posting.note = note
                try posting.stage(locale: locale, today: today, in: context)
                context.insert(FundTransfer(movementID: movement.id, ledgerID: posting.id))
                affected = isWithdrawal ? [account] : [sender, account]
            } else if !isWithdrawal {
                let id = account.id
                let archive = FetchDescriptor<AccountArchive>(
                    predicate: #Predicate { $0.accountID == id })
                guard try context.fetch(archive).isEmpty else { throw LedgerIssue.archivedAccount }
                affected = [account]
            } else {
                affected = []
            }

            let balances = try FundBalances(
                accounts: accounts, entries: context.fetch(FetchDescriptor<LedgerEntry>()),
                funds: context.fetch(FetchDescriptor<SavingsFund>()), movements: candidate)
            for item in affected {
                let atMovement = try balances.snapshot(for: item, through: date)
                let current = try balances.snapshot(for: item)
                guard atMovement.unreserved.minorUnits >= 0, current.unreserved.minorUnits >= 0
                else {
                    throw FundIssue.insufficientUnreserved
                }
            }
            context.insert(movement)
            try LedgerDraft.commit(in: context)
        } catch {
            context.rollback()
            throw error
        }
    }

    static func validateWithdrawal(
        _ movements: [FundMovement], fundID: UUID, currency: Currency
    ) throws {
        let ordered = movements.filter { $0.fundID == fundID }
            .sorted {
                ($0.day, $0.createdAt, $0.id.uuidString) < ($1.day, $1.createdAt, $1.id.uuidString)
            }
        var balance = Money(minorUnits: 0, currency: currency)
        for movement in ordered {
            balance = try balance.adding(Money(minorUnits: movement.minorUnits, currency: currency))
            guard balance.minorUnits >= 0 else { throw FundIssue.withdrawalExceedsFund }
        }
    }
}

enum FundIssue: Error {
    case nameRequired
    case positiveTarget
    case insufficientUnreserved
    case withdrawalExceedsFund
    case missingTransfer
}
