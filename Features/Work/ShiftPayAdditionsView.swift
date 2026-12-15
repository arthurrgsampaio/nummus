import NummusCore
import SwiftData
import SwiftUI

struct ShiftPayAdditionsView: View {
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var context
    @Query(sort: \ShiftPayAddition.title) private var additions: [ShiftPayAddition]
    @State private var addsPremium = false
    @State private var removal: ShiftPayAddition?
    @State private var error: LocalizedStringKey?

    let shift: ShiftRecord

    var body: some View {
        List {
            Section {
                if entries.isEmpty { Text("No pay additions").foregroundStyle(.secondary) }
                if let currency {
                    ForEach(entries, id: \.id) { addition in
                        LabeledContent(
                            addition.title,
                            value: Money(minorUnits: addition.gross, currency: currency)
                                .displayText(locale: locale)
                        )
                        .swipeActions(allowsFullSwipe: false) {
                            Button("Remove", role: .destructive) { removal = addition }
                        }
                    }
                    if shift.status != .cancelled {
                        Button("Add pay addition") { addsPremium = true }
                    }
                }
            } footer: {
                Text(
                    "Record extra gross pay for this shift using the employer’s actual rule. Open payroll forecasts update. Periods with receipt history keep their saved estimates."
                )
            }
        }
        .navigationTitle("Shift pay additions")
        .sheet(isPresented: $addsPremium) {
            if let currency {
                NavigationStack {
                    ShiftPayAdditionForm(shift: shift, currency: currency)
                }
            }
        }
        .alert("Remove pay addition?", isPresented: confirmsRemoval, presenting: removal) { item in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                context.delete(item)
                do {
                    try PayrollPeriods.refreshOpenForecasts(affectedShifts: [shift.id], in: context)
                    try LedgerDraft.commit(in: context)
                    WorkReminders.updateAfterSave(in: context)
                } catch {
                    context.rollback()
                    self.error = LedgerIssue.message(for: error)
                }
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var entries: [ShiftPayAddition] { additions.filter { $0.shiftID == shift.id } }
    private var currency: Currency? { shift.currencyCode.flatMap(Currency.init(rawValue:)) }
    private var confirmsRemoval: Binding<Bool> {
        Binding(get: { removal != nil }, set: { if !$0 { removal = nil } })
    }
}

private struct ShiftPayAdditionForm: View {
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var amount = ""
    @State private var minutes = ""
    @State private var hourly = false
    @State private var error: LocalizedStringKey?

    let shift: ShiftRecord
    let currency: Currency

    var body: some View {
        Form {
            Section {
                TextField("Addition name", text: $name)
                Toggle("Enter an hourly premium", isOn: $hourly)
                    .nummusControlTint()
                TextField(hourly ? "Extra amount per hour" : "Gross addition", text: $amount)
                    .keyboardType(.decimalPad)
                if hourly {
                    TextField("Minutes at this premium", text: $minutes).keyboardType(.numberPad)
                }
            } footer: {
                Text(
                    "Use only the extra amount above the standard rate. Enter the minutes that qualify, or use a flat addition for items such as a bonus or commission."
                )
            }
        }
        .navigationTitle("Add pay addition")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            error = "Enter an addition name."
            return
        }
        guard shift.status != .cancelled else { return }
        do {
            let entered = try Money(entered: amount, currency: currency, locale: locale)
            let value: Money
            if hourly {
                guard let duration = Int(minutes), duration > 0,
                    duration <= (shift.timing?.paidMinutes ?? 0)
                else {
                    error = "Enter eligible minutes up to the paid time of the shift."
                    return
                }
                value = try ShiftPayAddition.rateAmount(rate: entered, for: duration)
            } else {
                value = entered
            }
            guard value.minorUnits > 0 else { throw LedgerIssue.invalidAmount }
            context.insert(ShiftPayAddition(shiftID: shift.id, amount: value, title: name))
            try PayrollPeriods.refreshOpenForecasts(affectedShifts: [shift.id], in: context)
            try LedgerDraft.commit(in: context)
            WorkReminders.updateAfterSave(in: context)
            dismiss()
        } catch {
            context.rollback()
            self.error = LedgerIssue.message(for: error)
        }
    }
}
