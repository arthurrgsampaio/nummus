import Foundation
import SwiftData
import UserNotifications

enum ReminderTopic: String, CaseIterable {
    case shiftStart, shiftEnd, payrollCutoff, payrollPayday, expectedIncome
    case payrollOverdue, expectedIncomeOverdue, projectedShortfall, monthlySavings, backup

    var key: String { "reminders.\(rawValue)" }

    var referenceType: String {
        switch self {
        case .shiftStart, .shiftEnd: "shift"
        case .payrollCutoff, .payrollPayday, .payrollOverdue: "payPeriod"
        case .expectedIncome, .expectedIncomeOverdue: "expectedIncome"
        case .projectedShortfall, .monthlySavings, .backup: rawValue
        }
    }

    var title: String {
        switch self {
        case .shiftStart: NummusLanguage.text("Scheduled shift")
        case .shiftEnd: NummusLanguage.text("Review your shift hours")
        case .payrollCutoff: NummusLanguage.text("Payroll cutoff")
        case .payrollPayday: NummusLanguage.text("Expected payroll")
        case .expectedIncome: NummusLanguage.text("Expected income")
        case .payrollOverdue: NummusLanguage.text("Unconfirmed payroll")
        case .expectedIncomeOverdue: NummusLanguage.text("Unconfirmed income")
        case .projectedShortfall: NummusLanguage.text("Projected shortfall")
        case .monthlySavings: NummusLanguage.text("Monthly savings target")
        case .backup: NummusLanguage.text("Monthly backup reminder")
        }
    }
}

struct WorkReminderAgenda {
    struct Item {
        let topic: ReminderTopic
        let recordID: UUID
        let date: Date
        var reference: String? = nil

        var identity: String { "\(topic.rawValue).\(recordID.uuidString)" }
        var identifier: String { "nummus.local.\(identity).\(Int64(date.timeIntervalSince1970))" }
    }

    static let leadKey = "reminders.shiftLead"
    static let timeKey = "reminders.dayTime"

    static func build(
        shifts: [ShiftRecord], periods: [PayrollPeriod], links: [PayrollPeriodReceipt],
        receipts: [PayrollReceipt],
        expectations: [ExpectedIncome], enabled: Set<ReminderTopic>, lead: Int, minuteOfDay: Int,
        timeZone: TimeZone
    ) -> [Item] {
        let calendar = LedgerDates.calendar
        func instant(_ day: Date) -> Date? {
            Self.instant(on: day, minuteOfDay: minuteOfDay, timeZone: timeZone)
        }

        func overdue(_ day: Date) -> Date? {
            calendar.date(byAdding: .day, value: 1, to: day).flatMap(instant)
        }

        var items: [Item] = []
        func append(_ topic: ReminderTopic, _ id: UUID, _ date: Date?) {
            guard enabled.contains(topic), let date else { return }
            items.append(Item(topic: topic, recordID: id, date: date))
        }
        for shift in shifts where shift.status == .scheduled {
            append(.shiftStart, shift.id, shift.start.addingTimeInterval(-Double(lead) * 60))
            append(.shiftEnd, shift.id, shift.end)
        }
        let receivedIDs = Set(receipts.filter(\.wasReceived).map(\.id))
        let closed = Set(
            links.filter { $0.isFinal && receivedIDs.contains($0.receiptID) }.map(\.periodID))
        for period in periods where period.cancelledAt == nil && !closed.contains(period.id) {
            append(.payrollCutoff, period.id, instant(period.cutoff))
            append(.payrollPayday, period.id, instant(period.payday))
            append(.payrollOverdue, period.id, overdue(period.payday))
        }
        for expectation in expectations where expectation.isOpen {
            append(.expectedIncome, expectation.id, expectation.dueDay.flatMap(instant))
            append(.expectedIncomeOverdue, expectation.id, expectation.dueDay.flatMap(overdue))
        }
        return items
    }

    static func instant(on day: Date, minuteOfDay: Int, timeZone: TimeZone) -> Date? {
        let calendar = LedgerDates.calendar
        var local = calendar
        local.timeZone = timeZone
        var date = calendar.dateComponents([.year, .month, .day], from: day)
        date.hour = minuteOfDay / 60
        date.minute = minuteOfDay % 60
        return local.date(from: date)
    }
}

@MainActor
enum WorkReminders {
    static let prefix = "nummus.local."
    private static var generation = UUID()

    static func updateAfterSave(in context: ModelContext) {
        guard ReminderTopic.allCases.contains(where: { UserDefaults.standard.bool(forKey: $0.key) })
        else { return }
        Task { await refresh(in: context) }
    }

    static func refresh(in context: ModelContext) async {
        let id = UUID()
        generation = id
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        guard generation == id, !Task.isCancelled else { return }
        let prior = pending.filter { $0.identifier.hasPrefix(prefix) }
        let defaults = UserDefaults.standard
        let enabled = Set(ReminderTopic.allCases.filter { defaults.bool(forKey: $0.key) })
        guard BillNotifications.canSend(settings.authorizationStatus), !enabled.isEmpty else {
            center.removePendingNotificationRequests(withIdentifiers: prior.map(\.identifier))
            return
        }

        do {
            let now = Date.now
            let minuteOfDay = defaults.object(forKey: WorkReminderAgenda.timeKey) as? Int ?? 540
            let forecastTopics: Set<ReminderTopic> = [
                .payrollPayday, .payrollOverdue, .expectedIncome, .expectedIncomeOverdue,
            ]
            var agenda = try WorkReminderAgenda.build(
                shifts: context.fetch(FetchDescriptor<ShiftRecord>()),
                periods: context.fetch(FetchDescriptor<PayrollPeriod>()),
                links: context.fetch(FetchDescriptor<PayrollPeriodReceipt>()),
                receipts: context.fetch(FetchDescriptor<PayrollReceipt>()),
                expectations: [], enabled: enabled.subtracting(forecastTopics),
                lead: defaults.object(forKey: WorkReminderAgenda.leadKey) as? Int ?? 60,
                minuteOfDay: minuteOfDay, timeZone: .current)
            if !enabled.isDisjoint(with: forecastTopics),
                let forecasts = try? ForecastReminders.build(
                    in: context, enabled: enabled, now: now, minuteOfDay: minuteOfDay,
                    timeZone: .current)
            {
                agenda += forecasts
            }
            if let planning = try? PlanningReminders.build(
                in: context, enabled: enabled, now: now, minuteOfDay: minuteOfDay,
                timeZone: .current)
            {
                agenda += planning
            }
            let open = Set(agenda.map(\.identity))
            let saved = prior.filter {
                $0.identifier.hasSuffix(".snooze")
                    && ($0.content.userInfo["reminderIdentity"] as? String).map(open.contains)
                        == true
            }
            let end = now.addingTimeInterval(30 * 86_400)
            let slots = max(0, min(12, 60 - (pending.count - prior.count)) - saved.count)
            let desired = agenda.filter { $0.date > now && $0.date < end }
                .sorted { ($0.date, $0.identity) < ($1.date, $1.identity) }.prefix(slots)
            let keep = Set(saved.map(\.identifier) + desired.map(\.identifier))
            let before = Dictionary(uniqueKeysWithValues: prior.map { ($0.identifier, $0) })
            center.removePendingNotificationRequests(
                withIdentifiers: Array(Set(before.keys).subtracting(keep)))
            for item in desired {
                guard generation == id, !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = item.topic.title
                content.body = NummusLanguage.text("Open Nummus to review the details.")
                if let old = before[item.identifier]?.content, old.title == content.title,
                    old.body == content.body
                {
                    continue
                }
                content.sound = .default
                content.categoryIdentifier = BillNotifications.category
                content.userInfo = [
                    "reminderType": item.reference ?? item.topic.referenceType,
                    "reminderRecord": item.recordID.uuidString,
                    "reminderIdentity": item.identity,
                ]
                var components = LedgerDates.calendar.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: item.date)
                components.timeZone = .gmt
                let request = UNNotificationRequest(
                    identifier: item.identifier, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                )
                _ = try? await center.add(request)
            }
        } catch {
            // Foreground refresh can retry without changing reminder preferences.
        }
    }
}
