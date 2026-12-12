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
    let openFunds: () -> Void

    var body: some View {
        LocalStorageView {
            HomeOverview(
                openMoney: openMoney, openWork: openWork, openBudget: openBudget,
                openFunds: openFunds)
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
    @Query private var payroll: [PayrollPeriod]
    @Query private var payrollLinks: [PayrollPeriodReceipt]
    @Query private var payrollReceipts: [PayrollReceipt]
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query private var entries: [LedgerEntry]
    @Query private var funds: [SavingsFund]
    @Query private var movements: [FundMovement]
    @Query private var plans: [BillPlan]
    @Query private var billEvents: [BillEvent]
    @Query private var billRevisions: [BillScheduleRevision]
    @Query private var billInstallments: [BillInstallment]
    @Query private var employers: [Employer]
    @Query private var expectations: [ExpectedIncome]
    @Query(sort: \ShiftRecord.start) private var shifts: [ShiftRecord]
    @Query private var archives: [AccountArchive]
    @State private var selectedMonth: Date?

    let openMoney: () -> Void
    let openWork: () -> Void
    let openBudget: () -> Void
    let openFunds: () -> Void

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let now = Date.now
        let today = LedgerDates.today(in: timeZone, now: now)
        let calendar = LedgerDates.calendar
        let month = calendar.dateInterval(of: .month, for: max(selectedMonth ?? today, today))
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if accounts.isEmpty {
                    VStack(spacing: 12) {
                        NummusMark()
                        Text("Your time. Your money. Your future.").font(.title2.bold())
                        Button("Set up an account", action: openMoney).buttonStyle(
                            .borderedProminent)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                } else {
                    balanceSection(theme)
                    if let month {
                        monthSelector(month, today: today)
                        let pending = BillOccurrence.pending(
                            plans: plans, events: billEvents, revisions: billRevisions,
                            installments: billInstallments, before: month.end)
                        headroomSection(theme, pending: pending, today: today, end: month.end)
                        billsSection(theme, pending: pending, today: today)
                        let upcoming = DateInterval(start: max(today, month.start), end: month.end)
                        expectedSection(theme, window: upcoming)
                        payrollSection(theme, window: upcoming)
                    }
                }
                if let month, let start = localMidnight(month.start),
                    let end = localMidnight(month.end),
                    max(start, now) < end
                {
                    shiftsSection(theme, window: DateInterval(start: max(start, now), end: end))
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

    private func localMidnight(_ day: Date) -> Date? {
        let date = LedgerDates.calendar.dateComponents([.year, .month, .day], from: day)
        var calendar = LedgerDates.calendar
        calendar.timeZone = timeZone
        return calendar.date(from: date)
    }

    private func monthSelector(_ month: DateInterval, today: Date) -> some View {
        let format = Date.FormatStyle(
            locale: locale, calendar: LedgerDates.calendar, timeZone: .gmt
        ).month(.wide).year()
        return HStack {
            Button {
                selectedMonth = LedgerDates.calendar.date(
                    byAdding: .month, value: -1, to: month.start)
            } label: {
                Label("Previous month", systemImage: "chevron.left").labelStyle(.iconOnly)
            }
            .disabled(month.start <= today)
            Spacer()
            Text(month.start.formatted(format)).font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                selectedMonth = month.end
            } label: {
                Label("Next month", systemImage: "chevron.right").labelStyle(.iconOnly)
            }
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private func headroomSection(
        _ theme: NummusTheme, pending: [BillOccurrence], today: Date, end: Date
    ) -> some View {
        let archived = Set(archives.map(\.accountID))
        let active = accounts.filter { !archived.contains($0.id) }
        let balances = FundBalances(
            accounts: accounts, entries: entries, funds: funds, movements: movements)
        if !active.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader("Safe to spend", actionTitle: "Budget", action: openBudget)
                ForEach(active) { account in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(account.name).font(.subheadline.bold())
                        if let flow = forecast(
                            for: account, balances: balances, pending: pending,
                            today: today, end: end)
                        {
                            LabeledContent("Available after bills") {
                                Text(flow.conservativeHeadroom.displayText(locale: locale))
                                    .font(.headline.monospacedDigit())
                            }
                            if !flow.receipts.isEmpty {
                                LabeledContent(
                                    "With expected receipts",
                                    value: flow.projectedHeadroom.displayText(locale: locale))
                            }
                            if flow.firstShortfall != nil {
                                Label(
                                    "Projected shortfall", systemImage: "exclamationmark.triangle"
                                )
                                .foregroundStyle(theme.warning)
                            }
                        } else {
                            Text("Projection unavailable").foregroundStyle(theme.secondaryText)
                        }
                    }
                    .padding(12)
                    .background(theme.accentSurface, in: RoundedRectangle(cornerRadius: 13))
                }
                Text("Uses posted balances, reserves and unpaid bills. Other spending is excluded.")
                    .font(.footnote).foregroundStyle(theme.secondaryText)
            }
        }
    }

    private func forecast(
        for account: CashAccount, balances: FundBalances, pending: [BillOccurrence], today: Date,
        end: Date
    ) -> BillCashFlow? {
        guard let opening = try? balances.snapshot(for: account, through: today).unreserved
        else { return nil }
        let payrollForecast = payroll.compactMap { period -> BillCashFlow.Receipt? in
            guard period.accountID == account.id, period.currency == account.currency,
                let outstanding = PayrollPeriods.outstanding(
                    for: period, links: payrollLinks, receipts: payrollReceipts)
            else { return nil }
            return BillCashFlow.Receipt(
                id: period.id, name: "", accountID: account.id, dueDay: period.payday,
                amount: outstanding.minorUnits)
        }
        return try? BillCashFlow(
            account: account, opening: opening, pending: pending, today: today, end: end,
            expected: expectations, payroll: payrollForecast)
    }

    private func balanceSection(_ theme: NummusTheme) -> some View {
        let balances = FundBalances(
            accounts: accounts, entries: entries, funds: funds, movements: movements)
        let currencies = Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
        let hasUnbackedReserve = accounts.contains { account in
            guard let snapshot = try? balances.snapshot(for: account) else { return false }
            return snapshot.reserved.minorUnits > 0 && snapshot.unreserved.minorUnits < 0
        }

        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Actual balances", actionTitle: "Money", action: openMoney)
            if currencies.contains(where: { $0 != reporting }),
                let converted = try? ConvertedBalances(
                    balances: balances, reporting: reporting, quotes: quotes)
            {
                convertedSummary(converted, theme: theme)
            }
            ForEach(currencies, id: \.self) { currency in
                VStack(alignment: .leading, spacing: 6) {
                    Text(currency.rawValue).font(.subheadline).foregroundStyle(theme.secondaryText)
                    if let total = try? balances.totals(for: currency) {
                        Text(total.actual.displayText(locale: locale))
                            .font(.largeTitle.bold().monospacedDigit())
                            .accessibilityIdentifier("home-actual-balance")
                        LabeledContent(
                            "Reserved", value: total.reserved.displayText(locale: locale))
                        LabeledContent("Unreserved") {
                            Text(total.unreserved.displayText(locale: locale))
                                .accessibilityIdentifier("home-unreserved-balance")
                        }
                        .foregroundStyle(theme.accent)
                    } else {
                        Text("Balance unavailable").foregroundStyle(theme.secondaryText)
                    }
                }
                .padding(16)
                .background(theme.accentSurface.gradient, in: RoundedRectangle(cornerRadius: 17))
            }
            if hasUnbackedReserve {
                Label(
                    "A reservation exceeds the balance in its linked account",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.subheadline).foregroundStyle(theme.warning)
            }
            if !funds.isEmpty {
                Button("View funds", action: openFunds).buttonStyle(.borderless)
            }
        }
    }

    private func convertedSummary(_ converted: ConvertedBalances, theme: NummusTheme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if converted.missing.isEmpty {
                LabeledContent(
                    "Converted total", value: converted.actual.displayText(locale: locale))
                LabeledContent(
                    "Converted unreserved", value: converted.free.displayText(locale: locale))
            } else {
                LabeledContent(
                    "Converted subtotal", value: converted.actual.displayText(locale: locale))
                let codes = converted.missing.map(\.rawValue).joined(separator: ", ")
                Text("Missing rates for \(codes)").font(.subheadline).foregroundStyle(theme.warning)
            }
            if converted.usedQuotes.contains(where: {
                !$0.isManual && Date.now.timeIntervalSince($0.quotedAt) > 4 * 86_400
            }) {
                Text("Some reference rates are more than four days old.").font(.subheadline)
                    .foregroundStyle(theme.warning)
            }
            if !converted.usedQuotes.isEmpty {
                Text("Reporting estimate").font(.caption).foregroundStyle(theme.secondaryText)
            }
        }
        .padding(16)
        .background(theme.accentSurface.gradient, in: RoundedRectangle(cornerRadius: 17))
    }

    private func billsSection(
        _ theme: NummusTheme, pending: [BillOccurrence], today: Date
    ) -> some View {
        let upcoming = pending.sorted { ($0.day, $0.name) < ($1.day, $1.name) }
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale,
            calendar: LedgerDates.calendar, timeZone: .gmt)
        return VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Bills through month-end", actionTitle: "Budget", action: openBudget)
            if upcoming.isEmpty {
                Text("No unpaid bills through month-end").foregroundStyle(theme.secondaryText)
            } else {
                ForEach(upcoming.prefix(3)) { bill in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bill.name).font(.headline)
                        Text(bill.day.formatted(style)).font(.subheadline).foregroundStyle(
                            theme.secondaryText)
                        if let currency = accounts.first(where: { $0.id == bill.plan.accountID })?
                            .currency
                        {
                            Text(
                                Money(minorUnits: bill.remaining, currency: currency).displayText(
                                    locale: locale)
                            )
                            .font(.headline.monospacedDigit())
                        }
                        if bill.day < today {
                            Label("Overdue", systemImage: "exclamationmark.circle")
                                .font(.caption).foregroundStyle(theme.warning)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 13))
                }
            }
        }
    }

    @ViewBuilder
    private func expectedSection(_ theme: NummusTheme, window: DateInterval) -> some View {
        let upcoming = expectations.filter { income in
            income.isOpen && (income.dueDay.map { $0 >= window.start && $0 < window.end } ?? false)
        }
        .sorted {
            ($0.dueDay ?? .distantFuture, $0.name) < ($1.dueDay ?? .distantFuture, $1.name)
        }
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader("Expected income", actionTitle: "Money", action: openMoney)
                ForEach(upcoming.prefix(3)) { expectation in
                    if let day = expectation.dueDay,
                        let currency = accounts.first(where: { $0.id == expectation.accountID })?
                            .currency
                    {
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(
                                expectation.name,
                                value: Money(minorUnits: expectation.amount, currency: currency)
                                    .displayText(locale: locale))
                            let style = Date.FormatStyle(
                                date: .abbreviated, time: .omitted, locale: locale,
                                calendar: LedgerDates.calendar, timeZone: .gmt)
                            Text(day.formatted(style)).font(.subheadline).foregroundStyle(
                                theme.secondaryText)
                        }
                        .padding(12)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 13))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func payrollSection(_ theme: NummusTheme, window: DateInterval) -> some View {
        let upcoming = payroll.filter { $0.payday >= window.start && $0.payday < window.end }
            .sorted { $0.payday < $1.payday }
            .compactMap { period -> (UUID, String, Money, Date)? in
                guard
                    let amount = PayrollPeriods.outstanding(
                        for: period, links: payrollLinks, receipts: payrollReceipts)
                else { return nil }
                let name =
                    employers.first { $0.id == period.employerID }?.name
                    ?? NummusLanguage.text("Employer")
                return (period.id, name, amount, period.payday)
            }
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader("Expected payroll", actionTitle: "Work", action: openWork)
                ForEach(Array(upcoming.prefix(3)), id: \.0) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(item.1, value: item.2.displayText(locale: locale))
                        let style = Date.FormatStyle(
                            date: .abbreviated, time: .omitted, locale: locale,
                            calendar: LedgerDates.calendar, timeZone: .gmt)
                        Text(item.3.formatted(style)).font(.subheadline).foregroundStyle(
                            theme.secondaryText)
                    }
                    .padding(12)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 13))
                }
            }
        }
    }

    private func shiftsSection(_ theme: NummusTheme, window: DateInterval) -> some View {
        let upcoming = shifts.filter {
            $0.status == .scheduled && $0.start >= window.start && $0.start < window.end
        }
        return VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Upcoming shifts", actionTitle: "Work", action: openWork)
            if upcoming.isEmpty {
                Text("No upcoming shifts").foregroundStyle(theme.secondaryText)
            } else {
                ForEach(upcoming.prefix(3)) { shift in
                    let employer = employers.first { $0.id == shift.employerID }
                    let color = (employer.flatMap { AccentColor(rawValue: $0.colorKey) } ?? .indigo)
                        .color(using: theme)
                    let style = Date.FormatStyle(
                        date: .abbreviated, time: .shortened, locale: locale,
                        timeZone: TimeZone(identifier: shift.timeZoneIdentifier) ?? timeZone)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(employer?.name ?? NummusLanguage.text("Employer")).font(.headline)
                            .foregroundStyle(color)
                        Text(shift.start.formatted(style)).font(.subheadline).foregroundStyle(
                            theme.secondaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 13))
                }
            }
        }
    }

    private func sectionHeader(
        _ title: LocalizedStringKey, actionTitle: LocalizedStringKey, action: @escaping () -> Void
    )
        -> some View
    {
        HStack {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(actionTitle, action: action).buttonStyle(.borderless)
        }
    }
}
