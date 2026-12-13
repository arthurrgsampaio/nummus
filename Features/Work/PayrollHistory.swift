import Foundation
import NummusCore

struct PayrollHistory {
    struct Line {
        let metric: Metric
        let amount: Money
    }

    struct Adjustment: Identifiable {
        let name: String
        let amount: Money
        var id: String { name }
    }

    enum Metric: String {
        case receivedNet, receivedGross, paye, usc, prsi, otherDeductions
        case closedExpectedNet, closedReceivedNet, closedExpectedGross, closedReceivedGross
        case difference, unexplained
    }

    let currency: Currency
    let window: DateInterval
    let receiptCount: Int
    let comparedPeriods: Int
    let lines: [Line]
    let hours: Int?
    let effectiveRate: Decimal?
    let adjustments: [Adjustment]

    init(
        currency: Currency, window: DateInterval, employerID: UUID?, periods: [PayrollPeriod],
        receipts: [PayrollReceipt], links: [PayrollPeriodReceipt], adjustments: [PayrollAdjustment],
        hours: [PayrollReceiptHours], entries: [LedgerEntry]
    ) throws {
        self.currency = currency
        self.window = window
        func contains(_ day: Date) -> Bool { window.start <= day && day < window.end }
        func sum(_ amounts: [Int64]) throws -> Money {
            try Money.total(minorUnits: amounts, currency: currency)
        }

        let postedIDs = Set(entries.filter { $0.reversedAt == nil && $0.kind == .income }.map(\.id))
        let eligible = receipts.filter {
            $0.wasReceived && $0.currency == currency
                && (employerID == nil || employerID == $0.employerID)
                && $0.ledgerID.map(postedIDs.contains) == true
        }
        let received = eligible.filter { contains($0.receivedDay) }
        receiptCount = received.count
        let net = try sum(received.map(\.net))
        var lines: [Line] = []
        if !received.isEmpty { lines.append(Line(metric: .receivedNet, amount: net)) }

        let fields: [(Metric, KeyPath<PayrollReceipt, Int64?>)] = [
            (.receivedGross, \.gross), (.paye, \.paye), (.usc, \.usc), (.prsi, \.prsi),
            (.otherDeductions, \.otherDeductions),
        ]
        for (metric, field) in fields where !received.isEmpty {
            let values = received.compactMap { $0[keyPath: field] }
            if values.count == received.count {
                lines.append(Line(metric: metric, amount: try sum(values)))
            }
        }

        let receivedHours = PayrollReceiptHours.total(for: received, recorded: hours)
        self.hours = receivedHours
        effectiveRate = receivedHours.flatMap { minutes in
            minutes > 0 ? net.majorUnits * 60 / Decimal(minutes) : nil
        }

        let byReceipt = Dictionary(uniqueKeysWithValues: eligible.map { ($0.id, $0) })
        let byPeriod = Dictionary(grouping: links, by: \.periodID)
        var expected: [Int64] = []
        var actual: [Int64] = []
        var comparedIDs = Set<UUID>()
        var grossExpected: [Int64] = []
        var grossReceived: [Int64] = []
        for period in periods where period.cancelledAt == nil && period.currency == currency {
            guard let baseline = period.expectedNet, let group = byPeriod[period.id],
                group.contains(where: {
                    $0.isFinal && byReceipt[$0.receiptID].map { contains($0.receivedDay) } == true
                })
            else { continue }
            expected.append(baseline)
            let posted = group.compactMap { byReceipt[$0.receiptID] }
            actual += posted.map(\.net)
            let gross = posted.compactMap(\.gross)
            if posted.count == gross.count {
                grossExpected.append(period.gross)
                grossReceived += gross
            }
            comparedIDs.insert(period.id)
        }
        comparedPeriods = comparedIDs.count
        let applied = adjustments.filter { $0.affectsNet && comparedIDs.contains($0.periodID) }
        self.adjustments = try Dictionary(grouping: applied, by: \.name)
            .map { name, rows in Adjustment(name: name, amount: try sum(rows.map(\.units))) }
            .sorted { $0.name < $1.name }
        if !comparedIDs.isEmpty {
            let expectedNet = try sum(expected)
            let actualNet = try sum(actual)
            let difference = try actualNet.subtracting(expectedNet)
            let unexplained = try difference.subtracting(sum(applied.map(\.units)))
            lines += [
                Line(metric: .closedExpectedNet, amount: expectedNet),
                Line(metric: .closedReceivedNet, amount: actualNet),
                Line(metric: .difference, amount: difference),
                Line(metric: .unexplained, amount: unexplained),
            ]
            if grossExpected.count == comparedIDs.count {
                lines += [
                    Line(metric: .closedExpectedGross, amount: try sum(grossExpected)),
                    Line(metric: .closedReceivedGross, amount: try sum(grossReceived)),
                ]
            }
        }
        self.lines = lines
    }

    func csv() -> String {
        let locale = Locale(identifier: "en_US_POSIX")
        let format = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateSeparator(
            .dash)
        let columns = [
            window.start.formatted(format), window.end.formatted(format), currency.rawValue,
        ]
        let amounts = lines.map {
            columns + [$0.metric.rawValue, "", $0.amount.entryText(locale: locale), "money"]
        }
        let notes = adjustments.map {
            columns + [
                "netAdjustment", MoneyReport.csvField($0.name),
                $0.amount.entryText(locale: locale), "money",
            ]
        }
        var totals = [
            columns + ["confirmedReceipts", "", String(receiptCount), "count"],
            columns + ["comparedPeriods", "", String(comparedPeriods), "count"],
        ]
        if let hours { totals.append(columns + ["paidTime", "", String(hours), "minutes"]) }
        if let effectiveRate {
            let rate = effectiveRate.formatted(
                Decimal.FormatStyle(locale: locale).grouping(.never).precision(
                    .fractionLength(0...8)))
            totals.append(columns + ["effectiveNetRate", "", rate, "money_per_hour"])
        }
        let rows =
            [["from", "before", "currency", "metric", "detail", "value", "unit"]]
            + amounts + notes + totals
        return rows.map { $0.joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }
}
