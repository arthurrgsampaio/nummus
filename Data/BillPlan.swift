import Foundation
import NummusCore
import SwiftData

enum BillMethod: String, CaseIterable {
    case manual, directDebit
}

@Model
final class BillPlan {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var name: String
    private(set) var accountID: UUID
    private(set) var amount: Int64
    private(set) var anchor: Date
    private(set) var endDay: Date?
    private(set) var recurrenceCode: String
    private(set) var methodCode: String
    private(set) var category: String?
    private(set) var stoppedOn: Date?

    init(
        name: String, accountID: UUID, amount: Int64, anchor: Date, endDay: Date?,
        recurrence: BillRecurrence, method: BillMethod, category: String?
    ) {
        id = UUID()
        self.name = name
        self.accountID = accountID
        self.amount = amount
        self.anchor = anchor
        self.endDay = endDay
        recurrenceCode = recurrence.rawValue
        methodCode = method.rawValue
        self.category = category
    }

    var recurrence: BillRecurrence { BillRecurrence(rawValue: recurrenceCode) ?? .once }
    var method: BillMethod { BillMethod(rawValue: methodCode) ?? .manual }

    func stop(on day: Date) {
        if stoppedOn == nil { stoppedOn = day }
    }
}

@Model
final class BillEvent {
    @Attribute(.unique) private(set) var key: String
    private(set) var planID: UUID
    private(set) var scheduledDay: Date
    private(set) var changedDay: Date?
    private(set) var changedAmount: Int64?
    private(set) var skipped = false
    private(set) var ledgerID: UUID?

    init(planID: UUID, scheduledDay: Date) {
        key = Self.identity(planID: planID, scheduledDay: scheduledDay)
        self.planID = planID
        self.scheduledDay = scheduledDay
    }

    static func identity(planID: UUID, scheduledDay: Date) -> String {
        "\(planID.uuidString):\(Int64(scheduledDay.timeIntervalSince1970))"
    }

    @MainActor
    static func paymentLink(for ledgerID: UUID, in context: ModelContext) throws -> BillEvent? {
        let descriptor = FetchDescriptor<BillEvent>(
            predicate: #Predicate { $0.ledgerID == ledgerID })
        return try context.fetch(descriptor).first
    }

    func revise(day: Date, amount: Int64) {
        changedDay = day
        changedAmount = amount
    }

    func setSkipped(_ value: Bool) { skipped = value }
    func setPayment(_ id: UUID?) { ledgerID = id }
}
