import NummusCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct WorkActivity {
    struct Estimate {
        let gross: Decimal
        let net: Decimal?
    }

    let duration: Int
    let paid: Int
    let estimates: [Currency: Estimate]
    let missingRates: Int

    init(
        shifts: [ShiftRecord], deductions: [EstimatedDeduction], window: DateInterval,
        status: ShiftStatus
    ) {
        let byKey = Dictionary(uniqueKeysWithValues: deductions.map { ($0.key, $0.percentage) })
        var duration = 0
        var paid = 0
        var missing = 0
        var totals: [Currency: Estimate] = [:]
        for shift in shifts where shift.status == status {
            guard let timing = shift.timing, timing.touches(window) else { continue }
            let minutes = timing.paidMinutes(in: window)
            duration += timing.durationMinutes(in: window)
            paid += minutes
            guard let rate = shift.hourlyRate, let code = shift.currencyCode,
                let currency = Currency(rawValue: code)
            else {
                missing += 1
                continue
            }
            let gross = rate * Decimal(minutes) / 60
            let estimate = PayEstimate(
                gross: gross,
                deductionPercentage: byKey[EstimatedDeduction.Owner.shift(shift.id).key])
            if let previous = totals[currency] {
                let net = previous.net.flatMap { value in estimate.net.map { value + $0 } }
                totals[currency] = Estimate(gross: previous.gross + gross, net: net)
            } else {
                totals[currency] = Estimate(gross: gross, net: estimate.net)
            }
        }
        self.duration = duration
        self.paid = paid
        estimates = totals
        missingRates = missing
    }
}

struct WorkHistoryView: View {
    private enum Period: CaseIterable {
        case month, year
        var component: Calendar.Component { self == .month ? .month : .year }
        var title: LocalizedStringKey { self == .month ? "Month" : "Year" }
    }

    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var shifts: [ShiftRecord]
    @Query private var deductions: [EstimatedDeduction]
    @State private var date: Date
    @State private var period: Period = .month
    @State private var employerID: UUID?
    @State private var document: CSVReportDocument?
    @State private var confirmsExport = false
    @State private var exports = false
    @State private var exportFailed = false

    init(date: Date, employerID: UUID?) {
        _date = State(initialValue: date)
        _employerID = State(initialValue: employerID)
    }

    var body: some View {
        List {
            Section {
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                HStack {
                    Text(periodName).font(.headline)
                    Spacer()
                    periodButton(-1)
                    periodButton(1)
                }
                if employers.count > 1 {
                    Picker("Employer", selection: $employerID) {
                        Text("All employers").tag(UUID?.none)
                        ForEach(employers) { employer in
                            EmployerIdentityLabel(employer: employer).tag(Optional(employer.id))
                        }
                    }
                }
            }

            if let window = calendar.dateInterval(of: period.component, for: date) {
                let visible = shifts.filter { employerID == nil || $0.employerID == employerID }
                report("Completed shifts", shifts: visible, window: window, status: .completed)
                report("Scheduled shifts", shifts: visible, window: window, status: .scheduled)
                NavigationLink("Payroll history") {
                    PayrollHistoryView(
                        window: DateInterval(
                            start: LedgerDates.today(in: calendar.timeZone, now: window.start),
                            end: LedgerDates.today(in: calendar.timeZone, now: window.end)),
                        employerID: employerID)
                }
                if visible.contains(where: {
                    $0.timing?.touches(window) == true && $0.status != .cancelled
                }) {
                    Button {
                        document = CSVReportDocument(csv: csv(shifts: visible, window: window))
                        confirmsExport = true
                    } label: {
                        Label("Export CSV", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .navigationTitle("Work history")
        .alert("Export unencrypted CSV?", isPresented: $confirmsExport) {
            Button("Cancel", role: .cancel) {}
            Button("Export CSV") { exports = true }
        } message: {
            Text("The file contains work and pay information. Save it somewhere private.")
        }
        .fileExporter(
            isPresented: $exports, document: document, contentType: .commaSeparatedText,
            defaultFilename: "Nummus work report"
        ) { result in
            if case .failure = result { exportFailed = true }
        }
        .alert("Could not export Work report", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func report(
        _ title: LocalizedStringKey, shifts: [ShiftRecord], window: DateInterval,
        status: ShiftStatus
    ) -> some View {
        let activity = WorkActivity(
            shifts: shifts, deductions: deductions, window: window, status: status)
        return Section {
            LabeledContent("Duration", value: minutesText(activity.duration))
            LabeledContent("Paid time", value: minutesText(activity.paid))
            ForEach(activity.estimates.keys.sorted { $0.rawValue < $1.rawValue }, id: \.self) {
                currency in
                if let estimate = activity.estimates[currency] {
                    let style = Decimal.FormatStyle.Currency(
                        code: currency.rawValue, locale: locale)
                    LabeledContent("Estimated gross", value: estimate.gross.formatted(style))
                    if let net = estimate.net {
                        LabeledContent("Estimated net", value: net.formatted(style))
                    } else {
                        Text("Net estimate unavailable in \(currency.rawValue)").foregroundStyle(
                            .secondary)
                    }
                }
            }
            if activity.missingRates > 0 {
                Text("Some shifts have no saved pay rate. Estimates are incomplete.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(title)
        } footer: {
            Text("Time is allocated across calendar boundaries. Pay figures use saved shift terms.")
        }
    }

    private func csv(shifts: [ShiftRecord], window: DateInterval) -> String {
        let invariant = Locale(identifier: "en_US_POSIX")
        let format = Decimal.FormatStyle(locale: invariant).grouping(.never).precision(
            .fractionLength(0...8))
        let rows = [ShiftStatus.completed, .scheduled].flatMap { status -> [String] in
            let totals = WorkActivity(
                shifts: shifts, deductions: deductions, window: window, status: status)
            let prefix = [status.rawValue, String(totals.duration), String(totals.paid)]
            let reports = totals.estimates.keys.sorted { $0.rawValue < $1.rawValue }.compactMap {
                currency -> String? in
                guard let estimate = totals.estimates[currency] else { return nil }
                return [
                    status.rawValue, "", "", currency.rawValue, estimate.gross.formatted(format),
                    estimate.net.map { $0.formatted(format) } ?? "",
                ].joined(separator: ",")
            }
            return [(prefix + ["", "", ""]).joined(separator: ",")] + reports
        }
        return
            ([
                "status,combined_duration_minutes,combined_paid_minutes,currency,estimated_gross,estimated_net"
            ] + rows)
            .joined(separator: "\r\n") + "\r\n"
    }

    private var periodName: String {
        let format = Date.FormatStyle(
            locale: locale, calendar: calendar, timeZone: calendar.timeZone
        ).year()
        return date.formatted(period == .month ? format.month(.wide) : format)
    }

    private func periodButton(_ offset: Int) -> some View {
        Button {
            let start = calendar.dateInterval(of: period.component, for: date)?.start ?? date
            if let next = calendar.date(byAdding: period.component, value: offset, to: start) {
                date = next
            }
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right").frame(
                width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(offset < 0 ? "Previous period" : "Next period")
    }
}
