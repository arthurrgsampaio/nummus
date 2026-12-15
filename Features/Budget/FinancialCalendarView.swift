import NummusCore
import SwiftData
import SwiftUI

struct FinancialCalendarView: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var context
    private var planning = PlanningData()
    private var sources: PaymentAgendaSources { planning.payments }
    @State private var date: Date
    @State private var moveDate = Date.now
    @State private var moving: PaymentAgenda.Entry?
    @State private var error: LocalizedStringKey?

    let today: Date

    init(date: Date, today: Date) {
        _date = State(initialValue: date)
        self.today = today
    }

    var body: some View {
        let calendar = LedgerDates.calendar
        let month = calendar.dateInterval(of: .month, for: date)
        List {
            Section {
                HStack {
                    monthButton(-1)
                    Text(date.formatted(monthStyle)).font(.headline)
                        .frame(maxWidth: .infinity)
                    monthButton(1)
                }
            }
            if let month,
                let agenda = sources.agenda(from: month.start, until: month.end, today: today)
            {
                let dated = Dictionary(
                    grouping: agenda.entries.compactMap { entry in
                        entry.payment.payday.map { DayEntry(day: $0, entry: entry) }
                    }, by: \.day)
                let due = Dictionary(
                    grouping: planning.pendingBills(before: month.end).filter {
                        month.start <= $0.day && $0.day < month.end
                    }, by: \.day)
                let days = Set(dated.keys).union(due.keys).sorted()
                monthlyTotals(dated.values.flatMap { $0.map(\.entry.payment) })
                if days.isEmpty && agenda.entries.isEmpty {
                    ContentUnavailableView("No payments in this period", systemImage: "calendar")
                }
                ForEach(days, id: \.self) { day in
                    Section {
                        let entries = dated[day, default: []].map(\.entry)
                        if let totals = try? ForecastPayment.dailyTotals(entries.map(\.payment)) {
                            ForEach(totals, id: \.currency) { amount in
                                LabeledContent(
                                    "Expected that day", value: amount.displayText(locale: locale)
                                )
                                .font(.subheadline.bold())
                            }
                        }
                        ForEach(entries) { entry in paymentLink(entry) }
                        ForEach(due[day, default: []]) { bill in
                            if let currency = sources.accounts.first(where: {
                                $0.id == bill.plan.accountID
                            })?.currency {
                                LabeledContent(
                                    bill.name,
                                    value: Money(minorUnits: -bill.remaining, currency: currency)
                                        .displayText(locale: locale))
                            }
                        }
                    } header: {
                        Text(day.formatted(dateStyle))
                    }
                }
                let undated = agenda.entries.filter { $0.payment.payday == nil }
                if !undated.isEmpty {
                    Section("No payment date") { ForEach(undated) { paymentLink($0) } }
                }
            } else {
                Text("Projection unavailable")
            }
        }
        .navigationTitle("Financial calendar")
        .sheet(item: $moving) { entry in
            NavigationStack {
                Form {
                    DatePicker(
                        "New expected date", selection: $moveDate, in: today...,
                        displayedComponents: .date)
                }
                .environment(\.calendar, LedgerDates.calendar)
                .environment(\.timeZone, .gmt)
                .navigationTitle("Reschedule expected payment")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { moving = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { saveDate(entry) }
                    }
                }
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
        .nummusCanvas()
    }

    private func monthButton(_ offset: Int) -> some View {
        Button {
            if let month = LedgerDates.calendar.dateInterval(of: .month, for: date),
                let next = LedgerDates.calendar.date(
                    byAdding: .month, value: offset, to: month.start)
            {
                date = next
            }
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(offset < 0 ? Text("Previous month") : Text("Next month"))
    }

    @ViewBuilder
    private func monthlyTotals(_ payments: [ForecastPayment]) -> some View {
        let totals = try? ForecastPayment.outstandingTotals(payments)
        let hasUnknown = payments.contains { !$0.closed && $0.net == nil }
        if totals?.isEmpty == false || hasUnknown {
            Section("Expected this month") {
                ForEach(totals ?? [], id: \.currency) { total in
                    LabeledContent(total.currency.rawValue) {
                        Text(total.displayText(locale: locale)).font(
                            .title3.bold().monospacedDigit())
                    }
                }
                if hasUnknown {
                    Text("Payments with unknown net amounts are excluded from totals.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var monthStyle: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: LedgerDates.calendar, timeZone: .gmt)
            .month(.wide).year()
    }

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: LedgerDates.calendar, timeZone: .gmt)
            .weekday(.wide).day().month(.wide).year()
    }

    @ViewBuilder
    private func paymentLink(_ entry: PaymentAgenda.Entry) -> some View {
        if let id = entry.periodID, let period = sources.periods.first(where: { $0.id == id }),
            let employer = sources.employers.first(where: { $0.id == period.employerID })
        {
            NavigationLink {
                PayPeriodDetail(period: period, employer: employer, today: today)
            } label: {
                paymentRow(entry)
            }
            .swipeActions(allowsFullSwipe: false) {
                if !entry.payment.closed {
                    Button("Reschedule", systemImage: "calendar.badge.clock") {
                        moveDate = max(today, entry.payment.payday ?? today)
                        moving = entry
                    }
                }
            }
        } else if let id = entry.expectationID,
            let expected = sources.expectations.first(where: { $0.id == id })
        {
            NavigationLink {
                ExpectedIncomeDetail(
                    entry: expected,
                    account: sources.accounts.first { $0.id == expected.accountID },
                    accounts: sources.activeAccounts, today: today)
            } label: {
                paymentRow(entry)
            }
            .swipeActions(allowsFullSwipe: false) {
                Button("Reschedule", systemImage: "calendar.badge.clock") {
                    moveDate = max(today, entry.payment.payday ?? today)
                    moving = entry
                }
            }
        } else if let employerID = entry.employerID,
            let employer = sources.employers.first(where: { $0.id == employerID }),
            let start = entry.payment.workedFrom, let cutoff = entry.payment.workedThrough,
            let payday = entry.payment.payday
        {
            NavigationLink {
                PayrollPeriodEditor(
                    employer: employer, existing: nil,
                    dates: PayrollPeriodDates(start: start, cutoff: cutoff, payday: payday),
                    today: today, destination: entry.payment.accountID,
                    forecastCurrency: entry.payment.gross?.currency
                )
                .environment(\.calendar, LedgerDates.calendar)
                .environment(\.timeZone, .gmt)
            } label: {
                paymentRow(entry)
            }
            .swipeActions(allowsFullSwipe: false) {
                Button("Reschedule", systemImage: "calendar.badge.clock") {
                    moveDate = max(today, payday)
                    moving = entry
                }
            }
        } else {
            paymentRow(entry)
        }
    }

    private func paymentRow(_ entry: PaymentAgenda.Entry) -> some View {
        let item = entry.payment
        let status = item.status(asOf: today)
        let theme = NummusTheme(colorScheme: colorScheme)
        let employer = sources.employers.first { $0.id == entry.employerID }
        return VStack(alignment: .leading, spacing: 5) {
            AdaptiveMetricRow {
                Label {
                    Text(item.source).font(.headline)
                } icon: {
                    Image(systemName: employer?.iconName ?? "arrow.down.left")
                        .foregroundStyle(
                            employer.flatMap { AccentColor(rawValue: $0.colorKey) }?
                                .color(using: theme) ?? theme.positive)
                }
            } value: {
                if let remaining = try? item.outstanding() {
                    Text(remaining.displayText(locale: locale)).font(.headline.monospacedDigit())
                } else if item.closed {
                    Text(item.received.displayText(locale: locale)).font(
                        .headline.monospacedDigit())
                } else {
                    Text("Net estimate unavailable").foregroundStyle(theme.secondaryText)
                }
            }
            if let gross = item.gross {
                LabeledContent("Estimated gross", value: gross.displayText(locale: locale))
            }
            if let start = item.workedFrom, let end = item.workedThrough {
                Text("\(start.formatted(dateStyle)) ? \(end.formatted(dateStyle))")
            }
            switch status {
            case .received:
                Label(title(status), systemImage: "checkmark.circle").foregroundStyle(
                    theme.positive)
            case .overdue, .partialOverdue:
                Label(title(status), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(theme.warning)
            case .expected, .partial:
                Label(title(status), systemImage: "clock").foregroundStyle(theme.secondaryText)
            }
            if item.includesScheduledShifts, !item.closed {
                Text("Includes scheduled shifts").foregroundStyle(theme.secondaryText)
            }
            if item.accountID == nil, !item.closed {
                Text("No destination").foregroundStyle(theme.secondaryText)
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private func title(_ status: ForecastPayment.Status) -> LocalizedStringKey {
        switch status {
        case .expected: "Expected"
        case .partial: "Partially paid"
        case .received: "Received"
        case .overdue: "Overdue"
        case .partialOverdue: "Partially paid · Overdue"
        }
    }

    private func saveDate(_ entry: PaymentAgenda.Entry) {
        let day = LedgerDates.calendar.startOfDay(for: moveDate)
        if let change = sources.overrides.first(where: { $0.paymentID == entry.id }) {
            change.move(to: day)
        } else {
            context.insert(PaymentDateOverride(paymentID: entry.id, day: day))
        }
        do {
            try LedgerDraft.commit(in: context)
            WorkReminders.updateAfterSave(in: context)
            moving = nil
        } catch { self.error = LedgerIssue.message(for: error) }
    }

    private struct DayEntry {
        let day: Date
        let entry: PaymentAgenda.Entry
    }
}
