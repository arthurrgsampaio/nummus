import Foundation
import NummusCore

struct PaymentAgenda {
    struct Entry: Identifiable {
        let payment: ForecastPayment
        let employerID: UUID?
        let periodID: UUID?
        let expectationID: UUID?
        var id: String { payment.id }
    }

    let entries: [Entry]

    @MainActor
    init(
        window: DateInterval, today: Date, schedules: [EmployerPayrollSchedule],
        revisions: [PayrollScheduleRevision], periods: [PayrollPeriod],
        assignments: [PayrollPeriodShift],
        receipts: [PayrollReceipt], links: [PayrollPeriodReceipt], shifts: [ShiftRecord],
        deductions: [EstimatedDeduction], premiums: [ShiftPayAddition], employers: [Employer],
        accounts: [CashAccount], expectations: [ExpectedIncome],
        overrides: [PaymentDateOverride] = [],
        incomeParts: [ExpectedIncomePart] = [], unavailableAccounts: Set<UUID> = []
    ) throws {
        func includes(_ day: Date) -> Bool { window.start <= day && day < window.end }
        func employerName(_ id: UUID) -> String {
            employers.first { $0.id == id }?.name ?? NummusLanguage.text("Payroll")
        }

        let saved = periods.filter { $0.cancelledAt == nil }
        let overrideByID = Dictionary(
            uniqueKeysWithValues: overrides.map { ($0.paymentID, $0.day) })
        let assignedIDs = Set(assignments.map(\.shiftID))
        let scheduledIDs = Set(shifts.filter { $0.status == .scheduled }.map(\.id))
        let periodsWithScheduledShifts = Set(
            assignments.filter {
                scheduledIDs.contains($0.shiftID)
            }.map(\.periodID))
        var result: [Entry] = []
        for period in saved {
            let id = "payroll.\(period.id)"
            let payday = overrideByID[id] ?? period.payday
            guard includes(payday) else { continue }
            guard let currency = period.currency else { continue }
            let actual = PayrollPeriods.received(for: period, links: links, receipts: receipts)
            let paid = try Money.total(
                minorUnits: actual.map { $0.receipt.net }, currency: currency)
            result.append(
                Entry(
                    payment: ForecastPayment(
                        id: id, source: employerName(period.employerID),
                        accountID: period.accountID.flatMap {
                            unavailableAccounts.contains($0) ? nil : $0
                        }, payday: payday,
                        workedFrom: period.start, workedThrough: period.cutoff,
                        gross: Money(minorUnits: period.gross, currency: currency),
                        net: period.expectedNet.map { Money(minorUnits: $0, currency: currency) },
                        received: paid, closed: actual.contains { $0.link.isFinal },
                        includesScheduledShifts: periodsWithScheduledShifts.contains(period.id)),
                    employerID: period.employerID, periodID: period.id, expectationID: nil))
        }

        let employerIDs = Set(schedules.map(\.employerID) + revisions.map(\.employerID))
        let calendar = LedgerDates.calendar
        let movedCutoffs = overrides.reduce(into: [UUID: Set<Date>]()) { dates, move in
            guard includes(move.day) else { return }
            let parts = move.paymentID.split(separator: ".")
            guard parts.count == 4, parts[0] == "generated",
                let employer = UUID(uuidString: String(parts[1])), let seconds = Int64(parts[2])
            else { return }
            dates[employer, default: []].insert(Date(timeIntervalSince1970: Double(seconds)))
        }
        for employerID in employerIDs {
            let history = revisions.filter { $0.employerID == employerID }.sorted {
                $0.effectiveDay < $1.effectiveDay
            }
            let legacy = schedules.first { $0.employerID == employerID }
            let choices =
                (legacy.map { [($0.calendarRules, nil as PayrollScheduleRevision?)] } ?? [])
                + history.map { ($0.rules, Optional($0)) }
            let eligible = shifts.filter {
                $0.employerID == employerID && $0.status != .cancelled
                    && !assignedIDs.contains($0.id)
            }
            for (rules, revision) in choices {
                let moved = movedCutoffs[employerID, default: []].flatMap { day in
                    rules.periods(
                        cutoffsIn: DateInterval(start: day, duration: 86_400), calendar: calendar)
                }
                var seen = Set<Date>()
                for period in rules.periods(paidIn: window, calendar: calendar) + moved
                where seen.insert(period.cutoff).inserted {
                    let applicable = history.last { $0.effectiveDay <= period.cutoff }
                    let hasEarlierRule = legacy != nil || revision?.id != history.first?.id
                    guard applicable?.id == revision?.id,
                        revision.map({ !hasEarlierRule || $0.effectiveDay <= period.start })
                            ?? true,
                        !periods.contains(where: {
                            $0.employerID == employerID && $0.start <= period.cutoff
                                && period.start <= $0.cutoff
                        }),
                        !receipts.contains(where: {
                            $0.wasReceived && $0.employerID == employerID
                                && ($0.receivedDay == period.payday
                                    || ($0.periodStart == period.start
                                        && $0.periodEnd == period.cutoff))
                        })
                    else { continue }
                    let matched = eligible.filter { shift in
                        let zone = TimeZone(identifier: shift.timeZoneIdentifier) ?? .gmt
                        let start = LedgerDates.today(in: zone, now: shift.start)
                        let end = LedgerDates.today(in: zone, now: shift.end.addingTimeInterval(-1))
                        return period.start <= start && end <= period.cutoff
                    }
                    for (code, group) in Dictionary(grouping: matched, by: \.currencyCode) {
                        guard let code, let currency = Currency(rawValue: code) else { continue }
                        let estimate = try PayrollPeriodEstimate(
                            shifts: group, deductions: deductions, currency: currency, addition: 0,
                            premiums: premiums)
                        let accountID = accounts.first {
                            $0.id == revision?.accountID && $0.currency == currency
                                && !unavailableAccounts.contains($0.id)
                        }?.id
                        let identifier =
                            "generated.\(employerID).\(Int64(period.cutoff.timeIntervalSince1970)).\(code)"
                        let payday = overrideByID[identifier] ?? period.payday
                        guard includes(payday) else { continue }
                        result.append(
                            Entry(
                                payment: ForecastPayment(
                                    id: identifier, source: employerName(employerID),
                                    accountID: accountID,
                                    payday: payday, workedFrom: period.start,
                                    workedThrough: period.cutoff,
                                    gross: Money(minorUnits: estimate.gross, currency: currency),
                                    net: estimate.net.map {
                                        Money(minorUnits: $0, currency: currency)
                                    },
                                    received: Money(minorUnits: 0, currency: currency),
                                    includesScheduledShifts: group.contains {
                                        $0.status == .scheduled
                                    }),
                                employerID: employerID, periodID: nil, expectationID: nil))
                    }
                }
            }
        }

        for expectation in expectations where expectation.isOpen {
            let id = "income.\(expectation.id)"
            let payday = overrideByID[id] ?? expectation.dueDay
            guard payday.map(includes) ?? true,
                let currency = accounts.first(where: { $0.id == expectation.accountID })?.currency
            else { continue }
            let received = try Money.total(
                minorUnits: incomeParts.filter {
                    $0.expectationID == expectation.id && $0.reversedAt == nil
                }.map(\.amount), currency: currency)
            result.append(
                Entry(
                    payment: ForecastPayment(
                        id: id, source: expectation.name,
                        accountID: unavailableAccounts.contains(expectation.accountID)
                            ? nil : expectation.accountID, payday: payday,
                        net: Money(minorUnits: expectation.amount, currency: currency),
                        received: received),
                    employerID: nil, periodID: nil, expectationID: expectation.id))
        }

        entries = result.sorted {
            ($0.payment.payday ?? .distantFuture, $0.payment.source, $0.id)
                < ($1.payment.payday ?? .distantFuture, $1.payment.source, $1.id)
        }
    }

    func cashReceipts(from today: Date, accountID: UUID? = nil) -> [BillCashFlow.Receipt] {
        entries.compactMap { entry in
            let payment = entry.payment
            guard let id = payment.accountID, accountID == nil || id == accountID,
                let payday = payment.payday, payday >= today,
                let amount = try? payment.outstanding(), amount.minorUnits > 0
            else { return nil }
            return BillCashFlow.Receipt(
                id: payment.id, name: payment.source, accountID: id, dueDay: payday,
                amount: amount.minorUnits)
        }
    }
}

struct PaydayForecast {
    enum Kind: String, CaseIterable {
        case received, expectedNet, expectedGross
    }

    struct Total: Identifiable {
        let kind: Kind
        let amount: Money
        var id: String { kind.rawValue + amount.currency.rawValue }
    }

    let totals: [Total]

    @MainActor
    init(
        window: DateInterval, today: Date, employerID: UUID?, schedules: [EmployerPayrollSchedule],
        periods: [PayrollPeriod], assignments: [PayrollPeriodShift], receipts: [PayrollReceipt],
        links: [PayrollPeriodReceipt], shifts: [ShiftRecord], deductions: [EstimatedDeduction],
        premiums: [ShiftPayAddition], revisions: [PayrollScheduleRevision] = [],
        overrides: [PaymentDateOverride] = []
    ) throws {
        let agenda = try PaymentAgenda(
            window: window, today: today, schedules: schedules, revisions: revisions,
            periods: periods,
            assignments: assignments, receipts: receipts, links: links, shifts: shifts,
            deductions: deductions,
            premiums: premiums, employers: [], accounts: [], expectations: [], overrides: overrides)
        var amounts: [Kind: [Money]] = [:]
        for receipt in receipts
        where receipt.wasReceived && window.start <= receipt.receivedDay
            && receipt.receivedDay < window.end
            && (employerID == nil || receipt.employerID == employerID)
        {
            if let currency = receipt.currency {
                amounts[.received, default: []].append(
                    Money(minorUnits: receipt.net, currency: currency))
            }
        }
        for entry in agenda.entries where employerID == nil || entry.employerID == employerID {
            let payment = entry.payment
            if let open = try payment.outstanding(), open.minorUnits > 0 {
                amounts[.expectedNet, default: []].append(open)
            } else if payment.net == nil, !payment.closed, payment.received.minorUnits == 0,
                let gross = payment.gross
            {
                amounts[.expectedGross, default: []].append(gross)
            }
        }
        totals = try Kind.allCases.flatMap { kind -> [Total] in
            let byCurrency = Dictionary(grouping: amounts[kind] ?? [], by: \.currency)
            return try byCurrency.keys.sorted { $0.rawValue < $1.rawValue }.map { currency in
                Total(
                    kind: kind,
                    amount: try Money.total(
                        minorUnits: (byCurrency[currency] ?? []).map(\.minorUnits),
                        currency: currency))
            }
        }
    }
}
