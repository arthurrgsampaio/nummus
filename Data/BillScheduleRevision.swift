import Foundation
import SwiftData

@Model
final class BillScheduleRevision {
    @Attribute(.unique) private(set) var key: String
    private(set) var planID: UUID
    private(set) var effectiveDay: Date
    private(set) var name: String
    private(set) var amount: Int64
    private(set) var methodCode: String
    private(set) var category: String?

    private init(
        planID: UUID, effectiveDay: Date, name: String, amount: Int64,
        method: BillMethod, category: String?
    ) {
        key = BillEvent.identity(planID: planID, scheduledDay: effectiveDay)
        self.planID = planID
        self.effectiveDay = effectiveDay
        self.name = name
        self.amount = amount
        methodCode = method.rawValue
        self.category = category
    }

    var method: BillMethod { BillMethod(rawValue: methodCode) ?? .manual }

    @MainActor
    static func add(
        to plan: BillPlan, effectiveDay: Date, today: Date, name: String, amount: Int64,
        method: BillMethod, category: String?, in context: ModelContext
    ) throws {
        let day = LedgerDates.calendar.startOfDay(for: effectiveDay)
        guard plan.recurrence != .once, plan.stoppedOn == nil, day >= today,
            plan.endDay.map({ day <= $0 }) ?? true
        else { throw BillIssue.invalidRevisionDate }
        guard !name.isEmpty else { throw BillIssue.nameRequired }
        guard amount > 0 else { throw LedgerIssue.invalidAmount }

        let id = plan.id
        let events = FetchDescriptor<BillEvent>(predicate: #Predicate { $0.planID == id })
        let revisions = FetchDescriptor<BillScheduleRevision>(
            predicate: #Predicate { $0.planID == id })
        guard try !context.fetch(events).contains(where: { $0.scheduledDay >= day }),
            try !context.fetch(revisions).contains(where: { $0.effectiveDay >= day })
        else { throw BillIssue.revisionConflicts }
        context.insert(
            BillScheduleRevision(
                planID: id, effectiveDay: day, name: name, amount: amount,
                method: method, category: category))
        try LedgerDraft.commit(in: context)
    }
}
