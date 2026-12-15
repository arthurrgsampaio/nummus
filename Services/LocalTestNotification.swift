import UserNotifications

enum LocalTestNotification {
    @MainActor
    static func schedule() async throws -> Bool {
        let center = UNUserNotificationCenter.current()
        guard try await center.requestAuthorization(options: [.alert, .sound]) else {
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = "Nummus"
        content.body = NummusLanguage.text("Your local test notification arrived.")
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "nummus.infrastructure.notification",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)
        )
        try await center.add(request)
        return true
    }
}
