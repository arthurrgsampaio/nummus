import NummusCore
import SwiftData
import SwiftUI

struct EmployerBreakRulesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var rules: [EmployerBreakRule]
    @State private var editor: Editor?
    @State private var ruleToRemove: EmployerBreakRule?
    @State private var showsSaveError = false

    let employerID: UUID

    init(employerID: UUID) {
        self.employerID = employerID
        _rules = Query(
            filter: EmployerBreakRule.matching(employerID),
            sort: \EmployerBreakRule.minimumShiftMinutes)
    }

    var body: some View {
        List {
            Section {
                if rules.isEmpty {
                    Text("Default unpaid breaks")
                        .font(.headline)
                    ForEach(AutomaticBreaks.defaults, id: \.minimumShiftMinutes) { rule in
                        Button {
                            editor = Editor(preset: rule)
                        } label: {
                            LabeledContent(
                                "From \(minutesText(rule.minimumShiftMinutes))",
                                value: minutesText(rule.breakMinutes))
                        }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("default-break-\(rule.minimumShiftMinutes)")
                    }
                }
                ForEach(rules) { rule in
                    Button {
                        editor = Editor(rule: rule)
                    } label: {
                        LabeledContent {
                            Text(
                                rule.isPaid
                                    ? "Paid break · \(minutesText(rule.breakMinutes))"
                                    : "Unpaid break · \(minutesText(rule.breakMinutes))")
                        } label: {
                            Text("From \(minutesText(rule.minimumShiftMinutes))")
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("break-rule-\(rule.minimumShiftMinutes)")
                    .swipeActions(allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            ruleToRemove = rule
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
                Button("Add break rule") {
                    editor = Editor(rule: nil)
                }
            } footer: {
                Text(
                    "Tap a rule to personalize it for this employer. Automatic breaks use the highest threshold the shift meets. Saved shifts keep their breaks."
                )
            }
        }
        .navigationTitle("Break rules")
        .sheet(item: $editor) { editor in
            NavigationStack {
                BreakRuleForm(employerID: employerID, editing: editor.rule, preset: editor.preset)
            }
        }
        .alert("Remove break rule?", isPresented: confirmsRemoval, presenting: ruleToRemove) {
            rule in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                modelContext.delete(rule)
                do {
                    try modelContext.save()
                } catch {
                    modelContext.rollback()
                    showsSaveError = true
                }
            }
        } message: { _ in
            Text("Previously saved shifts keep their breaks.")
        }
        .alert("Could not remove break rule", isPresented: $showsSaveError) {
            Button("OK", role: .cancel) {}
        }
    }

    private var confirmsRemoval: Binding<Bool> {
        Binding(get: { ruleToRemove != nil }, set: { if !$0 { ruleToRemove = nil } })
    }

    private struct Editor: Identifiable {
        let id = UUID()
        var rule: EmployerBreakRule? = nil
        var preset: BreakRule? = nil
    }
}

private struct BreakRuleForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var minimum: String
    @State private var minutes: String
    @State private var paid: Bool
    @State private var message: LocalizedStringKey?

    let employerID: UUID
    let editing: EmployerBreakRule?
    let preset: BreakRule?

    init(employerID: UUID, editing: EmployerBreakRule?, preset: BreakRule?) {
        self.employerID = employerID
        self.editing = editing
        self.preset = preset
        let current = editing?.rule ?? preset
        _minimum = State(initialValue: current.map { String($0.minimumShiftMinutes) } ?? "")
        _minutes = State(initialValue: current.map { String($0.breakMinutes) } ?? "")
        _paid = State(initialValue: current?.isPaid ?? false)
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Minimum shift (minutes)").font(.subheadline)
                        .accessibilityHidden(true)
                    TextField("Minutes", text: $minimum)
                        .accessibilityLabel("Minimum shift in minutes")
                        .accessibilityIdentifier("break-rule-threshold")
                        .keyboardType(.numberPad)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Break length (minutes)").font(.subheadline)
                        .accessibilityHidden(true)
                    TextField("Minutes", text: $minutes)
                        .accessibilityLabel("Break length in minutes")
                        .accessibilityIdentifier("break-rule-length")
                        .keyboardType(.numberPad)
                }
                Toggle("Paid break", isOn: $paid)
                    .nummusControlTint()
            } footer: {
                Text(
                    "Enter 360 for a 6-hour threshold, or a break length of zero to skip the break."
                )
            }
        }
        .navigationTitle(editing == nil && preset == nil ? "New break rule" : "Edit break rule")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).bold()
            }
        }
        .alert("Could not save break rule", isPresented: hasMessage) {
            Button("OK", role: .cancel) {}
        } message: {
            if let message { Text(message) }
        }
    }

    private var hasMessage: Binding<Bool> {
        Binding(get: { message != nil }, set: { if !$0 { message = nil } })
    }

    private func save() {
        guard let minimum = Int(minimum), let minutes = Int(minutes),
            let rule = BreakRule(minimumShiftMinutes: minimum, breakMinutes: minutes, isPaid: paid)
        else {
            message = "Enter a positive minimum and a break length between zero and that minimum."
            return
        }

        do {
            let descriptor = FetchDescriptor(predicate: EmployerBreakRule.matching(employerID))
            let existing = try modelContext.fetch(descriptor)
            let inherited =
                existing.isEmpty
                ? AutomaticBreaks.defaults.filter {
                    $0.minimumShiftMinutes != (preset?.minimumShiftMinutes ?? minimum)
                }
                : []
            guard
                !inherited.contains(where: { $0.minimumShiftMinutes == minimum }),
                !existing.contains(where: {
                    $0.minimumShiftMinutes == minimum
                        && $0.persistentModelID != editing?.persistentModelID
                })
            else {
                message = "A rule already uses this minimum shift length."
                return
            }
            if let editing {
                editing.update(rule)
            } else {
                for defaultRule in inherited {
                    modelContext.insert(
                        EmployerBreakRule(employerID: employerID, rule: defaultRule))
                }
                modelContext.insert(EmployerBreakRule(employerID: employerID, rule: rule))
            }
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            message = "Your changes are still here. Try saving again."
        }
    }
}
