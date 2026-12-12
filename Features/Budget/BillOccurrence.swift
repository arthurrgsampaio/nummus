import Foundation
import NummusCore
import SwiftData

struct BillOccurrence: Identifiable {
    let plan: BillPlan
    let scheduledDay: Date
    let event: BillEvent?
    let revision: BillScheduleRevision?

    var id: String { BillEvent.identity(planID: plan.id, scheduledDay: scheduledDay) }
    var day: Date { event?.changedDay ?? scheduledDay }
    var amount: Int64 { event?.changedAmount ?? revision?.amount ?? plan.amount }
    var name: String { revision?.name ?? plan.name }
    var method: BillMethod { revision?.method ?? plan.method }
    var category: String? { revision == nil ? plan.category : revision?.category }
    var isSkipped: Bool { event?.skipped == true }
    var isPaid: Bool { event?.ledgerID != nil }
    var isOpen: Bool { !isPaid && !isSkipped }

    static func pending(
        plans: [BillPlan], events: [BillEvent], revisions: [BillScheduleRevision] = [],
        before end: Date
    )
        -> [BillOccurrence]
    {
        let first = (plans.map(\.anchor) + events.compactMap(\.changedDay)).min() ?? end
        guard first < end else { return [] }
        return make(
            plans: plans, events: events, revisions: revisions,
            in: DateInterval(start: first, end: end)
        )
        .filter(\.isOpen)
    }

    static func make(
        plans: [BillPlan], events: [BillEvent], revisions: [BillScheduleRevision] = [],
        in window: DateInterval
    )
        -> [BillOccurrence]
    {
        let eventsByPlan = Dictionary(grouping: events, by: \.planID)
        let revisionsByPlan = Dictionary(grouping: revisions, by: \.planID)
        return plans.flatMap { plan in
            let history = (revisionsByPlan[plan.id] ?? []).sorted {
                $0.effectiveDay > $1.effectiveDay
            }
            let exceptions = eventsByPlan[plan.id] ?? []
            let bySchedule = Dictionary(
                uniqueKeysWithValues: exceptions.map { ($0.scheduledDay, $0) })
            let schedule = plan.recurrence.dates(
                anchoredAt: plan.anchor, in: window, calendar: LedgerDates.calendar)
            let candidates = Set(schedule + exceptions.map(\.scheduledDay))
            return candidates.compactMap { day -> BillOccurrence? in
                let event = bySchedule[day]
                let revision = history.first { $0.effectiveDay <= day }
                let occurrence = BillOccurrence(
                    plan: plan, scheduledDay: day, event: event, revision: revision)
                guard occurrence.day >= window.start, occurrence.day < window.end else {
                    return nil
                }
                guard
                    occurrence.isPaid || occurrence.isSkipped
                        || ((plan.endDay.map { day <= $0 } ?? true)
                            && (plan.stoppedOn.map { day < $0 } ?? true))
                else { return nil }
                return occurrence
            }
        }.sorted { ($0.day, $0.name, $0.id) < ($1.day, $1.name, $1.id) }
    }

    @MainActor
    func recordPayment(
        amount: String, on day: Date, accountID: UUID, locale: Locale, today: Date,
        in context: ModelContext
    ) throws {
        if try savedEvent(in: context)?.ledgerID != nil { return }
        let accounts = try context.fetch(FetchDescriptor<CashAccount>())
        guard let source = accounts.first(where: { $0.id == plan.accountID }),
            let target = accounts.first(where: { $0.id == accountID }),
            source.currency == target.currency
        else { throw BillIssue.currencyMismatch }
        var posting = LedgerDraft(kind: .expense, accountID: accountID, day: day)
        posting.amount = amount
        posting.name = name
        posting.category = category ?? ""

        do {
            let event = try eventForUpdate(in: context)
            guard !event.skipped else { throw BillIssue.closedOccurrence }
            try posting.stage(locale: locale, today: today, in: context)
            event.setPayment(posting.id)
            try LedgerDraft.commit(in: context)
        } catch {
            context.rollback()
            throw error
        }
    }

    @MainActor
    func reversePayment(in context: ModelContext) throws {
        guard let event = try savedEvent(in: context), let ledgerID = event.ledgerID else { return }
        let descriptor = FetchDescriptor<LedgerEntry>(predicate: #Predicate { $0.id == ledgerID })
        guard let entry = try context.fetch(descriptor).first else {
            throw BillIssue.missingPayment
        }
        try LedgerDraft.stageReversal(entry, in: context)
        event.setPayment(nil)
        try LedgerDraft.commit(in: context)
    }

    @MainActor
    func change(day: Date, amount: Money, in context: ModelContext) throws {
        guard amount.minorUnits > 0 else { throw LedgerIssue.invalidAmount }
        let event = try eventForUpdate(in: context)
        guard event.ledgerID == nil, !event.skipped else { throw BillIssue.closedOccurrence }
        event.revise(day: LedgerDates.calendar.startOfDay(for: day), amount: amount.minorUnits)
        try LedgerDraft.commit(in: context)
    }

    @MainActor
    func setSkipped(_ value: Bool, in context: ModelContext) throws {
        let event = try eventForUpdate(in: context)
        guard event.ledgerID == nil else { throw BillIssue.closedOccurrence }
        event.setSkipped(value)
        try LedgerDraft.commit(in: context)
    }

    @MainActor
    private func savedEvent(in context: ModelContext) throws -> BillEvent? {
        let key = id
        let descriptor = FetchDescriptor<BillEvent>(predicate: #Predicate { $0.key == key })
        return try context.fetch(descriptor).first
    }

    @MainActor
    private func eventForUpdate(in context: ModelContext) throws -> BillEvent {
        if let event = try savedEvent(in: context) { return event }
        let event = BillEvent(planID: plan.id, scheduledDay: scheduledDay)
        context.insert(event)
        return event
    }
}

enum BillIssue: Error {
    case closedOccurrence
    case currencyMismatch
    case missingPayment
    case nameRequired
    case endBeforeFirstDue
    case invalidRevisionDate
    case revisionConflicts
}
