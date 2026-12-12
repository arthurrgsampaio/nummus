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
        let snooze = UNNotificationAction(
            identifier: "snooze-bill", title: String(localized: "Snooze 1 hour"))
        let category = UNNotificationCategory(
            identifier: BillNotifications.category, actions: [snooze], intentIdentifiers: [])
        center.setNotificationCategories([category])
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        guard let occurrence = request.content.userInfo["billOccurrence"] as? String else { return }
        if response.actionIdentifier == "snooze-bill" {
            let reminder = UNNotificationRequest(
                identifier: "nummus.bill.\(occurrence).snooze", content: request.content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3_600, repeats: false))
            do {
                try await center.add(reminder)
            } catch {
                await MainActor.run { BillNotificationRoute.shared.occurrenceID = occurrence }
            }
        } else if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await MainActor.run { BillNotificationRoute.shared.occurrenceID = occurrence }
        }
    }
}

@MainActor
enum BillNotifications {
    nonisolated static let category = "nummus.bill"
    private static let prefix = "nummus.bill."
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
                    ? String(localized: "Bill payment reminder")
                    : String(localized: "Direct debit reminder")
                content.body =
                    item.method == .manual
                    ? String(localized: "Open Nummus to review a bill that needs payment.")
                    : String(localized: "Check your debit or available funds in Nummus.")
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
                try await center.add(request)
            }
        } catch {
            // The next foreground refresh retries without changing the saved bill.
        }
    }
}
