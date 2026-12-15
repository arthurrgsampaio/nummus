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
                Toggle("Before a scheduled shift", isOn: $shiftStart)
                    .nummusControlTint()
                if shiftStart {
                    Picker("Remind me before", selection: $lead) {
                        ForEach([15, 30, 60, 120, 1_440], id: \.self) { minutes in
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
                Toggle("Projected shortfall", isOn: $projectedShortfall)
                    .nummusControlTint()
                Toggle("Monthly savings target", isOn: $monthlySavings)
                    .nummusControlTint()
                Toggle("Monthly backup reminder", isOn: $backup)
                    .nummusControlTint()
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
        .toggleStyle(.switch)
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

    private func requestPermission() async {
        do {
            allowsDelivery = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .sound])
            denied = !allowsDelivery
        } catch { denied = true }
    }

    private func refresh() { Task { await WorkReminders.refresh(in: context) } }
}
