import NummusCore
import SwiftData
import SwiftUI

enum BillCadenceChange {
    @MainActor
    static func replace(
        _ plan: BillPlan, from firstDue: Date, recurrence: BillRecurrence, today: Date,
        in context: ModelContext
    ) throws {
        let start = LedgerDates.calendar.startOfDay(for: firstDue)
        guard plan.recurrence != .once, plan.stoppedOn == nil, start >= today,
            plan.endDay.map({ start <= $0 }) ?? true
        else { throw BillIssue.invalidRevisionDate }
        guard start != plan.anchor || recurrence != plan.recurrence else {
            throw BillIssue.unchangedCadence
        }
        let accountID = plan.accountID
        let archive = FetchDescriptor<AccountArchive>(
            predicate: #Predicate { $0.accountID == accountID })
        guard try context.fetch(archive).isEmpty else { throw LedgerIssue.archivedAccount }

        let id = plan.id
        let events = FetchDescriptor<BillEvent>(predicate: #Predicate { $0.planID == id })
        let revisions = FetchDescriptor<BillScheduleRevision>(
            predicate: #Predicate { $0.planID == id })
        let reminders = FetchDescriptor<BillReminder>(predicate: #Predicate { $0.planID == id })
        let history = try context.fetch(revisions)
        guard !history.contains(where: { $0.effectiveDay > start }),
            try !context.fetch(events).contains(where: {
                $0.scheduledDay >= start || ($0.changedDay.map { $0 >= start } ?? false)
            })
        else { throw BillIssue.revisionConflicts }
        let revision = history.max { $0.effectiveDay < $1.effectiveDay }
        let replacement = BillPlan(
            name: revision?.name ?? plan.name, accountID: plan.accountID,
            amount: revision?.amount ?? plan.amount, anchor: start,
            endDay: recurrence == .once ? nil : plan.endDay, recurrence: recurrence,
            method: revision?.method ?? plan.method,
            category: revision == nil ? plan.category : revision?.category)
        if let reminder = try context.fetch(reminders).first {
            context.insert(
                BillReminder(
                    planID: replacement.id, leadDays: reminder.leadDays,
                    minuteOfDay: reminder.minuteOfDay, followsUp: reminder.followsUp))
        }
        plan.stop(on: start)
        context.insert(replacement)
        try LedgerDraft.commit(in: context)
    }
}

struct BillCadenceForm: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var recurrence: BillRecurrence
    @State private var error: LocalizedStringKey?

    let plan: BillPlan
    let today: Date
    let initialDue: Date

    init(plan: BillPlan, today: Date) {
        self.plan = plan
        self.today = today
        _recurrence = State(initialValue: plan.recurrence)
        let calendar = LedgerDates.calendar
        let end = calendar.date(byAdding: .month, value: 13, to: today) ?? today
        let next = plan.recurrence.dates(
            anchoredAt: plan.anchor, in: DateInterval(start: today, end: end), calendar: calendar
        ).first
        let first = next ?? max(today, plan.anchor)
        initialDue = first
        _date = State(initialValue: first)
    }

    var body: some View {
        Form {
            Section {
                DatePicker(
                    "First due date", selection: $date, in: today..., displayedComponents: .date)
                Picker("Repeats", selection: $recurrence) {
                    ForEach(BillRecurrence.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } footer: {
                Text(
                    "The previous schedule ends before this date. The new schedule uses this date as its recurrence anchor."
                )
            }
        }
        .navigationTitle("Change frequency")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).bold().disabled(
                    recurrence == plan.recurrence && date == initialDue)
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        do {
            try BillCadenceChange.replace(
                plan, from: date, recurrence: recurrence, today: today, in: modelContext)
            dismiss()
        } catch { self.error = BillIssue.message(for: error) }
    }
}
