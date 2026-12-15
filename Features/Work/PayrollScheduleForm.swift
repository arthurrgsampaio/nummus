import NummusCore
import SwiftData
import SwiftUI

struct PayrollScheduleForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var revisions: [PayrollScheduleRevision]
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query private var archives: [AccountArchive]
    @State private var cycle: PayrollCalendar.Cycle = .manual
    @State private var anchor = Date.now
    @State private var effective = Date.now
    @State private var second = 31
    @State private var offset = 0
    @State private var intervalDays = 21
    @State private var usesFixedPayday = false
    @State private var paydayDay = 28
    @State private var weekend: PayrollCalendar.WeekendRule = .unchanged
    @State private var accountID: UUID?
    @State private var error: LocalizedStringKey?

    let employer: Employer
    let schedule: EmployerPayrollSchedule?
    let today: Date

    private var history: [PayrollScheduleRevision] {
        revisions.filter { $0.employerID == employer.id }.sorted {
            $0.effectiveDay < $1.effectiveDay
        }
    }

    var body: some View {
        Form {
            Section {
                Picker("Frequency", selection: $cycle) {
                    Text("Manual").tag(PayrollCalendar.Cycle.manual)
                    Text("Weekly").tag(PayrollCalendar.Cycle.weekly)
                    Text("Every two weeks").tag(PayrollCalendar.Cycle.fortnightly)
                    Text("Twice a month").tag(PayrollCalendar.Cycle.twiceMonthly)
                    Text("Monthly").tag(PayrollCalendar.Cycle.monthly)
                    Text("Custom interval").tag(PayrollCalendar.Cycle.customDays)
                }
                DatePicker(
                    "Applies to cutoffs from", selection: $effective, displayedComponents: .date)
                if cycle != .manual {
                    DatePicker("Reference cutoff", selection: $anchor, displayedComponents: .date)
                    if cycle == .twiceMonthly {
                        Stepper("Second cutoff day: \(second)", value: $second, in: 2...31)
                    }
                    if cycle == .customDays {
                        Stepper(
                            "Cutoff every \(intervalDays) days", value: $intervalDays, in: 1...120)
                    }
                    if cycle == .monthly {
                        Toggle("Use a fixed day of the month", isOn: $usesFixedPayday)
                            .nummusControlTint()
                    }
                    if cycle == .monthly, usesFixedPayday {
                        Stepper("Payday on day \(paydayDay)", value: $paydayDay, in: 1...31)
                        Text("Uses the first matching payday on or after the cutoff.")
                            .foregroundStyle(.secondary)
                    } else {
                        Stepper("Payday offset: \(offset) days", value: $offset, in: -31...60)
                    }
                    Picker("Weekend payday", selection: $weekend) {
                        Text("Keep date").tag(PayrollCalendar.WeekendRule.unchanged)
                        Text("Previous weekday").tag(PayrollCalendar.WeekendRule.before)
                        Text("Next weekday").tag(PayrollCalendar.WeekendRule.after)
                    }
                    Picker("Forecast destination", selection: $accountID) {
                        Text("No destination").tag(UUID?.none)
                        ForEach(
                            accounts.filter { account in
                                !archives.contains { $0.accountID == account.id }
                            }
                        ) {
                            Text($0.name).tag(Optional($0.id))
                        }
                    }
                }
            } footer: {
                Text(
                    "Choose a known cutoff before the first period you want to generate. The offset is measured in calendar days. Review bank holidays and change individual period dates as needed."
                )
            }
        }
        .navigationTitle("Payroll schedule")
        .task {
            let recent = history.last
            let rules = recent?.rules ?? schedule?.calendarRules
            cycle = rules?.cycle ?? .manual
            anchor = rules?.anchor ?? today
            offset = rules?.offset ?? 0
            second = rules?.secondCutoff ?? 31
            intervalDays = rules?.intervalDays ?? 21
            usesFixedPayday = rules?.fixedPayday != nil
            paydayDay = rules?.fixedPayday ?? 28
            weekend = rules?.weekend ?? .unchanged
            accountID = recent?.accountID
            effective = today
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        let calendar = LedgerDates.calendar
        let date = calendar.startOfDay(for: effective)
        let anchor = calendar.startOfDay(for: anchor)
        let first = calendar.component(.day, from: anchor)
        guard cycle != .twiceMonthly || (first < second && first <= 27) else {
            error = "Choose a first cutoff before day 28 and a later second cutoff."
            return
        }

        let rules = PayrollCalendar(
            cycle: cycle, anchor: anchor, secondCutoff: second,
            offset: offset, weekend: weekend, intervalDays: intervalDays,
            fixedPayday: cycle == .monthly && usesFixedPayday ? paydayDay : nil)
        for old in history where old.effectiveDay == date { context.delete(old) }
        context.insert(
            PayrollScheduleRevision(
                employerID: employer.id, effectiveDay: date, rules: rules, accountID: accountID))
        do {
            try LedgerDraft.commit(in: context)
            WorkReminders.updateAfterSave(in: context)
            dismiss()
        } catch { self.error = LedgerIssue.message(for: error) }
    }
}
