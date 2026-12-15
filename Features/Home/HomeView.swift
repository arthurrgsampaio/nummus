import NummusCore
import SwiftData
import SwiftUI

struct HomeView: View {
    @Binding var appearance: AppAppearance
    @Environment(BillNotificationRoute.self) private var reminderRoute
    @State private var showsBackup = false
    let openMoney: () -> Void
    let openCashFlow: () -> Void

    var body: some View {
        LocalStorageView {
            HomeOverview(openMoney: openMoney, openCashFlow: openCashFlow)
        }
        .navigationTitle("Overview")
        .onChange(of: reminderRoute.planning, initial: true) { _, topic in
            guard topic == .backup else { return }
            showsBackup = true
            reminderRoute.planning = nil
        }
        .navigationDestination(isPresented: $showsBackup) { BackupSettingsView() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView(appearance: $appearance)
                } label: {
                    Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly)
                }
            }
        }
    }
}

private struct HomeOverview: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @AppStorage(SettingsView.reportingCurrencyKey) private var reporting: Currency = .eur
    @Query private var quotes: [ExchangeQuote]
    private var planning = PlanningData()
    @Query private var accounts: [CashAccount]
    @Query private var entries: [LedgerEntry]
    @Query private var funds: [SavingsFund]
    @Query private var movements: [FundMovement]
    @Query private var plans: [BillPlan]
    @Query private var billEvents: [BillEvent]
    @Query private var billRevisions: [BillScheduleRevision]
    @Query private var billInstallments: [BillInstallment]
    @Query private var employers: [Employer]
    @Query(sort: \ShiftRecord.start) private var shifts: [ShiftRecord]

    let openMoney: () -> Void
    let openCashFlow: () -> Void

    init(openMoney: @escaping () -> Void, openCashFlow: @escaping () -> Void) {
        self.openMoney = openMoney
        self.openCashFlow = openCashFlow
    }

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let now = Date.now
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if accounts.isEmpty {
                    VStack(spacing: 16) {
                        NummusMark()
                        Button("Set up an account", action: openMoney).buttonStyle(
                            .borderedProminent)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                } else {
                    balanceSection(theme)
                }
                upcomingSection(now: now, theme: theme)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(theme.text)
        .background(theme.background.ignoresSafeArea())
    }

    private func balanceSection(_ theme: NummusTheme) -> some View {
        let balances = FundBalances(
            accounts: accounts, entries: entries, funds: funds, movements: movements)
        let currencies = Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
        let primary = currencies.contains(reporting) ? reporting : currencies.first
        let unbackedReserve = accounts.contains { account in
            guard let balance = try? balances.snapshot(for: account) else { return false }
            return balance.reserved.minorUnits > 0 && balance.unreserved.minorUnits < 0
        }

        return VStack(alignment: .leading, spacing: 12) {
            if let primary, let balance = try? balances.totals(for: primary) {
                AvailableBalanceView(balance: balance)
            } else {
                Text("Balance unavailable").foregroundStyle(theme.secondaryText)
            }
            if unbackedReserve {
                Label(
                    "A reservation exceeds the balance in its linked account",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.subheadline).foregroundStyle(theme.warning)
            }
            if currencies.contains(where: { $0 != reporting }) {
                Divider()
                DisclosureGroup("Currencies and exchange rates") {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(currencies.filter { $0 != primary }, id: \.self) { currency in
                            if let balance = try? balances.totals(for: currency) {
                                AvailableBalanceView(balance: balance, prominent: false)
                            } else {
                                Text("\(currency.rawValue) balance unavailable")
                            }
                        }
                        if let converted = try? ConvertedBalances(
                            balances: balances, reporting: reporting, quotes: quotes)
                        {
                            convertedSummary(converted, theme: theme)
                        }
                    }
                    .padding(.top, 12)
                }
            }
        }
        .padding(20)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 22))
    }

    @ViewBuilder
    private func convertedSummary(_ converted: ConvertedBalances, theme: NummusTheme) -> some View {
        if converted.missing.isEmpty {
            LabeledContent(
                "Converted unreserved", value: converted.free.displayText(locale: locale))
            LabeledContent("Converted total", value: converted.actual.displayText(locale: locale))
            Text("Reporting estimate").font(.caption).foregroundStyle(theme.secondaryText)
        } else {
            if !converted.usedQuotes.isEmpty
                || accounts.contains(where: { $0.currency == reporting })
            {
                LabeledContent(
                    "Converted subtotal", value: converted.actual.displayText(locale: locale))
            }
            let codes = converted.missing.map(\.rawValue).joined(separator: ", ")
            Text("Missing rates for \(codes)").font(.subheadline).foregroundStyle(theme.warning)
        }
        if converted.usedQuotes.contains(where: {
            !$0.isManual && Date.now.timeIntervalSince($0.quotedAt) > 4 * 86_400
        }) {
            Text("Some reference rates are more than four days old.").font(.subheadline)
                .foregroundStyle(theme.warning)
        }
    }

    @ViewBuilder
    private func upcomingSection(now: Date, theme: NummusTheme) -> some View {
        let today = LedgerDates.today(in: timeZone, now: now)
        let calendar = LedgerDates.calendar
        let end = calendar.date(byAdding: .day, value: 45, to: today) ?? today
        let rows = upcomingRows(now: now, today: today, end: end)
        if !rows.isEmpty || !accounts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if !rows.isEmpty {
                    Text("Coming up").font(.headline).accessibilityAddTraits(.isHeader)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { row in
                            if row.id != rows.first?.id { Divider() }
                            upcomingRow(row, theme: theme)
                        }
                    }
                    .padding(.horizontal, 16)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 17))
                }
                if !accounts.isEmpty {
                    paydayHeadroom(today: today, end: end, theme: theme)
                    NavigationLink {
                        FinancialCalendarView(
                            window: DateInterval(start: today, end: end), today: today,
                            bills: BillOccurrence.pending(
                                plans: plans, events: billEvents, revisions: billRevisions,
                                installments: billInstallments, before: end))
                    } label: {
                        HStack {
                            Label("Financial calendar", systemImage: "calendar")
                            Spacer()
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, 12)
                    }
                    .buttonStyle(.bordered)
                    .tint(theme.accent)

                    Button(action: openCashFlow) {
                        HStack {
                            Label("Bill cash flow", systemImage: "chart.xyaxis.line")
                            Spacer()
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, 12)
                    }
                    .buttonStyle(.bordered)
                    .tint(theme.accent)
                    .accessibilityIdentifier("home-cash-flow")
                }
            }
        }
    }

    @ViewBuilder
    private func paydayHeadroom(today: Date, end: Date, theme: NummusTheme) -> some View {
        if let next = planning.payments.agenda(from: today, until: end, today: today)?
            .cashReceipts(from: today).first,
            let account = planning.payments.activeAccounts.first(where: { $0.id == next.accountID }
            ),
            let until = LedgerDates.calendar.date(byAdding: .day, value: 1, to: next.dueDay),
            let forecast = try? planning.projection(
                account: account, today: today, end: until, receipts: [])
        {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent(
                    "Available after bills until payday",
                    value: forecast.conservativeHeadroom.displayText(locale: locale))
                Text(account.name).font(.footnote).foregroundStyle(theme.secondaryText)
            }
            .padding(12)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 13))
        }
    }

    private func upcomingRow(_ row: Upcoming, theme: NummusTheme) -> some View {
        let style = Date.FormatStyle(
            date: .abbreviated, time: row.timeZone == nil ? .omitted : .shortened,
            locale: locale, calendar: LedgerDates.calendar, timeZone: row.timeZone ?? .gmt)
        return VStack(alignment: .leading, spacing: 4) {
            Label(row.title, systemImage: row.symbol).font(.subheadline).foregroundStyle(
                row.overdue ? theme.warning : theme.secondaryText)
            if let amount = row.amount {
                LabeledContent(row.name, value: amount.displayText(locale: locale))
            } else {
                Text(row.name).font(.body)
            }
            Text(row.date.formatted(style)).font(.caption).foregroundStyle(theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func upcomingRows(now: Date, today: Date, end: Date) -> [Upcoming] {
        let bill = BillOccurrence.pending(
            plans: plans, events: billEvents, revisions: billRevisions,
            installments: billInstallments, before: end
        ).min { ($0.day, $0.name) < ($1.day, $1.name) }
        let pay = planning.payments.agenda(from: today, until: end, today: today)?.entries.first {
            !$0.payment.closed && $0.payment.payday != nil
        }?.payment
        var rows: [Upcoming] = []
        if let bill {
            rows.append(
                Upcoming(
                    id: "bill", title: bill.day < today ? "Overdue bill" : "Next bill",
                    symbol: "calendar.badge.clock", name: bill.name, date: bill.day,
                    amount: amount(bill.remaining, accountID: bill.plan.accountID),
                    overdue: bill.day < today))
        }
        if let pay, let day = pay.payday {
            rows.append(
                Upcoming(
                    id: pay.id, title: "Expected income", symbol: "arrow.down.left",
                    name: pay.source, date: day, amount: try? pay.outstanding()))
        }
        if let shift = shifts.first(where: { $0.status == .scheduled && $0.start >= now }) {
            rows.append(
                Upcoming(
                    id: "shift", title: "Next shift", symbol: "clock",
                    name: employerName(shift.employerID), date: shift.start, amount: nil,
                    timeZone: TimeZone(identifier: shift.timeZoneIdentifier) ?? timeZone))
        }
        return rows
    }

    private func amount(_ units: Int64, accountID: UUID) -> Money? {
        accounts.first { $0.id == accountID }?.currency.map {
            Money(minorUnits: units, currency: $0)
        }
    }

    private func employerName(_ id: UUID) -> String {
        employers.first { $0.id == id }?.name ?? NummusLanguage.text("Employer")
    }

    private struct Upcoming: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let symbol: String
        let name: String
        let date: Date
        let amount: Money?
        var timeZone: TimeZone?
        var overdue = false
    }
}
