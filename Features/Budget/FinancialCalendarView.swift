import NummusCore
import SwiftData
import SwiftUI

struct FinancialCalendarView: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var context
    private var sources = PaymentAgendaSources()
    @State private var moveDate = Date.now
    @State private var moving: PaymentAgenda.Entry?
    @State private var error: LocalizedStringKey?

    let window: DateInterval
    let today: Date
    let bills: [BillOccurrence]

    init(window: DateInterval, today: Date, bills: [BillOccurrence] = []) {
        self.window = window
        self.today = today
        self.bills = bills
    }

    var body: some View {
        List {
            if let agenda = sources.agenda(from: window.start, until: window.end, today: today) {
                let dated = Dictionary(
                    grouping: agenda.entries.compactMap { entry in
                        entry.payment.payday.map { DayEntry(day: $0, entry: entry) }
                    }, by: \.day)
                let due = Dictionary(
                    grouping: bills.filter { $0.isOpen && contains($0.day) }, by: \.day)
                let days = Set(dated.keys).union(due.keys).sorted()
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

    private func contains(_ day: Date) -> Bool { window.start <= day && day < window.end }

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
                paymentRow(entry.payment)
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
                paymentRow(entry.payment)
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
                paymentRow(entry.payment)
            }
        } else {
            paymentRow(entry.payment)
        }
    }

    private func paymentRow(_ item: ForecastPayment) -> some View {
        let status = item.status(asOf: today)
        let theme = NummusTheme(colorScheme: colorScheme)
        return VStack(alignment: .leading, spacing: 5) {
            LabeledContent(item.source) {
                if let remaining = try? item.outstanding() {
                    Text(remaining.displayText(locale: locale)).monospacedDigit()
                } else if item.closed {
                    Text(item.received.displayText(locale: locale)).monospacedDigit()
                }
            }
            if let gross = item.gross {
                LabeledContent("Estimated gross", value: gross.displayText(locale: locale))
            }
            if let net = item.net {
                LabeledContent("Estimated net", value: net.displayText(locale: locale))
            } else if item.gross != nil {
                Text("Net estimate unavailable").foregroundStyle(.secondary)
            }
            if let start = item.workedFrom, let end = item.workedThrough {
                Text("\(start.formatted(dateStyle)) – \(end.formatted(dateStyle))")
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
            if item.accountID == nil, !item.closed {
                Text("No destination").foregroundStyle(.secondary)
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
