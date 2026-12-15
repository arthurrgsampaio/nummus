import SwiftData
import SwiftUI
import UserNotifications

struct ReminderSettingsView: View {
    @Environment(\.modelContext) private var context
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
    @State private var denied = false

    var body: some View {
        Form {
            if !allowsDelivery {
                Section {
                    Button("Allow notifications") { Task { await requestPermission() } }
                    if denied {
                        Text("Enable notifications for Nummus in iPhone Settings.").foregroundStyle(
                            .secondary)
                    }
                }
            }
            Section("Work") {
                reminderToggle("Before a scheduled shift", isOn: $shiftStart)
                if shiftStart {
                    Picker("Remind me before", selection: $lead) {
                        ForEach([15, 30, 60, 120, 1_440], id: \.self) { minutes in
                            Text(minutesText(minutes)).tag(minutes)
                        }
                    }
                }
                reminderToggle("At the end of a shift", isOn: $shiftEnd)
            }
            .disabled(!allowsDelivery)
            Section("Payments") {
                reminderToggle("Payroll cutoff", isOn: $payrollCutoff)
                reminderToggle("Expected payroll", isOn: $payrollPayday)
                reminderToggle("Expected income", isOn: $expectedIncome)
                reminderToggle("Unconfirmed payroll", isOn: $payrollOverdue)
                reminderToggle("Unconfirmed income", isOn: $expectedIncomeOverdue)
            }
            .disabled(!allowsDelivery)
            Section {
                reminderToggle("Projected shortfall", isOn: $projectedShortfall)
                reminderToggle("Monthly savings target", isOn: $monthlySavings)
                reminderToggle("Monthly backup reminder", isOn: $backup)
                DatePicker(
                    "Daily reminder time", selection: $time, displayedComponents: .hourAndMinute
                )
                .environment(\.calendar, LedgerDates.calendar)
                .environment(\.timeZone, .gmt)
            } header: {
                Text("Planning and backup")
            } footer: {
                Text(
                    "Manage individual bill reminders in Budget. Open Nummus periodically to refresh scheduled reminders."
                )
            }
            .disabled(!allowsDelivery)
        }
        .nummusCanvas()
        .navigationTitle("Notification preferences")
        .task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            allowsDelivery = BillNotifications.canSend(settings.authorizationStatus)
            time = Date(timeIntervalSince1970: Double(minuteOfDay * 60))
        }
        .onChange(of: time) {
            let calendar = LedgerDates.calendar
            minuteOfDay =
                calendar.component(.hour, from: time) * 60 + calendar.component(.minute, from: time)
        }
        .onChange(
            of: [
                shiftStart, shiftEnd, payrollCutoff, payrollPayday, expectedIncome, payrollOverdue,
                expectedIncomeOverdue, projectedShortfall, monthlySavings, backup,
            ]
        ) { refresh() }
        .onChange(of: lead) { refresh() }
        .onChange(of: minuteOfDay) { refresh() }
    }

    private func reminderToggle(_ title: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(isOn.wrappedValue ? LocalizedStringKey("On") : "Off")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .nummusControlTint()
    }

    private func requestPermission() async {
        do {
            allowsDelivery = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound])
            denied = !allowsDelivery
        } catch { denied = true }
    }

    private func refresh() { Task { await WorkReminders.refresh(in: context) } }
}
