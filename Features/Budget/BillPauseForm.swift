import SwiftData
import SwiftUI

struct BillPauseForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var first: Date
    @State private var last: Date
    @State private var error: LocalizedStringKey?

    let plan: BillPlan
    let today: Date

    init(plan: BillPlan, today: Date) {
        self.plan = plan
        self.today = today
        _first = State(initialValue: today)
        _last = State(initialValue: today)
    }

    var body: some View {
        Form {
            Section {
                DatePicker("From", selection: $first, in: today..., displayedComponents: .date)
                DatePicker("Through", selection: $last, in: first..., displayedComponents: .date)
            } footer: {
                Text(
                    "Unpaid occurrences without installments are skipped between these dates. The usual schedule resumes afterward. This only changes your plan in Nummus."
                )
            }
        }
        .onChange(of: first) { if last < first { last = first } }
        .navigationTitle("Pause bill schedule")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Pause dates", action: pause).bold()
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func pause() {
        do {
            let count = try BillOccurrence.pause(
                plan, from: first, through: last, today: today, in: context)
            if count == 0 {
                error = "No eligible bills are due on these dates."
            } else {
                dismiss()
            }
        } catch {
            self.error = BillIssue.message(for: error)
        }
    }
}
