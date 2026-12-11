import NummusCore
import SwiftData
import SwiftUI

struct ShiftForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var draft: ShiftDraft
    @State private var error: LocalizedStringKey?
    @State private var overlapNames: String?

    let calendar: Calendar
    let employers: [Employer]
    let otherShifts: [ShiftRecord]
    let editing: ShiftRecord?
    let onSave: (Date) -> Void

    init(
        draft: ShiftDraft, calendar: Calendar, employers: [Employer], otherShifts: [ShiftRecord],
        editing: ShiftRecord?, onSave: @escaping (Date) -> Void
    ) {
        _draft = State(initialValue: draft)
        self.calendar = calendar
        self.employers = employers
        self.otherShifts = otherShifts
        self.editing = editing
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section {
                Picker("Employer", selection: $draft.employerID) {
                    ForEach(employers) { employer in
                        Label(employer.name, systemImage: employer.iconName).tag(employer.id)
                    }
                }
                DatePicker("Date", selection: $draft.day, displayedComponents: .date)
                DatePicker(
                    "Start", selection: $draft.startTime, displayedComponents: .hourAndMinute)
                DatePicker("End", selection: $draft.endTime, displayedComponents: .hourAndMinute)
                Toggle("Ends next day", isOn: $draft.endsNextDay)
            }

            Section {
                TextField("Unpaid break in minutes", text: $draft.breakText, prompt: Text("0"))
                    .accessibilityLabel("Unpaid break in minutes")
                    .keyboardType(.numberPad)
                Picker("Status", selection: $draft.status) {
                    ForEach(ShiftStatus.allCases, id: \.self) { status in
                        Text(status.title).tag(status)
                    }
                }
            }

            if let timing = try? draft.timing(in: calendar) {
                Section("Summary") {
                    LabeledContent("Duration", value: minutesText(timing.durationMinutes))
                    if draft.status != .cancelled {
                        LabeledContent("Paid time", value: minutesText(timing.paidMinutes))
                        if let estimate = estimate(for: timing) {
                            LabeledContent("Estimated gross", value: estimate)
                        }
                    }
                }
                if draft.status != .cancelled, hasAnotherEmployer(for: timing) {
                    Section {
                        Label(
                            "Two employers on the same day", systemImage: "exclamationmark.triangle"
                        )
                    }
                }
            }
        }
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
        .navigationTitle(editing == nil ? "New shift" : "Edit shift")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }.bold()
            }
        }
        .alert("Could not save shift", isPresented: hasError) {
            Button("OK", role: .cancel) {}
        } message: {
            if let error { Text(error) }
        }
        .alert("Shift overlap", isPresented: hasOverlap) {
            Button("Edit times", role: .cancel) {}
            Button("Save anyway") { save(allowOverlap: true) }
        } message: {
            if let overlapNames {
                Text(
                    "This shift overlaps with \(overlapNames). Confirm only if both records are correct."
                )
            }
        }
    }

    private var hasError: Binding<Bool> {
        Binding(get: { error != nil }, set: { if !$0 { error = nil } })
    }

    private var hasOverlap: Binding<Bool> {
        Binding(get: { overlapNames != nil }, set: { if !$0 { overlapNames = nil } })
    }

    private func estimate(for timing: ShiftTiming) -> String? {
        let terms = employers.first { $0.id == draft.employerID }?.termsByNewestDate
            .first { $0.effectiveDate <= timing.start }
        if let editing, editing.employerID == draft.employerID,
            calendar.isDate(editing.start, inSameDayAs: timing.start)
        {
            return grossText(rate: editing.hourlyRate, code: editing.currencyCode, timing: timing)
        }
        return grossText(rate: terms?.hourlyRate, code: terms?.currencyCode, timing: timing)
    }

    private func grossText(rate: Decimal?, code: String?, timing: ShiftTiming) -> String? {
        guard let rate, let code, let gross = timing.grossEstimate(hourlyRate: rate) else {
            return nil
        }
        return gross.formatted(.currency(code: code))
    }

    private func hasAnotherEmployer(for timing: ShiftTiming) -> Bool {
        let days = [
            calendar.dateInterval(of: .day, for: timing.start),
            calendar.dateInterval(of: .day, for: timing.end.addingTimeInterval(-1)),
        ].compactMap { $0 }
        return otherShifts.contains { shift in
            shift.status != .cancelled && shift.employerID != draft.employerID
                && days.contains { shift.timing?.touches($0) == true }
        }
    }

    private func save(allowOverlap: Bool = false) {
        do {
            guard let employer = employers.first(where: { $0.id == draft.employerID }) else {
                throw ShiftDraftError.archivedEmployer
            }
            try draft.save(
                employer: employer, editing: editing, calendar: calendar,
                allowOverlap: allowOverlap,
                in: modelContext)
            onSave(try draft.timing(in: calendar).start)
            dismiss()
        } catch ShiftDraftError.overlap(let ids) {
            let names = Set(
                otherShifts.filter { ids.contains($0.employerID) }.map { shift in
                    employers.first(where: { $0.id == shift.employerID })?.name
                        ?? String(localized: "another employer")
                })
            overlapNames = names.sorted().formatted(.list(type: .and))
        } catch ShiftDraftError.duplicate {
            error = "A shift already exists for this employer and these times."
        } catch ShiftTimingError.invalidDuration {
            error = "End must be after start. Turn on Ends next day for an overnight shift."
        } catch ShiftTimingError.invalidBreak {
            error = "Enter an unpaid break in whole minutes between zero and the shift duration."
        } catch ShiftDraftError.invalidLocalTime {
            error = "Choose a valid local time for this date."
        } catch ShiftDraftError.archivedEmployer {
            error = "Choose an active employer to save this shift."
        } catch {
            self.error = "Your changes are still here. Try saving again."
        }
    }
}

extension ShiftStatus {
    var title: LocalizedStringKey {
        switch self {
        case .scheduled: "Scheduled"
        case .completed: "Completed"
        case .cancelled: "Cancelled"
        }
    }
}

func minutesText(_ minutes: Int) -> String {
    Duration.seconds(Double(minutes) * 60).formatted(
        .units(allowed: [.hours, .minutes], width: .abbreviated))
}
