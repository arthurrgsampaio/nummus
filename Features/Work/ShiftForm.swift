import NummusCore
import SwiftData
import SwiftUI

struct ShiftForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @AppStorage("work.travelGapMinutes") private var travelGap = 0
    @Query private var employerBreakRules: [EmployerBreakRule]
    @Query private var deductions: [EstimatedDeduction]
    @Query private var plans: [ShiftPlanSnapshot]
    @State private var draft: ShiftDraft
    @State private var error: LocalizedStringKey?
    @State private var overlapNames: String?
    @State private var confirmedStart: Date?
    @State private var confirmedEnd: Date?
    @State private var confirmsDeletion = false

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
        _confirmedStart = State(initialValue: editing?.start)
        _confirmedEnd = State(initialValue: editing?.end)
        self.calendar = calendar
        self.employers = employers
        self.otherShifts = otherShifts
        self.editing = editing
        self.onSave = onSave
    }

    @ViewBuilder
    private var breakFields: some View {
        Picker("Break type", selection: $draft.breakMode) {
            Text("Automatic").tag(ShiftBreakMode.automatic)
            Text("Unpaid").tag(ShiftBreakMode.unpaid)
            Text("Paid").tag(ShiftBreakMode.paid)
        }
        if draft.breakMode != .automatic {
            VStack(alignment: .leading, spacing: 4) {
                Text("Break length (minutes)").font(.subheadline)
                    .accessibilityHidden(true)
                TextField("Optional", text: $draft.breakText)
                    .accessibilityLabel("Break length in minutes")
                    .keyboardType(.numberPad)
            }
        }
    }

    private var statusFields: some View {
        Group {
            Picker("Status", selection: $draft.status) {
                ForEach(ShiftStatus.allCases, id: \.self) { status in
                    Text(status.title).tag(status)
                }
            }
            if editing?.status == .scheduled, draft.status == .scheduled {
                Button("Record actual hours") { draft.status = .completed }
            }
            if draft.status == .completed {
                Text("Start, end and break values are the hours you worked.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    var body: some View {
        Form {
            Section {
                Picker("Employer", selection: $draft.employerID) {
                    ForEach(employers) { employer in
                        Label(employer.name, systemImage: employer.iconName).tag(employer.id)
                    }
                }
                DatePicker(
                    "Starts", selection: $draft.start, displayedComponents: [.date, .hourAndMinute])
                repeatedTimePicker(
                    "Start time occurrence", date: $draft.start, confirmed: $confirmedStart)
                DatePicker(
                    "Ends", selection: $draft.end, displayedComponents: [.date, .hourAndMinute])
                repeatedTimePicker(
                    "End time occurrence", date: $draft.end, confirmed: $confirmedEnd)
            }

            if let plan = plans.first(where: { $0.shiftID == editing?.id }) {
                Section("Original schedule") {
                    let style = Date.FormatStyle(
                        date: .abbreviated, time: .shortened,
                        timeZone: TimeZone(identifier: plan.timeZoneIdentifier) ?? calendar.timeZone
                    )
                    LabeledContent("Planned start", value: plan.start.formatted(style))
                    LabeledContent("Planned end", value: plan.end.formatted(style))
                    if plan.unpaidMinutes > 0 {
                        LabeledContent(
                            "Planned unpaid break", value: minutesText(plan.unpaidMinutes))
                    }
                    if plan.paidBreakMinutes > 0 {
                        LabeledContent(
                            "Planned paid break", value: minutesText(plan.paidBreakMinutes))
                    }
                }
            }

            if editing != nil {
                Section {
                    statusFields
                }
            }
            Section {
                DisclosureGroup("Shift options") {
                    breakFields
                    if editing == nil { statusFields }
                }
            }

            if let summary = try? draft.resolve(in: calendar, rules: rules) {
                let timing = summary.timing
                Section("Summary") {
                    LabeledContent("Duration", value: minutesText(timing.durationMinutes))
                    LabeledContent("Break") {
                        if summary.paidBreakMinutes > 0 {
                            Text("Paid break · \(minutesText(summary.paidBreakMinutes))")
                        } else if timing.unpaidBreakMinutes > 0 {
                            Text("Unpaid break · \(minutesText(timing.unpaidBreakMinutes))")
                        } else {
                            Text("None")
                        }
                    }
                    if draft.status != .cancelled {
                        LabeledContent("Paid time", value: minutesText(timing.paidMinutes))
                        if let estimate = estimate(for: timing) {
                            LabeledContent(
                                "Estimated gross",
                                value: estimate.pay.gross.formatted(
                                    .currency(code: estimate.code).locale(locale)))
                            if let net = estimate.pay.net {
                                LabeledContent(
                                    "Estimated net",
                                    value: net.formatted(
                                        .currency(code: estimate.code).locale(locale)))
                            }
                        }
                    }
                }
                if draft.status != .cancelled {
                    let gap = shortTravelGap(for: timing)
                    if gap != nil || hasAnotherEmployer(for: timing) {
                        Section {
                            if let gap {
                                Label(
                                    "Time between employers: \(minutesText(gap))",
                                    systemImage: "exclamationmark.triangle")
                            } else {
                                Label(
                                    "Two employers on the same day",
                                    systemImage: "info.circle")
                            }
                        }
                    }
                }
            }
            if let editing {
                Section {
                    NavigationLink("Shift pay additions") { ShiftPayAdditionsView(shift: editing) }
                }
                Section {
                    Button("Delete shift", role: .destructive) {
                        confirmsDeletion = true
                    }
                }
            }
        }
        .nummusCanvas()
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
        .alert("Could not update shift", isPresented: hasError) {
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
        .alert("Delete this shift?", isPresented: $confirmsDeletion) {
            Button("Cancel", role: .cancel) {}
            Button("Delete shift", role: .destructive, action: deleteShift)
        } message: {
            Text(
                "This shift will be removed from the calendar and its hours will be removed from your totals."
            )
        }
    }

    private var hasError: Binding<Bool> {
        Binding(get: { error != nil }, set: { if !$0 { error = nil } })
    }

    private var hasOverlap: Binding<Bool> {
        Binding(get: { overlapNames != nil }, set: { if !$0 { overlapNames = nil } })
    }

    private var rules: [BreakRule] {
        employerBreakRules.filter { $0.employerID == draft.employerID }.compactMap(\.rule)
    }

    private func estimate(for timing: ShiftTiming) -> (pay: PayEstimate, code: String)? {
        let terms = employers.first { $0.id == draft.employerID }?.termsEffective(at: timing.start)
        if let editing,
            editing.keepsPaySnapshot(
                employerID: draft.employerID, start: timing.start, calendar: calendar)
        {
            guard let rate = editing.hourlyRate, let code = editing.currencyCode,
                let gross = timing.grossEstimate(hourlyRate: rate)
            else { return nil }
            return (
                PayEstimate(gross: gross, deductionPercentage: deduction(for: .shift(editing.id))),
                code
            )
        }
        guard let terms, let gross = timing.grossEstimate(hourlyRate: terms.hourlyRate) else {
            return nil
        }
        return (
            PayEstimate(gross: gross, deductionPercentage: deduction(for: .terms(terms.id))),
            terms.currencyCode
        )
    }

    private func deduction(for owner: EstimatedDeduction.Owner) -> Decimal? {
        deductions.first { $0.key == owner.key }?.percentage
    }

    private func deleteShift() {
        guard let editing else { return }
        do {
            try editing.delete(in: modelContext)
            dismiss()
        } catch {
            self.error = "Nummus could not delete this shift. Try again."
        }
    }

    @ViewBuilder
    private func repeatedTimePicker(
        _ title: LocalizedStringKey, date: Binding<Date>, confirmed: Binding<Date?>
    ) -> some View {
        let options = occurrences(of: date.wrappedValue)
        if options.count == 2 {
            Picker(
                title,
                selection: Binding(
                    get: {
                        confirmed.wrappedValue == date.wrappedValue ? confirmed.wrappedValue : nil
                    },
                    set: { choice in
                        confirmed.wrappedValue = choice
                        if let choice { date.wrappedValue = choice }
                    }
                )
            ) {
                Text("Choose occurrence").tag(Date?.none)
                Text("First occurrence").tag(Optional(options[0]))
                Text("Second occurrence").tag(Optional(options[1]))
            }
            Text("The clock shows this time twice because of the time change.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func occurrences(of date: Date) -> [Date] {
        ShiftCivilTime.occurrences(of: date, on: date, in: calendar)
    }

    private func shortTravelGap(for timing: ShiftTiming) -> Int? {
        guard travelGap > 0 else { return nil }
        return otherShifts.compactMap { shift -> Int? in
            guard shift.status != .cancelled, shift.employerID != draft.employerID,
                let other = shift.timing, let gap = timing.gapMinutes(to: other), gap < travelGap
            else { return nil }
            return gap
        }.min()
    }

    private func hasAnotherEmployer(for timing: ShiftTiming) -> Bool {
        guard let lastDay = calendar.dateInterval(of: .day, for: timing.end.addingTimeInterval(-1))
        else { return false }
        let days = DateInterval(start: calendar.startOfDay(for: timing.start), end: lastDay.end)
        return otherShifts.contains { shift in
            shift.status != .cancelled && shift.employerID != draft.employerID
                && shift.timing?.touches(days) == true
        }
    }

    private func save(allowOverlap: Bool = false) {
        guard occurrences(of: draft.start).count != 2 || confirmedStart == draft.start,
            occurrences(of: draft.end).count != 2 || confirmedEnd == draft.end
        else {
            error = "Choose which occurrence to use for the repeated shift time."
            return
        }
        do {
            guard let employer = employers.first(where: { $0.id == draft.employerID }) else {
                throw ShiftDraftError.archivedEmployer
            }
            let start = try draft.save(
                employer: employer, editing: editing, calendar: calendar,
                rules: rules, allowOverlap: allowOverlap,
                in: modelContext)
            onSave(start)
            dismiss()
        } catch ShiftDraftError.overlap(let ids) {
            let names = Set(
                otherShifts.filter { ids.contains($0.employerID) }.map { shift in
                    employers.first(where: { $0.id == shift.employerID })?.name
                        ?? NummusLanguage.text("another employer")
                })
            overlapNames = names.sorted().formatted(.list(type: .and))
        } catch ShiftDraftError.duplicate {
            error = "A shift already exists for this employer and these times."
        } catch ShiftTimingError.invalidDuration {
            error = "Choose an end date and time after the start."
        } catch ShiftTimingError.invalidBreak {
            error = "Enter a break in whole minutes between zero and the shift duration."
        } catch ShiftDraftError.additionsRequireOriginalTerms {
            error =
                "Remove the pay additions before changing the employer or currency of this shift."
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
        .units(allowed: [.hours, .minutes], width: .abbreviated)
            .locale(NummusLanguage.current.locale))
}
