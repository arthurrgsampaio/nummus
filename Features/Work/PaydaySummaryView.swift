import SwiftData
import SwiftUI

struct PaydaySummaryView: View {
    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Query private var schedules: [EmployerPayrollSchedule]
    @Query private var revisions: [PayrollScheduleRevision]
    @Query private var dateOverrides: [PaymentDateOverride]
    @Query private var periods: [PayrollPeriod]
    @Query private var assignments: [PayrollPeriodShift]
    @Query private var receipts: [PayrollReceipt]
    @Query private var links: [PayrollPeriodReceipt]
    @Query private var shifts: [ShiftRecord]
    @Query private var deductions: [EstimatedDeduction]
    @Query private var premiums: [ShiftPayAddition]

    let date: Date
    let employerID: UUID?

    var body: some View {
        DisclosureGroup("Earnings by payday") {
            summary(.weekOfYear, title: "Selected week")
            summary(.month, title: "Selected month")
            Text(
                "Forecasts follow each employer's payday. Shifts spanning an unsaved cutoff need review in Pay periods."
            )
            .font(.footnote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func summary(_ component: Calendar.Component, title: LocalizedStringKey) -> some View {
        if let range = calendar.dateInterval(of: component, for: date) {
            Text(title).font(.subheadline.bold()).accessibilityAddTraits(.isHeader)
            let zone = calendar.timeZone
            let window = DateInterval(
                start: LedgerDates.today(in: zone, now: range.start),
                end: LedgerDates.today(in: zone, now: range.end))
            if let forecast = try? PaydayForecast(
                window: window, today: LedgerDates.today(in: zone), employerID: employerID,
                schedules: schedules, periods: periods, assignments: assignments,
                receipts: receipts,
                links: links, shifts: shifts, deductions: deductions, premiums: premiums,
                revisions: revisions, overrides: dateOverrides)
            {
                if forecast.totals.isEmpty {
                    Text("No pay recorded or expected").foregroundStyle(.secondary)
                }
                ForEach(forecast.totals) { item in
                    LabeledContent(label(item.kind), value: item.amount.displayText(locale: locale))
                }
            } else {
                Text("Payday totals unavailable")
            }
        }
    }

    private func label(_ kind: PaydayForecast.Kind) -> LocalizedStringKey {
        switch kind {
        case .received: "Net received"
        case .expectedNet: "Expected net still due"
        case .expectedGross: "Estimated gross without net estimate"
        }
    }
}
