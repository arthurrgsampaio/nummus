import NummusCore
import SwiftData
import SwiftUI
import UserNotifications

struct BillReminderForm: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var reminders: [BillReminder]
    @State private var enabled: Bool
    @State private var leadDays: Int
    @State private var time: Date
    @State private var followsUp: Bool
    @State private var saving = false
    @State private var error: LocalizedStringKey?

    let plan: BillPlan

    init(plan: BillPlan, reminder: BillReminder?) {
        self.plan = plan
        _enabled = State(initialValue: reminder != nil)
        _leadDays = State(initialValue: reminder?.leadDays ?? 0)
        _followsUp = State(initialValue: reminder?.followsUp ?? false)
        _time = State(
            initialValue: Date(timeIntervalSince1970: Double((reminder?.minuteOfDay ?? 540) * 60)))
    }

    var body: some View {
        Form {
            Section {
                Toggle("Payment reminder", isOn: $enabled)
                    .nummusControlTint()
                if enabled {
                    Picker("Remind me", selection: $leadDays) {
                        Text("On the due date").tag(0)
                        ForEach([1, 2, 3, 7, 14], id: \.self) { days in
                            Text(days == 1 ? "1 day before" : "\(days) days before").tag(days)
                        }
                    }
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    Toggle("Weekly follow-up while unpaid", isOn: $followsUp)
                        .nummusControlTint()
                }
            } footer: {
                Text(
                    "Reminders use your local time. Open Nummus periodically to refresh future reminders."
                )
            }
        }
        .navigationTitle("Bill reminders")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }.bold()
            }
        }
        .disabled(saving)
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            let existing = reminders.first { $0.planID == plan.id }
            if enabled {
                let center = UNUserNotificationCenter.current()
                let settings = await center.notificationSettings()
                if settings.authorizationStatus == .notDetermined {
                    guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                        error = "Allow notifications in iPhone Settings to enable reminders."
                        return
                    }
                } else if !BillNotifications.canSend(settings.authorizationStatus) {
                    error = "Allow notifications in iPhone Settings to enable reminders."
                    return
                }

                let calendar = LedgerDates.calendar
                let minute =
                    calendar.component(.hour, from: time) * 60
                    + calendar.component(.minute, from: time)
                if let existing {
                    existing.update(leadDays: leadDays, minuteOfDay: minute, followsUp: followsUp)
                } else {
                    modelContext.insert(
                        BillReminder(
                            planID: plan.id, leadDays: leadDays, minuteOfDay: minute,
                            followsUp: followsUp))
                }
            } else if let existing {
                modelContext.delete(existing)
            }
            try LedgerDraft.commit(in: modelContext)
            await BillNotifications.refresh(in: modelContext)
            dismiss()
        } catch {
            self.error = "Unable to update the bill reminder. Try again."
        }
    }
}

struct BillScheduleRevisionForm: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var effectiveDay: Date
    @State private var name: String
    @State private var amount: String
    @State private var method: BillMethod
    @State private var category: String
    @State private var error: LocalizedStringKey?

    let plan: BillPlan
    let today: Date
    let currency: Currency

    init(
        plan: BillPlan, previous: BillScheduleRevision?, today: Date, currency: Currency,
        locale: Locale
    ) {
        self.plan = plan
        self.today = today
        self.currency = currency
        let calendar = LedgerDates.calendar
        let afterRevision =
            previous.flatMap { calendar.date(byAdding: .day, value: 1, to: $0.effectiveDay) }
            ?? today
        _effectiveDay = State(initialValue: max(today, plan.anchor, afterRevision))
        _name = State(initialValue: previous?.name ?? plan.name)
        _amount = State(
            initialValue: Money(minorUnits: previous?.amount ?? plan.amount, currency: currency)
                .entryText(locale: locale))
        _method = State(initialValue: previous?.method ?? plan.method)
        _category = State(
            initialValue: previous == nil ? (plan.category ?? "") : (previous?.category ?? ""))
    }

    var body: some View {
        Form {
            Section {
                DatePicker(
                    "Effective date", selection: $effectiveDay, in: today...,
                    displayedComponents: .date)
                TextField("Bill name", text: $name)
                TextField("Amount (\(currency.rawValue))", text: $amount).keyboardType(.decimalPad)
                Picker("Payment method", selection: $method) {
                    ForEach(BillMethod.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                TextField("Category (optional)", text: $category)
            } footer: {
                Text(
                    "Future occurrences use these details from the effective date. The due-date pattern stays the same."
                )
            }
        }
        .navigationTitle("Revise schedule")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        do {
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let category = category.trimmingCharacters(in: .whitespacesAndNewlines)
            let money = try Money(entered: amount, currency: currency, locale: locale)
            try BillScheduleRevision.add(
                to: plan, effectiveDay: effectiveDay, today: today, name: name,
                amount: money.minorUnits, method: method,
                category: category.isEmpty ? nil : category,
                in: modelContext)
            dismiss()
        } catch {
            self.error = BillIssue.message(for: error)
        }
    }
}
