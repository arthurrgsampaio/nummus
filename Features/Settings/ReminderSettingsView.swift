import SwiftData
import SwiftUI
import UIKit
import UserNotifications

struct ReminderSettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @AppStorage("reminders.shiftStart") private var shiftStart = false
    @AppStorage("reminders.shiftEnd") private var shiftEnd = false
    @AppStorage("reminders.payrollCutoff") private var payrollCutoff = false
    @AppStorage("reminders.payrollPayday") private var payrollPayday = false
    @AppStorage("reminders.expectedIncome") private var expectedIncome = false
    @AppStorage("reminders.payrollOverdue") private var payrollOverdue = false
    @AppStorage("reminders.expectedIncomeOverdue") private var expectedIncomeOverdue = false
    @AppStorage("reminders.projectedShortfall") private var projectedShortfall = false
    @AppStorage("reminders.monthlySavings") private var monthlySavings = false
    @AppStorage("reminders.backup") private var backup = false
    @AppStorage(WorkReminderAgenda.leadKey) private var lead = 60
    @AppStorage(WorkReminderAgenda.timeKey) private var minuteOfDay = 540
    @State private var allowsDelivery = false
    @State private var time = Date(timeIntervalSince1970: 32_400)
    @State private var authorization = UNAuthorizationStatus.notDetermined
    @State private var bannersEnabled = true
    @State private var pending: [UpcomingReminder] = []
    @State private var testMessage: LocalizedStringKey?
    @State private var isLoading = true

    var body: some View {
        Form {
            deliverySection
            Section("Work") {
                Toggle("Before a scheduled shift", isOn: $shiftStart)
                    .nummusControlTint()
                if shiftStart {
                    Picker("Remind me before", selection: $lead) {
                        ForEach([5, 15, 30, 60, 120, 1_440], id: \.self) { minutes in
                            Text(minutesText(minutes)).tag(minutes)
                        }
                    }
                }
                Toggle("At the end of a shift", isOn: $shiftEnd)
                    .nummusControlTint()
            }
            .disabled(!allowsDelivery)
            Section("Payments") {
                Toggle("Payroll cutoff", isOn: $payrollCutoff)
                    .nummusControlTint()
                Toggle("Expected payroll", isOn: $payrollPayday)
                    .nummusControlTint()
                Toggle("Expected income", isOn: $expectedIncome)
                    .nummusControlTint()
                Toggle("Unconfirmed payroll", isOn: $payrollOverdue)
                    .nummusControlTint()
                Toggle("Unconfirmed income", isOn: $expectedIncomeOverdue)
                    .nummusControlTint()
            }
            .disabled(!allowsDelivery)
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Daily reminder time").accessibilityHidden(true)
                    DatePicker(
                        "Daily reminder time", selection: $time, displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                    .environment(\.calendar, LedgerDates.calendar)
                    .environment(\.timeZone, .gmt)
                }
                DisclosureGroup("Planning and backup") {
                    Toggle("Projected shortfall", isOn: $projectedShortfall)
                        .nummusControlTint()
                    Toggle("Monthly savings target", isOn: $monthlySavings)
                        .nummusControlTint()
                    Toggle("Monthly backup reminder", isOn: $backup)
                        .nummusControlTint()
                }
            } footer: {
                Text(
                    "Manage individual bill reminders in Budget. Open Nummus periodically to refresh scheduled reminders."
                )
            }
            .disabled(!allowsDelivery)
        }
        .toggleStyle(.switch)
        .nummusCanvas()
        .navigationTitle("Notification preferences")
        .task {
            time = Date(timeIntervalSince1970: Double(minuteOfDay * 60))
        }
        .task(id: refreshKey) {
            guard scenePhase == .active else { return }
            await reload()
        }
        .onChange(of: time) {
            let calendar = LedgerDates.calendar
            minuteOfDay =
                calendar.component(.hour, from: time) * 60 + calendar.component(.minute, from: time)
        }
    }

    private var deliverySection: some View {
        Section("Scheduled reminders") {
            if authorization == .notDetermined {
                Button("Allow notifications") { Task { await requestPermission() } }
            } else if !allowsDelivery || !bannersEnabled {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    Button("Open iPhone notification settings") { openURL(url) }
                }
            }

            if isLoading {
                ProgressView()
            } else if pending.isEmpty {
                Text("No reminders scheduled").foregroundStyle(.secondary)
                if allowsDelivery {
                    Text("Enable a reminder below and check that its alert time is in the future.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                ForEach(pending.prefix(5)) { reminder in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reminder.title)
                        Text(
                            reminder.date,
                            format: .dateTime.weekday(.abbreviated).day().month().hour().minute()
                        )
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if pending.count > 5 {
                    Text("\(pending.count) reminders scheduled")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Button("Send test notification") { Task { await sendTest() } }
            if let testMessage { Text(testMessage).font(.footnote).foregroundStyle(.secondary) }
        }
    }

    private var refreshKey: RefreshKey {
        RefreshKey(
            phase: scenePhase, lead: lead, minute: minuteOfDay,
            preferences: [
                shiftStart, shiftEnd, payrollCutoff, payrollPayday, expectedIncome, payrollOverdue,
                expectedIncomeOverdue, projectedShortfall, monthlySavings, backup,
            ])
    }

    private func requestPermission() async {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await reload()
    }

    private func sendTest() async {
        do {
            testMessage =
                try await LocalTestNotification.schedule()
                ? "Test notification scheduled for 10 seconds from now."
                : "Enable notifications for Nummus in iPhone Settings."
        } catch {
            testMessage = "Could not schedule the test notification."
        }
        await reload()
    }

    private func reload() async {
        isLoading = true
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard !Task.isCancelled else { return }
        authorization = settings.authorizationStatus
        allowsDelivery = BillNotifications.canSend(authorization)
        bannersEnabled = settings.alertSetting == .enabled
        await BillNotifications.refresh(in: context)
        await WorkReminders.refresh(in: context)
        let requests = await center.pendingNotificationRequests()
        guard !Task.isCancelled else { return }
        pending = requests.compactMap(UpcomingReminder.init).sorted { $0.date < $1.date }
        isLoading = false
    }

    private struct RefreshKey: Equatable {
        let phase: ScenePhase
        let lead: Int
        let minute: Int
        let preferences: [Bool]
    }

    private struct UpcomingReminder: Identifiable {
        let id: String
        let title: String
        let date: Date

        @MainActor
        init?(_ request: UNNotificationRequest) {
            guard
                request.identifier.hasPrefix(WorkReminders.prefix)
                    || request.identifier.hasPrefix(BillNotifications.prefix)
            else { return nil }
            let date =
                (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                ?? (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
            guard let date else { return nil }
            id = request.identifier
            title = request.content.title
            self.date = date
        }
    }
}
