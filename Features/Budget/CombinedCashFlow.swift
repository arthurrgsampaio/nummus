import Charts
import NummusCore
import SwiftUI

struct CombinedCashFlow {
    struct AccountFlow {
        let account: CashAccount
        let opening: Money
        let flow: BillCashFlow
    }

    let currency: Currency
    let opening: Money
    let points: [BillCashFlow.Point]
    let accounts: [AccountFlow]

    init(currency: Currency, accounts: [AccountFlow]) throws {
        self.currency = currency
        self.accounts = accounts.filter { $0.opening.currency == currency }
        opening = try Money.total(
            minorUnits: self.accounts.map(\.opening.minorUnits), currency: currency)
        let grouped = Dictionary(grouping: self.accounts.flatMap(\.flow.points), by: \.day)
        points = try grouped.keys.sorted().map { day in
            let values = grouped[day] ?? []
            return try BillCashFlow.Point(
                day: day,
                unreserved: Money.total(
                    minorUnits: values.map(\.unreserved.minorUnits), currency: currency),
                lowest: Money.total(minorUnits: values.map(\.lowest.minorUnits), currency: currency)
            )
        }
    }

    var atRisk: [AccountFlow] {
        accounts.filter { $0.flow.firstShortfall != nil }
    }
}

struct CombinedCashFlowSection: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme

    let summary: CombinedCashFlow

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let date = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        Section {
            LabeledContent("Unreserved today", value: summary.opening.displayText(locale: locale))
            if let closing = summary.points.last {
                LabeledContent(
                    "Projected on \(closing.day.formatted(date))",
                    value: closing.unreserved.displayText(locale: locale))
            }
            CashFlowChart(points: summary.points)
            ForEach(summary.atRisk, id: \.account.id) { item in
                if let shortfall = item.flow.firstShortfall {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(item.account.name, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(theme.warning)
                        LabeledContent("First shortfall", value: shortfall.day.formatted(date))
                        LabeledContent(
                            "Projected balance", value: shortfall.lowest.displayText(locale: locale)
                        )
                    }
                }
            }
        } header: {
            Text(summary.currency.rawValue)
        } footer: {
            Text("Accounts are grouped by currency. Each account keeps its own shortfall warning.")
        }
    }
}

struct CashFlowChart: View {
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme

    let points: [BillCashFlow.Point]

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let date = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        Chart {
            RuleMark(y: .value("Zero", 0.0))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(dash: [4, 4]))
                .accessibilityHidden(true)
            ForEach(points) { point in
                LineMark(
                    x: .value("Day", point.day),
                    y: .value(
                        "Unreserved",
                        NSDecimalNumber(decimal: point.unreserved.majorUnits).doubleValue)
                )
                .interpolationMethod(.stepEnd)
                .foregroundStyle(theme.accent)
                .accessibilityLabel(point.day.formatted(date))
                .accessibilityValue(point.unreserved.displayText(locale: locale))
            }
        }
        .frame(minHeight: 140)
    }
}
