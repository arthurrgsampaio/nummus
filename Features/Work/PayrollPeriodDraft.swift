import Foundation
import NummusCore
import SwiftData

struct PayrollPeriodEstimate {
    let currency: Currency
    let minutes: Int
    let gross: Int64
    let net: Int64?
    let addition: Int64

    init(
        shifts: [ShiftRecord], deductions: [EstimatedDeduction], currency: Currency,
        addition: Int64,
        premiums: [ShiftPayAddition] = []
    ) throws {
        let rates = Dictionary(uniqueKeysWithValues: deductions.map { ($0.key, $0.percentage) })
        let byShift = Dictionary(
            grouping: premiums.filter { $0.currencyCode == currency.rawValue }, by: \.shiftID)
        var lines: [PayrollEstimateMath.Line] = []
        var minutes = 0
        for shift in shifts {
            guard shift.status != .cancelled, shift.currencyCode == currency.rawValue,
                let timing = shift.timing, let rate = shift.hourlyRate,
                let grossAmount = timing.grossEstimate(hourlyRate: rate)
            else { throw PayPeriodIssue.ineligibleShift }
            let premium = try Money.total(
                minorUnits: (byShift[shift.id] ?? []).map(\.gross), currency: currency)
            lines.append(
                PayrollEstimateMath.Line(
                    gross: grossAmount + premium.majorUnits,
                    deductionPercentage: rates[EstimatedDeduction.Owner.shift(shift.id).key]))
            minutes += timing.paidMinutes
        }
        let totals = try PayrollEstimateMath.totals(
            lines, currency: currency, netAddition: addition)
        self.currency = currency
        self.minutes = minutes
        self.gross = totals.gross
        self.net = totals.net
        self.addition = addition
    }
}

enum PayPeriodIssue: Error {
    case invalidDates, overlap, finalized, ineligibleShift, invalidReceipt,
        installmentExceedsEstimate, invalidDestination
}

@MainActor
enum PayrollPeriods {
    static func save(
        _ period: PayrollPeriod?, employer: Employer, dates: PayrollPeriodDates,
        shiftIDs: Set<UUID>, currency: Currency, addition: Int64, accountID: UUID? = nil,
        in context: ModelContext
    ) throws {
        let calendar = LedgerDates.calendar
        let normalized = PayrollPeriodDates(
            start: calendar.startOfDay(for: dates.start),
            cutoff: calendar.startOfDay(for: dates.cutoff),
            payday: calendar.startOfDay(for: dates.payday))
        guard normalized.start <= normalized.cutoff
        else { throw PayPeriodIssue.invalidDates }

        if let accountID {
            let accounts = try context.fetch(FetchDescriptor<CashAccount>())
            let archives = try context.fetch(FetchDescriptor<AccountArchive>())
            guard accounts.contains(where: { $0.id == accountID && $0.currency == currency }),
                accountID == period?.accountID
                    || !archives.contains(where: { $0.accountID == accountID })
            else { throw PayPeriodIssue.invalidDestination }
        }

        let periods = try context.fetch(FetchDescriptor<PayrollPeriod>())
        guard
            !periods.contains(where: {
                $0.employerID == employer.id && $0.id != period?.id && $0.cancelledAt == nil
                    && $0.start <= normalized.cutoff && normalized.start <= $0.cutoff
            })
        else { throw PayPeriodIssue.overlap }
        let links = try context.fetch(FetchDescriptor<PayrollPeriodReceipt>())
        guard period?.cancelledAt == nil, !links.contains(where: { $0.periodID == period?.id })
        else { throw PayPeriodIssue.finalized }

        let allShifts = try context.fetch(FetchDescriptor<ShiftRecord>())
        let shifts = allShifts.filter { shiftIDs.contains($0.id) && $0.employerID == employer.id }
        let assignments = try context.fetch(FetchDescriptor<PayrollPeriodShift>())
        guard shifts.count == shiftIDs.count,
            !assignments.contains(where: {
                shiftIDs.contains($0.shiftID) && $0.periodID != period?.id
            })
        else { throw PayPeriodIssue.ineligibleShift }
        let deductions = try context.fetch(FetchDescriptor<EstimatedDeduction>())
        let premiums = try context.fetch(FetchDescriptor<ShiftPayAddition>())
        let forecast = try PayrollPeriodEstimate(
            shifts: shifts, deductions: deductions, currency: currency, addition: addition,
            premiums: premiums)
        let saved: PayrollPeriod
        if let period {
            period.update(dates: normalized, forecast: forecast, accountID: accountID)
            saved = period
        } else {
            saved = PayrollPeriod(
                employerID: employer.id, dates: normalized, forecast: forecast, accountID: accountID
            )
            context.insert(saved)
        }

        let existing = assignments.filter { $0.periodID == saved.id }
        for item in existing where !shiftIDs.contains(item.shiftID) { context.delete(item) }
        for shift in shifts {
            if let item = existing.first(where: { $0.shiftID == shift.id }) {
                item.refresh(from: shift)
            } else {
                context.insert(PayrollPeriodShift(shift: shift, periodID: saved.id))
            }
        }
        try LedgerDraft.commit(in: context)
        WorkReminders.updateAfterSave(in: context)
    }

    static func refreshOpenForecasts(affectedShifts: Set<UUID>, in context: ModelContext) throws {
        guard !affectedShifts.isEmpty else { return }
        let assignments = try context.fetch(FetchDescriptor<PayrollPeriodShift>())
        let affectedPeriods = Set(
            assignments.filter {
                affectedShifts.contains($0.shiftID)
            }.map(\.periodID))
        guard !affectedPeriods.isEmpty else { return }

        // Even a reversed receipt can have a historical comparison against this baseline.
        let protected = Set(
            try context.fetch(FetchDescriptor<PayrollPeriodReceipt>()).map(\.periodID))
        let eligiblePeriods = affectedPeriods.subtracting(protected)
        guard !eligiblePeriods.isEmpty else { return }
        let periods = try context.fetch(FetchDescriptor<PayrollPeriod>()).filter {
            eligiblePeriods.contains($0.id) && $0.cancelledAt == nil
        }
        let byShift = Dictionary(
            uniqueKeysWithValues:
                try context.fetch(FetchDescriptor<ShiftRecord>()).map { ($0.id, $0) })
        let deductions = try context.fetch(FetchDescriptor<EstimatedDeduction>())
        let premiums = try context.fetch(FetchDescriptor<ShiftPayAddition>())
        for period in periods {
            guard let currency = period.currency else { continue }
            var included: [ShiftRecord] = []
            for assignment in assignments where assignment.periodID == period.id {
                guard let shift = byShift[assignment.shiftID],
                    shift.status != .cancelled, shift.employerID == period.employerID,
                    shift.currencyCode == currency.rawValue,
                    overlapsWorkPeriod(shift, period: period)
                else {
                    context.delete(assignment)
                    continue
                }
                assignment.refresh(from: shift)
                included.append(shift)
            }
            let forecast = try PayrollPeriodEstimate(
                shifts: included, deductions: deductions, currency: currency,
                addition: period.estimatedAddition, premiums: premiums)
            period.update(dates: period.dates, forecast: forecast, accountID: period.accountID)
        }
    }

    private static func overlapsWorkPeriod(_ shift: ShiftRecord, period: PayrollPeriod) -> Bool {
        let zone = TimeZone(identifier: shift.timeZoneIdentifier) ?? .gmt
        let first = LedgerDates.today(in: zone, now: shift.start)
        let last = LedgerDates.today(in: zone, now: shift.end.addingTimeInterval(-1))
        return first <= period.cutoff && last >= period.start
    }

    static func attach(
        _ receipt: PayrollReceipt, to period: PayrollPeriod, final: Bool, in context: ModelContext
    ) throws {
        let links = try context.fetch(FetchDescriptor<PayrollPeriodReceipt>())
        let receipts = try context.fetch(FetchDescriptor<PayrollReceipt>())
        let active = received(for: period, links: links, receipts: receipts)
        guard period.cancelledAt == nil, receipt.wasReceived, receipt.net > 0,
            receipt.employerID == period.employerID, receipt.currencyCode == period.currencyCode,
            !links.contains(where: { $0.receiptID == receipt.id }),
            !active.contains(where: { $0.link.isFinal }), let currency = period.currency
        else { throw PayPeriodIssue.invalidReceipt }
        if !final, let expected = period.expectedNet {
            let revisedTotal = try Money.total(
                minorUnits: active.map { $0.receipt.net } + [receipt.net], currency: currency)
            guard revisedTotal.minorUnits < expected else {
                throw PayPeriodIssue.installmentExceedsEstimate
            }
        }
        context.insert(
            PayrollPeriodReceipt(receiptID: receipt.id, periodID: period.id, isFinal: final))
        try LedgerDraft.commit(in: context)
        WorkReminders.updateAfterSave(in: context)
    }

    static func received(
        for period: PayrollPeriod, links: [PayrollPeriodReceipt], receipts: [PayrollReceipt]
    ) -> [(link: PayrollPeriodReceipt, receipt: PayrollReceipt)] {
        let byID = Dictionary(
            uniqueKeysWithValues: receipts.filter(\.wasReceived).map { ($0.id, $0) })
        return links.filter { $0.periodID == period.id }.compactMap { link in
            byID[link.receiptID].map { (link, $0) }
        }
        .sorted { $0.receipt.receivedDay < $1.receipt.receivedDay }
    }

    static func outstanding(
        for period: PayrollPeriod, links: [PayrollPeriodReceipt], receipts: [PayrollReceipt]
    ) -> Money? {
        guard period.cancelledAt == nil, let currency = period.currency,
            let expected = period.expectedNet
        else { return nil }
        let received = received(for: period, links: links, receipts: receipts)
        guard !received.contains(where: { $0.link.isFinal }),
            let paid = try? Money.total(
                minorUnits: received.map { $0.receipt.net }, currency: currency),
            expected > paid.minorUnits
        else { return nil }
        return try? Money(minorUnits: expected, currency: currency).subtracting(paid)
    }

    static func cancel(_ period: PayrollPeriod, in context: ModelContext) throws {
        let links = try context.fetch(FetchDescriptor<PayrollPeriodReceipt>())
        guard !links.contains(where: { $0.periodID == period.id }) else {
            throw PayPeriodIssue.finalized
        }
        let assignments = try context.fetch(FetchDescriptor<PayrollPeriodShift>())
        for item in assignments where item.periodID == period.id { context.delete(item) }
        period.cancel()
        try LedgerDraft.commit(in: context)
        WorkReminders.updateAfterSave(in: context)
    }
}
