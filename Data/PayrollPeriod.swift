import Foundation
import NummusCore
import SwiftData

@Model
final class PayrollPeriod {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var employerID: UUID
    private(set) var start: Date
    private(set) var cutoff: Date
    private(set) var payday: Date
    private(set) var accountID: UUID?
    private(set) var currencyCode: String
    private(set) var paidMinutes: Int
    private(set) var gross: Int64
    private(set) var expectedNet: Int64?
    private(set) var estimatedAddition: Int64
    private(set) var cancelledAt: Date?

    init(
        employerID: UUID, dates: PayrollPeriodDates, forecast: PayrollPeriodEstimate,
        accountID: UUID?
    ) {
        id = UUID()
        self.employerID = employerID
        start = dates.start
        cutoff = dates.cutoff
        payday = dates.payday
        self.accountID = accountID
        currencyCode = forecast.currency.rawValue
        paidMinutes = forecast.minutes
        gross = forecast.gross
        expectedNet = forecast.net
        estimatedAddition = forecast.addition
    }

    var currency: Currency? { Currency(rawValue: currencyCode) }
    var dates: PayrollPeriodDates {
        PayrollPeriodDates(start: start, cutoff: cutoff, payday: payday)
    }

    func update(dates: PayrollPeriodDates, forecast: PayrollPeriodEstimate, accountID: UUID?) {
        start = dates.start
        cutoff = dates.cutoff
        payday = dates.payday
        self.accountID = accountID
        currencyCode = forecast.currency.rawValue
        paidMinutes = forecast.minutes
        gross = forecast.gross
        expectedNet = forecast.net
        estimatedAddition = forecast.addition
    }

    func cancel() { cancelledAt = .now }
}

@Model
final class PayrollPeriodShift {
    @Attribute(.unique) private(set) var shiftID: UUID
    private(set) var periodID: UUID
    private(set) var start: Date
    private(set) var end: Date
    private(set) var paidMinutes: Int

    init(shift: ShiftRecord, periodID: UUID) {
        shiftID = shift.id
        self.periodID = periodID
        start = shift.start
        end = shift.end
        paidMinutes = shift.timing?.paidMinutes ?? 0
    }

    func refresh(from shift: ShiftRecord) {
        start = shift.start
        end = shift.end
        paidMinutes = shift.timing?.paidMinutes ?? 0
    }
}

@Model
final class PayrollPeriodReceipt {
    @Attribute(.unique) private(set) var receiptID: UUID
    private(set) var periodID: UUID
    private(set) var isFinal: Bool

    init(receiptID: UUID, periodID: UUID, isFinal: Bool) {
        self.receiptID = receiptID
        self.periodID = periodID
        self.isFinal = isFinal
    }
}
