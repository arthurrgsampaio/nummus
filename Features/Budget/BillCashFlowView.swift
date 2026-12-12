import Charts
import NummusCore
import SwiftUI

struct BillCashFlow {
    struct Point: Identifiable {
        let day: Date
        let unreserved: Money
        var id: Date { day }
    }

    let points: [Point]
    let bills: [BillOccurrence]

    var firstShortfall: Point? { points.first { $0.unreserved.minorUnits < 0 } }

    init(account: CashAccount, opening: Money, pending: [BillOccurrence], today: Date, end: Date)
        throws
    {
        let calendar = LedgerDates.calendar
        bills = pending.filter { $0.plan.accountID == account.id && $0.isOpen && $0.day < end }
        let byDay = Dictionary(grouping: bills) { max(today, $0.day) }
        var balance = opening
        var timeline: [Point] = []
        var day = today
        while day < end {
            if let due = byDay[day] {
                balance = try Money.total(
                    minorUnits: [balance.minorUnits] + due.map { -$0.amount },
                    currency: balance.currency)
            }
            timeline.append(Point(day: day, unreserved: balance))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        points = timeline
    }
}

struct BillCashFlowView: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedID: UUID?

    let balances: FundBalances
    let pending: [BillOccurrence]
    let today: Date
    let end: Date

    var body: some View {
        List {
            if let account = balances.accounts.first(where: { $0.id == selectedID })
                ?? balances.accounts.first
            {
                Picker(
                    "Account",
                    selection: Binding(
                        get: { selectedID ?? account.id }, set: { selectedID = $0 })
                ) {
                    ForEach(balances.accounts) { Text($0.name).tag($0.id) }
                }
                if let opening = try? balances.snapshot(for: account).unreserved,
                    let flow = try? BillCashFlow(
                        account: account, opening: opening, pending: pending, today: today, end: end
                    ),
                    let closing = flow.points.last
                {
                    forecast(flow, opening: opening, closing: closing)
                } else {
                    Text("Projection unavailable")
                }
            }
        }
        .navigationTitle("Bill cash flow")
    }

    private func forecast(_ flow: BillCashFlow, opening: Money, closing: BillCashFlow.Point)
        -> some View
    {
        let theme = NummusTheme(colorScheme: colorScheme)
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        return Group {
            Section {
                LabeledContent("Unreserved today", value: opening.displayText(locale: locale))
                LabeledContent("Projected on \(closing.day.formatted(style))") {
                    Text(closing.unreserved.displayText(locale: locale)).font(
                        .title2.bold().monospacedDigit())
                }
                if let shortfall = flow.firstShortfall {
                    LabeledContent("First shortfall") {
                        Text(shortfall.day.formatted(style)).foregroundStyle(theme.warning)
                    }
                    LabeledContent(
                        "Projected balance", value: shortfall.unreserved.displayText(locale: locale)
                    )
                }
            } footer: {
                Text(
                    "Includes unpaid bills, with overdue amounts applied today. Future income and variable spending are excluded."
                )
            }
            Section("Daily projection") {
                Chart {
                    RuleMark(y: .value("Zero", 0.0))
                        .foregroundStyle(.secondary)
                        .lineStyle(StrokeStyle(dash: [4, 4]))
                        .accessibilityHidden(true)
                    ForEach(flow.points) { point in
                        LineMark(
                            x: .value("Day", point.day),
                            y: .value(
                                "Unreserved",
                                NSDecimalNumber(decimal: point.unreserved.majorUnits).doubleValue)
                        )
                        .interpolationMethod(.stepEnd)
                        .foregroundStyle(theme.accent)
                        .accessibilityLabel(point.day.formatted(style))
                        .accessibilityValue(point.unreserved.displayText(locale: locale))
                    }
                }
                .frame(minHeight: 160)
            }
            Section("Unpaid bills included") {
                if flow.bills.isEmpty { Text("No unpaid bills").foregroundStyle(.secondary) }
                ForEach(flow.bills) { bill in
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(
                            bill.name,
                            value: Money(minorUnits: bill.amount, currency: opening.currency)
                                .displayText(locale: locale))
                        Text(bill.day.formatted(style)).font(.subheadline).foregroundStyle(
                            .secondary)
                    }
                }
            }
        }
    }
}
