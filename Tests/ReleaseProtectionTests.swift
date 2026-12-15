import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@Test
func encryptedBackupRoundTripsAndRejectsAnIncorrectPasswordOrAlteredContent() throws {
    let password = "Synthetic passphrase for tests"
    let archive = StoreArchive(database: Data([1, 2, 3]))
    let plaintext = try archive.encoded()
    #expect(try EncryptedBackup.read(from: plaintext) == nil)
    let protected = try EncryptedBackup.protect(plaintext, password: password)
    let backup = try #require(try EncryptedBackup.read(from: protected))
    let copy = try StoreArchive.decode(backup.unlock(password: password))
    #expect(copy.database == archive.database)

    let secondData = try EncryptedBackup.protect(plaintext, password: password)
    let second = try #require(try EncryptedBackup.read(from: secondData))
    #expect(backup.salt != second.salt)
    #expect(throws: BackupProtectionIssue.unlockFailed) {
        try backup.unlock(password: "Incorrect passphrase")
    }
    var changed = backup.sealed
    changed[changed.startIndex + 12] ^= 1
    let tampered = EncryptedBackup(
        encryptedFormat: backup.encryptedFormat, salt: backup.salt, sealed: changed)
    #expect(throws: BackupProtectionIssue.unlockFailed) {
        try tampered.unlock(password: password)
    }
}

@MainActor
@Test
func activePlanningRemindersUseBalancesAndSavingsTargets() throws {
    let calendar = LedgerDates.calendar
    let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 10)))
    let month = try #require(calendar.dateInterval(of: .month, for: day))
    let lastDay = try #require(calendar.date(byAdding: .day, value: -1, to: month.end))
    let schema = Schema(versionedSchema: NummusSchemaV14.self)
    let config = ModelConfiguration(
        schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [config])
    let context = ModelContext(container)
    let account = CashAccount(
        name: "Sample", kind: .bank, opening: Money(minorUnits: 1_000, currency: .eur),
        openingDay: day, colorKey: "forest")
    let plan = BillPlan(
        name: "Sample bill", accountID: account.id, amount: 2_000, anchor: lastDay,
        endDay: nil, recurrence: .once, method: .manual, category: nil)
    let budget = MonthlyBudget(
        month: month.start, currency: .eur, essential: 0, discretionary: 0, savings: 2_000)
    context.insert(account)
    context.insert(plan)
    context.insert(budget)
    try context.save()
    let agenda = try PlanningReminders.build(
        in: context, enabled: [.projectedShortfall, .monthlySavings, .backup],
        now: day, minuteOfDay: 540, timeZone: .gmt)
    let date = lastDay.addingTimeInterval(32_400)
    #expect(agenda.first { $0.topic == .projectedShortfall }?.recordID == account.id)
    #expect(agenda.first { $0.topic == .projectedShortfall }?.date == date)
    #expect(agenda.first { $0.topic == .monthlySavings }?.date == date)
    #expect(agenda.first { $0.topic == .backup }?.date == date)

    context.delete(plan)
    budget.update(essential: 0, discretionary: 0, savings: 0)
    try context.save()
    let refreshed = try PlanningReminders.build(
        in: context, enabled: [.projectedShortfall, .monthlySavings],
        now: day, minuteOfDay: 540, timeZone: .gmt)
    #expect(refreshed.isEmpty)
}

@Test
func overdueIncomeAlertsAreDatedTheDayAfterTheExpectedReceipt() throws {
    let day = Date(timeIntervalSince1970: 864_000)
    let dated = ExpectedIncome(name: "Sample dated", accountID: UUID(), amount: 1_000, dueDay: day)
    let undated = ExpectedIncome(
        name: "Sample undated", accountID: UUID(), amount: 1_000, dueDay: nil)
    let agenda = WorkReminderAgenda.build(
        shifts: [], periods: [], links: [], receipts: [], expectations: [dated, undated],
        enabled: [.expectedIncomeOverdue], lead: 30, minuteOfDay: 540, timeZone: .gmt)
    #expect(agenda.count == 1)
    #expect(agenda.first?.recordID == dated.id)
    #expect(agenda.first?.date == day.addingTimeInterval(86_400 + 32_400))
}
