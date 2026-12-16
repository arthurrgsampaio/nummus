import Charts
import NummusCore
import SwiftData
import SwiftUI

struct HomeView: View {
    @Binding var appearance: AppAppearance
    @Environment(BillNotificationRoute.self) private var reminderRoute
    @State private var showsBackup = false
    let openMoney: () -> Void
    let openWork: () -> Void
    let openBudget: () -> Void

    var body: some View {
        LocalStorageView {
            HomeOverview(openMoney: openMoney, openWork: openWork, openBudget: openBudget)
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
                    LocalStorageView { ReminderSettingsView() }
                } label: {
                    Label("Notifications", systemImage: "bell").labelStyle(.iconOnly)
                }
            }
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
    @Environment(BillNotificationRoute.self) private var reminderRoute
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
    let openWork: () -> Void
    let openBudget: () -> Void

    init(
        openMoney: @escaping () -> Void, openWork: @escaping () -> Void,
        openBudget: @escaping () -> Void
    ) {
        self.openMoney = openMoney
        self.openWork = openWork
        self.openBudget = openBudget
    }

    private var currencies: [Currency] {
        Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
    }

    private var primaryCurrency: Currency? {
        currencies.contains(reporting) ? reporting : currencies.first
    }

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let now = Date.now
        let today = LedgerDates.today(in: timeZone, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if accounts.isEmpty {
                    VStack(spacing: 12) {
                        NummusMark()
                        Text("Add an account to see what you can spend.").foregroundStyle(
                            theme.secondaryText)
                        Button("Set up an account", action: openMoney)
                            .buttonStyle(.borderedProminent)
                            .nummusControlTint()
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .homeCard(theme.surface)
                } else {
                    balanceSection(theme)
                }
                upcomingSection(now: now, today: today, theme: theme)
                if !accounts.isEmpty {
                    monthlyActivity(today: today, theme: theme)
                }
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
        let unbackedReserve = accounts.contains { account in
            guard let balance = try? balances.snapshot(for: account) else { return false }
            return balance.reserved.minorUnits > 0 && balance.unreserved.minorUnits < 0
        }

        return VStack(alignment: .leading, spacing: 12) {
            if let primary = primaryCurrency, let balance = try? balances.totals(for: primary) {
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
                        ForEach(currencies.filter { $0 != primaryCurrency }, id: \.self) {
                            currency in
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
        .homeCard(theme.accentSurface)
    }

    @ViewBuilder
    private func monthlyActivity(today: Date, theme: NummusTheme) -> some View {
        if let currency = primaryCurrency,
            let month = LedgerDates.calendar.dateInterval(of: .month, for: today)
        {
            let report = MoneyReport(
                currency: currency, window: month, accountID: nil, accounts: accounts,
                entries: entries, employerByID: [:], matchedEmployerByLedger: [:])
            let spending = try? Money.total(
                minorUnits: report.items.filter { $0.kind != .income }.map(\.minorUnits),
                currency: currency)
            VStack(alignment: .leading, spacing: 10) {
                Text("This month").font(.headline).accessibilityAddTraits(.isHeader)
                if report.items.isEmpty {
                    Text("No recorded activity this month.").foregroundStyle(theme.secondaryText)
                } else {
                    activityRow(
                        "Income received", symbol: "arrow.down.left",
                        amount: try? report.total(.income),
                        ink: theme.positive)
                    Divider()
                    activityRow(
                        "Recorded spending", symbol: "arrow.up.right", amount: spending,
                        ink: theme.accent)
                    if !dynamicTypeSize.isAccessibilitySize,
                        let income = try? report.total(.income), let spending
                    {
                        activityChart(income: income, spending: spending, theme: theme)
                    }
                }
            }
            .homeCard(theme.surface)
            .accessibilityIdentifier("home-monthly-activity")
        }
    }

    private func activityChart(income: Money, spending: Money, theme: NummusTheme) -> some View {
        Chart {
            BarMark(
                x: .value("Income", "Income"),
                y: .value("Amount", NSDecimalNumber(decimal: income.majorUnits).doubleValue)
            )
            .foregroundStyle(theme.positive)
            BarMark(
                x: .value("Expenses", "Expenses"),
                y: .value("Amount", NSDecimalNumber(decimal: -spending.majorUnits).doubleValue)
            )
            .foregroundStyle(theme.accent)
        }
        .chartXScale(domain: ["Income", "Expenses"])
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 76)
        .accessibilityHidden(true)
    }

    private func activityRow(
        _ title: LocalizedStringKey, symbol: String, amount: Money?, ink: Color
    ) -> some View {
        AdaptiveMetricRow {
            Label(title, systemImage: symbol).foregroundStyle(ink)
        } value: {
            if let amount {
                Text(amount.displayText(locale: locale)).monospacedDigit().fontWeight(.semibold)
            } else {
                Text("Balance unavailable")
            }
        }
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

    private func upcomingSection(now: Date, today: Date, theme: NummusTheme) -> some View {
        let end = LedgerDates.calendar.date(byAdding: .day, value: 45, to: today) ?? today
        let agenda = planning.payments.agenda(from: today, until: end, today: today)
        let bills = BillOccurrence.pending(
            plans: plans, events: billEvents, revisions: billRevisions,
            installments: billInstallments, before: end)
        let rows = upcomingRows(now: now, today: today, bills: bills, agenda: agenda)

        return VStack(alignment: .leading, spacing: 10) {
            Text("Coming up").font(.headline).accessibilityAddTraits(.isHeader)
            if rows.isEmpty {
                Text("No upcoming shifts or payments.").foregroundStyle(theme.secondaryText)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider() }
                        upcomingAction(row, today: today, theme: theme)
                    }
                }
            }

            paydayHeadroom(agenda: agenda, today: today, theme: theme)

            NavigationLink {
                FinancialCalendarView(date: today, today: today)
            } label: {
                HomeLinkLabel(title: "Financial calendar", symbol: "calendar")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("home-financial-calendar")

            if !accounts.isEmpty {
                Button(action: openBudget) {
                    HomeLinkLabel(title: "Budget", symbol: "chart.xyaxis.line")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home-budget")
            } else if !rows.contains(where: { $0.id == "shift" }) {
                Button(action: openWork) {
                    HomeLinkLabel(title: "Open work calendar", symbol: "briefcase")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home-work")
            }
        }
        .homeCard(theme.surface)
    }

    @ViewBuilder
    private func paydayHeadroom(agenda: PaymentAgenda?, today: Date, theme: NummusTheme)
        -> some View
    {
        if let next = agenda?.cashReceipts(from: today).first,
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
            .background(theme.background, in: RoundedRectangle(cornerRadius: 13))
        }
    }

    @ViewBuilder
    private func upcomingAction(_ row: Upcoming, today: Date, theme: NummusTheme) -> some View {
        switch row.destination {
        case .calendar:
            NavigationLink {
                FinancialCalendarView(date: row.date, today: today)
            } label: {
                upcomingRow(row, theme: theme)
            }
            .buttonStyle(.plain)
        case .bill, .shift, .period, .income:
            Button {
                openUpcoming(row.destination)
            } label: {
                upcomingRow(row, theme: theme)
            }
            .buttonStyle(.plain)
        }
    }

    private func openUpcoming(_ destination: Upcoming.Destination) {
        switch destination {
        case .bill(let id): reminderRoute.occurrenceID = id
        case .shift(let id): reminderRoute.shiftID = id
        case .period(let id): reminderRoute.periodID = id
        case .income(let id): reminderRoute.expectationID = id
        case .calendar: break
        }
    }

    private func upcomingRow(_ row: Upcoming, theme: NummusTheme) -> some View {
        let style = Date.FormatStyle(
            time: row.timeZone == nil ? .omitted : .shortened,
            locale: locale, calendar: LedgerDates.calendar, timeZone: row.timeZone ?? .gmt
        )
        .weekday(.abbreviated).day().month(.abbreviated)
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Label(row.title, systemImage: row.symbol).font(.subheadline).foregroundStyle(
                    row.overdue ? theme.warning : row.ink(using: theme))
                if let amount = row.amount {
                    AdaptiveMetricRow {
                        upcomingOrigin(row, theme: theme)
                    } value: {
                        Text(amount.displayText(locale: locale)).font(.headline.monospacedDigit())
                    }
                } else {
                    upcomingOrigin(row, theme: theme)
                }
                Text(row.date.formatted(style)).font(.caption).foregroundStyle(theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            NummusRowAccessory()
        }
        .contentShape(Rectangle())
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func upcomingOrigin(_ row: Upcoming, theme: NummusTheme) -> some View {
        let employer = employers.first { $0.id == row.employerID }
        return HStack(spacing: 6) {
            if let employer, let color = AccentColor(rawValue: employer.colorKey) {
                Image(systemName: employer.iconName)
                    .foregroundStyle(color.color(using: theme))
                    .accessibilityHidden(true)
            }
            Text(row.name).font(.body)
        }
    }

    private func upcomingRows(
        now: Date, today: Date, bills: [BillOccurrence], agenda: PaymentAgenda?
    ) -> [Upcoming] {
        let bill = bills.min { ($0.day, $0.name) < ($1.day, $1.name) }
        let receipts = agenda?.entries.filter {
            !$0.payment.closed && $0.payment.payday != nil
        }.prefix(2)
        var rows: [Upcoming] = []
        if let bill {
            rows.append(
                Upcoming(
                    id: "bill", title: bill.day < today ? "Overdue bill" : "Next bill",
                    symbol: "calendar.badge.clock", name: bill.name, date: bill.day,
                    amount: amount(bill.remaining, accountID: bill.plan.accountID),
                    destination: .bill(bill.id), overdue: bill.day < today))
        }
        if let receipts {
            for entry in receipts {
                let pay = entry.payment
                guard let day = pay.payday else { continue }
                rows.append(
                    Upcoming(
                        id: pay.id, title: day < today ? "Unconfirmed income" : "Expected income",
                        symbol: "arrow.down.left", name: pay.source, date: day,
                        amount: try? pay.outstanding(),
                        destination: entry.periodID.map(Upcoming.Destination.period)
                            ?? entry.expectationID.map(Upcoming.Destination.income) ?? .calendar,
                        employerID: entry.employerID, overdue: day < today))
            }
        }
        if let shift = shifts.first(where: { $0.status == .scheduled && $0.start >= now }) {
            rows.append(
                Upcoming(
                    id: "shift", title: "Next shift", symbol: "clock",
                    name: employerName(shift.employerID), date: shift.start, amount: nil,
                    destination: .shift(shift.id), employerID: shift.employerID,
                    timeZone: TimeZone(identifier: shift.timeZoneIdentifier) ?? timeZone))
        }
        return rows.sorted { $0.date < $1.date }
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
        enum Destination {
            case bill(String)
            case shift(UUID)
            case period(UUID)
            case income(UUID)
            case calendar
        }

        let id: String
        let title: LocalizedStringKey
        let symbol: String
        let name: String
        let date: Date
        let amount: Money?
        let destination: Destination
        var employerID: UUID?
        var timeZone: TimeZone?
        var overdue = false

        func ink(using theme: NummusTheme) -> Color {
            switch symbol {
            case "arrow.down.left": theme.positive
            case "clock": theme.information
            default: theme.secondaryText
            }
        }
    }
}
private struct HomeLinkLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    var body: some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            NummusRowAccessory()
        }
        .frame(maxWidth: .infinity, minHeight: 44)
    }
}
extension View {
    fileprivate func homeCard(_ fill: Color) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(fill, in: RoundedRectangle(cornerRadius: 20))
    }
}
