import NummusCore
import SwiftData
import SwiftUI

@MainActor
struct PlanningData: DynamicProperty {
    var payments = PaymentAgendaSources()
    @Query private var entries: [LedgerEntry]
    @Query private var funds: [SavingsFund]
    @Query private var movements: [FundMovement]
    @Query private var bills: [BillPlan]
    @Query private var events: [BillEvent]
    @Query private var revisions: [BillScheduleRevision]
    @Query private var installments: [BillInstallment]

    func pendingBills(before end: Date) -> [BillOccurrence] {
        BillOccurrence.pending(
            plans: bills, events: events, revisions: revisions, installments: installments,
            before: end)
    }

    @MainActor
    func projection(
        account: CashAccount, today: Date, end: Date, receipts: [BillCashFlow.Receipt],
        spending: [Date: Money] = [:]
    ) throws -> BillCashFlow {
        let balances = FundBalances(
            accounts: payments.accounts, entries: entries, funds: funds, movements: movements)
        let opening = try balances.snapshot(for: account, through: today).unreserved
        return try BillCashFlow(
            account: account, opening: opening, pending: pendingBills(before: end),
            today: today, end: end, payroll: receipts, variableSpending: spending)
    }
}

struct PlanningToolsView: View {
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    private var data = PlanningData()
    @State private var accountID: UUID?
    @State private var expense = ""
    @State private var delayedID: String?
    @State private var delay = 0

    private var calendar: Calendar { LedgerDates.calendar }
    private var today: Date { LedgerDates.today(in: timeZone) }
    private var end: Date { calendar.date(byAdding: .day, value: 45, to: today) ?? today }

    var body: some View {
        let accounts = data.payments.activeAccounts
        Form {
            if let account = accounts.first(where: { $0.id == accountID }) ?? accounts.first,
                let currency = account.currency
            {
                if accounts.count > 1 {
                    Picker(
                        "Account",
                        selection: Binding(
                            get: { account.id },
                            set: {
                                accountID = $0
                                delayedID = nil
                            })
                    ) {
                        ForEach(accounts) { Text($0.name).tag($0.id) }
                    }
                }
                let receipts =
                    data.payments.agenda(from: today, until: end, today: today)?
                    .cashReceipts(from: today, accountID: account.id) ?? []
                nextPayment(account, receipts: receipts)
                Section("What if?") {
                    TextField("Extra spending today", text: $expense).keyboardType(.decimalPad)
                    if !receipts.isEmpty {
                        Picker("Delay expected payment", selection: $delayedID) {
                            Text("No delay").tag(String?.none)
                            ForEach(receipts) { item in
                                Text("\(item.name) · \(item.dueDay.formatted(dateStyle))").tag(
                                    Optional(item.id))
                            }
                        }
                        if delayedID != nil {
                            Stepper("Delay: \(delay) days", value: $delay, in: 0...30)
                        }
                    }
                    simulation(account, currency: currency, receipts: receipts)
                }
            } else {
                ContentUnavailableView("No accounts yet", systemImage: "wallet.bifold")
            }
        }
        .navigationTitle("Planning tools")
        .nummusCanvas()
    }

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).day().month(
            .abbreviated)
    }

    @ViewBuilder
    private func nextPayment(_ account: CashAccount, receipts: [BillCashFlow.Receipt]) -> some View
    {
        Section {
            if let first = receipts.first,
                let until = calendar.date(byAdding: .day, value: 1, to: first.dueDay),
                let flow = try? data.projection(
                    account: account, today: today, end: until, receipts: [])
            {
                LabeledContent("Next expected payment", value: first.dueDay.formatted(dateStyle))
                LabeledContent(
                    "Available after bills until payday",
                    value: flow.conservativeHeadroom.displayText(locale: locale))
                if let shortfall = flow.firstShortfall {
                    LabeledContent("First shortfall", value: shortfall.day.formatted(dateStyle))
                }
            } else {
                Text("No dated net payment with this destination in the next 45 days.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Until next payday")
        } footer: {
            Text("Bills due on payday are counted before the expected payment.")
        }
    }

    @ViewBuilder
    private func simulation(
        _ account: CashAccount, currency: Currency, receipts: [BillCashFlow.Receipt]
    ) -> some View {
        let trial =
            expense.isEmpty
            ? Money(minorUnits: 0, currency: currency)
            : try? Money(entered: expense, currency: currency, locale: locale)
        if let trial, trial.minorUnits >= 0 {
            let adjusted = receipts.map { receipt in
                guard receipt.id == delayedID,
                    let day = calendar.date(byAdding: .day, value: delay, to: receipt.dueDay)
                else { return receipt }
                return BillCashFlow.Receipt(
                    id: receipt.id, name: receipt.name, accountID: receipt.accountID,
                    dueDay: day, amount: receipt.amount)
            }
            if let flow = try? data.projection(
                account: account, today: today, end: end, receipts: adjusted,
                spending: [today: trial]),
                let low = flow.points.min(by: { $0.lowest.minorUnits < $1.lowest.minorUnits }),
                let last = flow.points.last
            {
                LabeledContent(
                    "Lowest projected balance", value: low.lowest.displayText(locale: locale))
                LabeledContent(
                    "Projected closing balance", value: last.unreserved.displayText(locale: locale))
                if let shortfall = flow.firstShortfall {
                    LabeledContent("First shortfall", value: shortfall.day.formatted(dateStyle))
                }
                Text("45-day scenario. Nothing is posted to Money.").font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else {
            Text("Enter a valid nonnegative amount.").foregroundStyle(.secondary)
        }
    }
}

struct FundPaydayPlanView: View {
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    private var data = PlanningData()

    let fund: SavingsFund
    let account: CashAccount
    let saved: Money

    init(fund: SavingsFund, account: CashAccount, saved: Money) {
        self.fund = fund
        self.account = account
        self.saved = saved
    }

    var body: some View {
        List {
            let calendar = LedgerDates.calendar
            let today = LedgerDates.today(in: timeZone)
            if let deadline = fund.deadline, deadline >= today,
                let end = calendar.date(byAdding: .day, value: 1, to: deadline)
            {
                let receipts =
                    data.payments.agenda(from: today, until: end, today: today)?
                    .cashReceipts(from: today, accountID: account.id) ?? []
                let days = Set(receipts.map(\.dueDay)).sorted()
                if days.isEmpty {
                    Text("No expected paydays before the target date.")
                } else {
                    plan(days: days, receipts: receipts, today: today, end: end)
                }
            } else {
                Text("Add a future target date to plan contributions.")
            }
        }
        .navigationTitle("Contributions by payday")
        .nummusCanvas()
    }

    @ViewBuilder
    private func plan(days: [Date], receipts: [BillCashFlow.Receipt], today: Date, end: Date)
        -> some View
    {
        let left = max(0, fund.target - saved.minorUnits)
        let count = Int64(days.count)
        let base = left / count
        let extra = left % count
        let amounts = Dictionary(
            uniqueKeysWithValues: days.enumerated().map { index, day in
                (
                    day,
                    Money(
                        minorUnits: base + (Int64(index) < extra ? 1 : 0), currency: saved.currency)
                )
            })
        Section {
            LabeledContent(
                "Remaining",
                value: Money(minorUnits: left, currency: saved.currency).displayText(locale: locale)
            )
            ForEach(days, id: \.self) { day in
                if let amount = amounts[day] {
                    let style = Date.FormatStyle(
                        locale: locale, calendar: LedgerDates.calendar,
                        timeZone: .gmt
                    ).weekday(.abbreviated).day().month(.abbreviated)
                    LabeledContent(day.formatted(style), value: amount.displayText(locale: locale))
                }
            }
            if let projection = try? data.projection(
                account: account, today: today, end: end, receipts: receipts, spending: amounts),
                projection.firstShortfall != nil
            {
                Label(
                    "These contributions could leave this account short.",
                    systemImage: "exclamationmark.triangle")
            }
        } footer: {
            Text(
                "The remaining goal is spread across the dates with expected net payments. Contributions are manual."
            )
        }
    }
}
