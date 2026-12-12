import NummusCore
import SwiftData
import SwiftUI

struct PayPeriodsView: View {
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var schedules: [EmployerPayrollSchedule]
    @Query(sort: \PayrollPeriod.payday, order: .reverse) private var periods: [PayrollPeriod]
    @Query private var links: [PayrollPeriodReceipt]
    @Query private var receipts: [PayrollReceipt]
    @State private var employerID: UUID?

    init(employerID: UUID?) { _employerID = State(initialValue: employerID) }

    var body: some View {
        List {
            if let employer {
                if employers.count > 1 {
                    Picker(
                        "Employer",
                        selection: Binding(
                            get: { employer.id }, set: { employerID = $0 })
                    ) {
                        ForEach(employers) { Text($0.name).tag($0.id) }
                    }
                }
                let schedule = schedules.first { $0.employerID == employer.id }
                let visible = periods.filter { $0.employerID == employer.id }
                Section {
                    NavigationLink("Payroll schedule") {
                        PayrollScheduleForm(employer: employer, schedule: schedule, today: today)
                    }
                    NavigationLink("Add a custom period") {
                        PayrollPeriodEditor(
                            employer: employer, existing: nil, dates: defaultDates, today: today)
                    }
                }

                if let schedule {
                    let last = visible.filter { $0.cancelledAt == nil }.map(\.cutoff).max()
                    let suggestions = schedule.suggestions(around: today, after: last)
                    if !suggestions.isEmpty {
                        Section("Suggested periods") {
                            ForEach(suggestions.prefix(3)) { dates in
                                NavigationLink {
                                    PayrollPeriodEditor(
                                        employer: employer, existing: nil, dates: dates,
                                        today: today)
                                } label: {
                                    dateRow(dates)
                                }
                            }
                        }
                    }
                }
                Section("Saved periods") {
                    if visible.isEmpty { Text("No pay periods yet").foregroundStyle(.secondary) }
                    ForEach(visible) { period in
                        NavigationLink {
                            PayPeriodDetail(period: period, employer: employer, today: today)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                dateRow(period.dates)
                                let paid = PayrollPeriods.received(
                                    for: period, links: links, receipts: receipts)
                                Text(status(for: period, paid: paid.map(\.link)))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                ContentUnavailableView("No employers yet", systemImage: "briefcase")
            }
        }
        .navigationTitle("Pay periods")
        .environment(\.calendar, LedgerDates.calendar)
        .environment(\.timeZone, .gmt)
    }

    private var employer: Employer? { employers.first { $0.id == employerID } ?? employers.first }
    private var today: Date { LedgerDates.today(in: timeZone) }
    private var defaultDates: PayrollPeriodDates {
        let start = LedgerDates.calendar.dateInterval(of: .month, for: today)?.start ?? today
        return PayrollPeriodDates(start: start, cutoff: today, payday: today)
    }

    private func dateRow(_ dates: PayrollPeriodDates) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Payday \(dates.payday.formatted(payPeriodDateStyle.locale(locale)))").font(
                .headline)
            Text(
                "\(dates.start.formatted(payPeriodDateStyle.locale(locale))) – \(dates.cutoff.formatted(payPeriodDateStyle.locale(locale)))"
            )
            .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func status(for period: PayrollPeriod, paid: [PayrollPeriodReceipt])
        -> LocalizedStringKey
    {
        if period.cancelledAt != nil { return "Cancelled" }
        if paid.contains(where: \.isFinal) { return "Received" }
        if !paid.isEmpty {
            return period.payday < today ? "Partially paid · Overdue" : "Partially paid"
        }
        return period.payday < today ? "Overdue" : "Expected"
    }
}
private struct PayrollScheduleForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var cadence: PayrollCadence
    @State private var anchor: Date
    @State private var offset: Int
    @State private var weekend: PayrollWeekendRule
    @State private var error: LocalizedStringKey?

    let employer: Employer
    let schedule: EmployerPayrollSchedule?

    init(employer: Employer, schedule: EmployerPayrollSchedule?, today: Date) {
        self.employer = employer
        self.schedule = schedule
        _cadence = State(initialValue: schedule?.cadence ?? .manual)
        _anchor = State(initialValue: schedule?.cutoffAnchor ?? today)
        _offset = State(initialValue: schedule?.daysToPay ?? 0)
        _weekend = State(initialValue: schedule?.weekend ?? .unchanged)
    }

    var body: some View {
        Form {
            Section {
                Picker("Frequency", selection: $cadence) {
                    Text("Manual").tag(PayrollCadence.manual)
                    Text("Weekly").tag(PayrollCadence.weekly)
                    Text("Every two weeks").tag(PayrollCadence.fortnightly)
                    Text("Monthly").tag(PayrollCadence.monthly)
                }
                if cadence != .manual {
                    DatePicker("Reference cutoff", selection: $anchor, displayedComponents: .date)
                    Stepper("Payday offset: \(offset) days", value: $offset, in: -31...60)
                    Picker("Weekend payday", selection: $weekend) {
                        Text("Keep date").tag(PayrollWeekendRule.unchanged)
                        Text("Previous weekday").tag(PayrollWeekendRule.before)
                        Text("Next weekday").tag(PayrollWeekendRule.after)
                    }
                }
            } footer: {
                Text(
                    "Choose a known cutoff before the first period you want to generate. The offset is measured in calendar days. Review bank holidays and change individual period dates as needed."
                )
            }
        }
        .navigationTitle("Payroll schedule")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        let anchor = LedgerDates.calendar.startOfDay(for: anchor)
        if let schedule {
            schedule.update(
                cadence: cadence, cutoffAnchor: anchor, daysToPay: offset, weekend: weekend)
        } else {
            context.insert(
                EmployerPayrollSchedule(
                    employerID: employer.id, cadence: cadence, cutoffAnchor: anchor,
                    daysToPay: offset, weekend: weekend))
        }
        do {
            try LedgerDraft.commit(in: context)
            dismiss()
        } catch { self.error = LedgerIssue.message(for: error) }
    }
}
struct PayrollPeriodEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var context
    @Query(sort: \ShiftRecord.start) private var shifts: [ShiftRecord]
    @Query private var assignments: [PayrollPeriodShift]
    @Query private var deductions: [EstimatedDeduction]
    @Query private var premiums: [ShiftPayAddition]
    @Query private var periods: [PayrollPeriod]
    @State private var start: Date
    @State private var cutoff: Date
    @State private var payday: Date
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query private var accountArchives: [AccountArchive]
    @State private var currency: Currency
    @State private var accountID: UUID?
    @State private var chosen: Set<UUID> = []
    @State private var addition = ""
    @State private var error: LocalizedStringKey?

    let employer: Employer
    let existing: PayrollPeriod?

    init(employer: Employer, existing: PayrollPeriod?, dates: PayrollPeriodDates, today: Date) {
        self.employer = employer
        self.existing = existing
        _accountID = State(initialValue: existing?.accountID)
        _start = State(initialValue: dates.start)
        _cutoff = State(initialValue: dates.cutoff)
        _payday = State(initialValue: dates.payday)
        let terms = employer.termsEffective(at: today) ?? employer.nextTerms(after: today)
        _currency = State(
            initialValue: existing?.currency ?? terms.flatMap {
                Currency(rawValue: $0.currencyCode)
            } ?? .eur)
    }

    var body: some View {
        Form {
            Section("Dates") {
                DatePicker("Period starts", selection: $start, displayedComponents: .date)
                DatePicker("Cutoff", selection: $cutoff, displayedComponents: .date)
                DatePicker("Payday", selection: $payday, displayedComponents: .date)
                Picker("Currency", selection: $currency) {
                    ForEach(Currency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Forecast destination", selection: $accountID) {
                    Text("No destination").tag(UUID?.none)
                    ForEach(eligibleAccounts) { Text($0.name).tag(Optional($0.id)) }
                }
                if hasGap {
                    Label(
                        "Gap after the previous saved period",
                        systemImage: "exclamationmark.triangle")
                }
            }
            Section {
                ForEach(candidates) { shift in
                    Toggle(isOn: selected(shift.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(
                                shift.start,
                                format: .dateTime.month(.abbreviated).day().hour().minute())
                            Text(shift.status.title).font(.caption).foregroundStyle(.secondary)
                            if touchesButCrossesBoundary(shift) {
                                Text("Crosses a period boundary").font(.caption).foregroundStyle(
                                    .secondary)
                            }
                        }
                    }
                }
                if candidates.isEmpty { Text("No eligible shifts").foregroundStyle(.secondary) }
            } header: {
                Text("Shifts in this forecast")
            } footer: {
                Text(
                    "Review the selected shifts. Shifts that cross a cutoff need an explicit selection to keep the hours with the correct pay period."
                )
            }
            Section("Estimated pay") {
                TextField("Estimated net addition or deduction", text: $addition).keyboardType(
                    .numbersAndPunctuation)
                if let estimate = try? forecast() {
                    LabeledContent("Paid time", value: minutesText(estimate.minutes))
                    LabeledContent("Estimated gross", value: display(estimate.gross))
                    LabeledContent(
                        "Estimated net",
                        value: estimate.net.map(display)
                            ?? NummusLanguage.text("Missing deduction estimate"))
                }
            }
        }
        .navigationTitle(existing == nil ? "Review pay period" : "Revise pay period")
        .onAppear {
            if let existing {
                chosen = Set(assignments.filter { $0.periodID == existing.id }.map(\.shiftID))
                addition = Money(minorUnits: existing.estimatedAddition, currency: currency)
                    .entryText(locale: locale)
            } else {
                chooseContained()
            }
        }
        .onChange(of: start) { chooseContained() }
        .onChange(of: cutoff) { chooseContained() }
        .onChange(of: currency) {
            accountID = nil
            addition = ""
            chooseContained()
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save period", action: save).bold()
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var eligibleAccounts: [CashAccount] {
        let archived = Set(accountArchives.map(\.accountID))
        return accounts.filter {
            $0.currency == currency && (!archived.contains($0.id) || $0.id == existing?.accountID)
        }
    }

    private var candidates: [ShiftRecord] {
        let used = Set(assignments.filter { $0.periodID != existing?.id }.map(\.shiftID))
        let calendar = LedgerDates.calendar
        let lower = calendar.date(byAdding: .day, value: -7, to: start) ?? start
        let upper = calendar.date(byAdding: .day, value: 7, to: cutoff) ?? cutoff
        return shifts.filter { shift in
            guard shift.employerID == employer.id, shift.status != .cancelled,
                shift.currencyCode == currency.rawValue,
                !used.contains(shift.id)
            else { return false }
            let dates = shiftDays(shift)
            return chosen.contains(shift.id) || (dates.0 <= upper && lower <= dates.1)
        }
    }

    private var hasGap: Bool {
        let latest = periods.filter {
            $0.id != existing?.id && $0.employerID == employer.id && $0.cancelledAt == nil
                && $0.cutoff < start
        }
        .map(\.cutoff).max()
        guard let latest, let next = LedgerDates.calendar.date(byAdding: .day, value: 1, to: latest)
        else { return false }
        return next < start
    }

    private func shiftDays(_ shift: ShiftRecord) -> (Date, Date) {
        let zone = TimeZone(identifier: shift.timeZoneIdentifier) ?? .gmt
        return (
            LedgerDates.today(in: zone, now: shift.start),
            LedgerDates.today(in: zone, now: shift.end.addingTimeInterval(-1))
        )
    }

    private func touchesButCrossesBoundary(_ shift: ShiftRecord) -> Bool {
        let dates = shiftDays(shift)
        return dates.0 < start || dates.1 > cutoff
    }

    private func chooseContained() {
        chosen = Set(candidates.filter { !touchesButCrossesBoundary($0) }.map(\.id))
    }

    private func selected(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { chosen.contains(id) },
            set: { include in
                if include { chosen.insert(id) } else { chosen.remove(id) }
            })
    }

    private func display(_ value: Int64) -> String {
        Money(minorUnits: value, currency: currency).displayText(locale: locale)
    }

    private func additionUnits() throws -> Int64 {
        guard !addition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return 0 }
        return try Money(entered: addition, currency: currency, locale: locale).minorUnits
    }

    private func forecast() throws -> PayrollPeriodEstimate {
        try PayrollPeriodEstimate(
            shifts: candidates.filter { chosen.contains($0.id) }, deductions: deductions,
            currency: currency, addition: additionUnits(), premiums: premiums)
    }

    private func save() {
        do {
            try PayrollPeriods.save(
                existing, employer: employer,
                dates: PayrollPeriodDates(start: start, cutoff: cutoff, payday: payday),
                shiftIDs: chosen, currency: currency, addition: additionUnits(),
                accountID: accountID, in: context)
            dismiss()
        } catch { self.error = payPeriodMessage(error) }
    }
}
private let payPeriodDateStyle = Date.FormatStyle(
    date: .abbreviated, time: .omitted, calendar: LedgerDates.calendar, timeZone: .gmt)
func payPeriodMessage(_ error: any Error) -> LocalizedStringKey {
    switch error {
    case PayPeriodIssue.invalidDates: "The cutoff must be on or after the period start."
    case PayPeriodIssue.overlap: "This period overlaps a saved period for this employer."
    case PayPeriodIssue.finalized: "This period already has receipt history and cannot be changed."
    case PayPeriodIssue.ineligibleShift:
        "Check that the shifts have saved pay terms and belong to this employer, currency and period."
    case PayPeriodIssue.invalidDestination: "Choose an active forecast account in this currency."
    case PayPeriodIssue.invalidReceipt:
        "Select an available confirmed receipt for this employer and currency."
    case PayPeriodIssue.installmentExceedsEstimate:
        "Use Final payment to close a period once receipts meet or exceed the estimate."
    default: LedgerIssue.message(for: error)
    }
}
