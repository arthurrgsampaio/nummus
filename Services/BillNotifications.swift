import Foundation
import Observation
import SwiftData
import UIKit
import UserNotifications

@MainActor
@Observable
final class BillNotificationRoute {
    static let shared = BillNotificationRoute()
    var occurrenceID: String?
    var shiftID: UUID?
    var periodID: UUID?
    var expectationID: UUID?
    var planning: ReminderTopic?
    var forecastAccountID: UUID?
    var calendarRequest: UUID?
}

final class BillNotificationDelegate: NSObject, UIApplicationDelegate,
    UNUserNotificationCenterDelegate
{
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        Self.registerCategories()
        return true
    }

    @MainActor
    static func registerCategories() {
        let center = UNUserNotificationCenter.current()
        let snooze = UNNotificationAction(
            identifier: "snooze-bill", title: NummusLanguage.text("Snooze 1 hour"))
        let category = UNNotificationCategory(
            identifier: BillNotifications.category, actions: [snooze], intentIdentifiers: [])
        center.setNotificationCategories([category])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        let occurrence = request.content.userInfo["billOccurrence"] as? String
        let type = request.content.userInfo["reminderType"] as? String
        let record = (request.content.userInfo["reminderRecord"] as? String).flatMap(
            UUID.init(uuidString:))
        let identity = request.content.userInfo["reminderIdentity"] as? String
        if response.actionIdentifier == "snooze-bill" {
            let identifier: String
            if let occurrence {
                identifier = "nummus.bill.\(occurrence).snooze"
            } else if let identity {
                identifier = "nummus.local.\(identity).snooze"
            } else {
                return
            }
            let reminder = UNNotificationRequest(
                identifier: identifier, content: request.content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3_600, repeats: false))
            if (try? await center.add(reminder)) != nil { return }
        } else if response.actionIdentifier != UNNotificationDefaultActionIdentifier {
            return
        }
        await MainActor.run {
            let route = BillNotificationRoute.shared
            if let occurrence { route.occurrenceID = occurrence }
            switch type {
            case "shift": route.shiftID = record
            case "payPeriod": route.periodID = record
            case "expectedIncome": route.expectationID = record
            case "financialCalendar": route.calendarRequest = UUID()
            case "projectedShortfall":
                route.forecastAccountID = record
                route.planning = .projectedShortfall
            case "monthlySavings": route.planning = .monthlySavings
            case "backup": route.planning = .backup
            default: break
            }
        }
    }
}

@MainActor
enum BillNotifications {
    nonisolated static let category = "nummus.bill"
    static let prefix = "nummus.bill."
    private static var generation = UUID()

    static func canSend(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    static func refresh(in context: ModelContext) async {
        let generation = UUID()
        Self.generation = generation
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        guard Self.generation == generation, !Task.isCancelled else { return }

        let billRequests = pending.filter { $0.identifier.hasPrefix(prefix) }
        guard canSend(settings.authorizationStatus) else {
            center.removePendingNotificationRequests(
                withIdentifiers: billRequests.map(\.identifier))
            return
        }

        do {
            let reminders = try context.fetch(FetchDescriptor<BillReminder>())
            let planIDs = Set(reminders.map(\.planID))
            let plans = try context.fetch(FetchDescriptor<BillPlan>()).filter {
                planIDs.contains($0.id)
            }
            let events = try context.fetch(FetchDescriptor<BillEvent>())
            let revisions = try context.fetch(FetchDescriptor<BillScheduleRevision>())
            let installments = try context.fetch(FetchDescriptor<BillInstallment>())
            let now = Date.now
            let timeZone = TimeZone.current
            let calendar = LedgerDates.calendar
            let today = LedgerDates.today(in: timeZone, now: now)
            guard let end = calendar.date(byAdding: .day, value: 60, to: today) else { return }
            let open = BillOccurrence.pending(
                plans: plans, events: events, revisions: revisions, installments: installments,
                before: end)
            let openIDs = Set(open.map(\.id))
            let snoozes = billRequests.filter { request in
                request.identifier.hasSuffix(".snooze")
                    && (request.content.userInfo["billOccurrence"] as? String).map(openIDs.contains)
                        == true
            }
            let keepSnoozes = Set(snoozes.map(\.identifier))
            let slots = max(0, 48 - (pending.count - billRequests.count) - snoozes.count)
            let schedule = BillReminderSchedule.make(
                open: open, reminders: reminders, now: now, today: today, end: end,
                timeZone: timeZone)
            let desired = schedule.prefix(slots).map { item in
                let identifier =
                    prefix + item.occurrenceID + "."
                    + String(Int64(item.date.timeIntervalSince1970))
                return (identifier, item)
            }
            let existing = Dictionary(
                uniqueKeysWithValues: billRequests.map { ($0.identifier, $0) })
            let keep = keepSnoozes.union(desired.map { $0.0 })
            center.removePendingNotificationRequests(
                withIdentifiers: existing.keys.filter { !keep.contains($0) })
            for (identifier, item) in desired {
                guard Self.generation == generation, !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title =
                    item.method == .manual
                    ? NummusLanguage.text("Bill payment reminder")
                    : NummusLanguage.text("Direct debit reminder")
                content.body =
                    item.method == .manual
                    ? NummusLanguage.text("Open Nummus to review a bill that needs payment.")
                    : NummusLanguage.text("Check your debit or available funds in Nummus.")
                content.sound = .default
                content.categoryIdentifier = category
                content.userInfo = ["billOccurrence": item.occurrenceID]
                if let old = existing[identifier]?.content, old.title == content.title,
                    old.body == content.body
                {
                    continue
                }
                var components = calendar.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: item.date)
                components.timeZone = .gmt
                let request = UNNotificationRequest(
                    identifier: identifier,
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                )
                // A failed request should leave the remaining reminders eligible for scheduling.
                _ = try? await center.add(request)
            }
        } catch {
            // The next foreground refresh retries without changing the saved bill.
        }
    }
}
