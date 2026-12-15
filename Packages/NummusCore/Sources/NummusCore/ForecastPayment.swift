import Foundation

public struct ForecastPayment: Identifiable, Sendable {
    public enum Status: String, Sendable {
        case expected, partial, received, overdue, partialOverdue
    }

    public let id: String
    public let source: String
    public let accountID: UUID?
    public let payday: Date?
    public let workedFrom: Date?
    public let workedThrough: Date?
    public let gross: Money?
    public let net: Money?
    public let received: Money
    public let closed: Bool
    public let includesScheduledShifts: Bool

    public init(
        id: String, source: String, accountID: UUID?, payday: Date?,
        workedFrom: Date? = nil, workedThrough: Date? = nil, gross: Money? = nil,
        net: Money?, received: Money, closed: Bool = false, includesScheduledShifts: Bool = false
    ) {
        self.id = id
        self.source = source
        self.accountID = accountID
        self.payday = payday
        self.workedFrom = workedFrom
        self.workedThrough = workedThrough
        self.gross = gross
        self.net = net
        self.received = received
        self.closed = closed
        self.includesScheduledShifts = includesScheduledShifts
    }

    public func outstanding() throws -> Money? {
        guard !closed, let net else { return nil }
        let amount = try net.subtracting(received)
        return Money(minorUnits: max(0, amount.minorUnits), currency: amount.currency)
    }

    public func status(asOf today: Date) -> Status {
        if closed { return .received }
        let late = payday.map { $0 < today } ?? false
        if received.minorUnits > 0 { return late ? .partialOverdue : .partial }
        return late ? .overdue : .expected
    }

    public static func dailyTotals(_ payments: [Self]) throws -> [Money] {
        try outstandingTotals(payments)
    }

    public static func outstandingTotals(_ payments: [Self]) throws -> [Money] {
        let outstanding = try payments.compactMap { try $0.outstanding() }.filter {
            $0.minorUnits > 0
        }
        return try Dictionary(grouping: outstanding, by: \.currency)
            .map { currency, amounts in
                try Money.total(minorUnits: amounts.map(\.minorUnits), currency: currency)
            }
            .sorted { $0.currency.rawValue < $1.currency.rawValue }
    }
}
