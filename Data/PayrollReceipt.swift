import Foundation
import NummusCore
import SwiftData

@Model
final class PayrollReceipt {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var employerID: UUID
    private(set) var currencyCode: String
    private(set) var receivedDay: Date
    private(set) var periodStart: Date?
    private(set) var periodEnd: Date?
    private(set) var net: Int64
    private(set) var gross: Int64?
    private(set) var paye: Int64?
    private(set) var usc: Int64?
    private(set) var prsi: Int64?
    private(set) var otherDeductions: Int64?
    private(set) var expectedNet: Int64?
    private(set) var reference: String?
    private(set) var note: String?
    private(set) var ledgerID: UUID?
    private(set) var ownsLedgerEntry = false
    private(set) var reversedAt: Date?

    init(employerID: UUID, details: PayrollDetails) {
        id = UUID()
        self.employerID = employerID
        currencyCode = details.currency.rawValue
        receivedDay = details.receivedDay
        periodStart = details.periodStart
        periodEnd = details.periodEnd
        net = details.net
        gross = details.gross
        paye = details.paye
        usc = details.usc
        prsi = details.prsi
        otherDeductions = details.otherDeductions
        expectedNet = details.expectedNet
        reference = details.reference
        note = details.note
    }

    var currency: Currency? { Currency(rawValue: currencyCode) }
    var isDraft: Bool { ledgerID == nil && reversedAt == nil }
    var wasReceived: Bool { ledgerID != nil && reversedAt == nil }

    func update(_ details: PayrollDetails) {
        currencyCode = details.currency.rawValue
        receivedDay = details.receivedDay
        periodStart = details.periodStart
        periodEnd = details.periodEnd
        net = details.net
        gross = details.gross
        paye = details.paye
        usc = details.usc
        prsi = details.prsi
        otherDeductions = details.otherDeductions
        expectedNet = details.expectedNet
        reference = details.reference
        note = details.note
    }

    func attachPayment(_ id: UUID, ownsEntry: Bool) {
        ledgerID = id
        ownsLedgerEntry = ownsEntry
    }

    func markReversed() { reversedAt = .now }

    @MainActor
    static func paymentLink(for ledgerID: UUID, in context: ModelContext) throws -> PayrollReceipt?
    {
        let descriptor = FetchDescriptor<PayrollReceipt>(
            predicate: #Predicate { $0.ledgerID == ledgerID && $0.reversedAt == nil })
        return try context.fetch(descriptor).first
    }
}

struct PayrollDetails {
    var currency: Currency
    var receivedDay: Date
    var periodStart: Date?
    var periodEnd: Date?
    var net: Int64
    var gross: Int64?
    var paye: Int64?
    var usc: Int64?
    var prsi: Int64?
    var otherDeductions: Int64?
    var expectedNet: Int64?
    var reference: String?
    var note: String?
}
