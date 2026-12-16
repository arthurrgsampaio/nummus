import NummusCore
import SwiftData
import SwiftUI

struct MoneyView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var localTimeZone
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query(sort: [
        SortDescriptor(\LedgerEntry.day, order: .reverse),
        SortDescriptor(\LedgerEntry.createdAt, order: .reverse),
    ]) private var entries: [LedgerEntry]
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var archives: [EmployerArchive]
    @Query private var billEvents: [BillEvent]
    @Query private var billInstallments: [BillInstallment]
    @Query private var accountArchives: [AccountArchive]
    @Query private var assignments: [SpendingAssignment]
    @Query private var payroll: [PayrollReceipt]
    @Query private var expectations: [ExpectedIncome]
    @Query private var funds: [SavingsFund]
    @Query private var fundMovements: [FundMovement]
    @Query private var fundTransfers: [FundTransfer]
    @State private var accountFilter: UUID?
    @State private var kindFilter: LedgerKind?
    @State private var currencyFilter: Currency?
    @State private var categoryFilter: String?
    @State private var sourceFilter: String?
    @State private var employerFilter: UUID?
    @State private var showsHistory = false
    @State private var dateFilter: DateFilter = .all
    @State private var fromDay = Date.distantPast
    @State private var throughDay = Date.distantPast
    @State private var editor: Editor?
    @State private var selectedAccountID: UUID?
    @State private var notificationExpectation: UUID?
    @Environment(BillNotificationRoute.self) private var reminderRoute

    var body: some View {
        Group {
            if accounts.isEmpty {
                ContentUnavailableView {
                    Label("No accounts yet", systemImage: "wallet.bifold")
                } description: {
                    Text("Add a bank account or cash balance to start tracking your money.")
                } actions: {
                    Button("Add account") { editor = Editor(mode: .account(nil)) }
                        .buttonStyle(.borderedProminent)
                        .nummusControlTint()
                }
            } else {
                List {
                    balanceSection
                    transactionsSection
                    if !activeAccounts.isEmpty {
                        Section("Accounts") { ForEach(activeAccounts) { accountLink($0) } }
                    }
                    if !archivedIDs.isEmpty {
                        Section {
                            DisclosureGroup("Archived accounts") {
                                ForEach(accounts.filter { archivedIDs.contains($0.id) }) {
                                    accountLink($0)
                                }
                            }
                        }
                    }
                    Section("Review") {
                        NavigationLink {
                            ExpectedIncomeView()
                        } label: {
                            NummusDestinationLabel(
                                title: "Expected income", icon: "calendar.badge.clock")
                        }
                        NavigationLink {
                            MoneyCategoriesView()
                        } label: {
                            NummusDestinationLabel(title: "Categories", icon: "tag")
                        }
                    }
                }
                .nummusCanvas()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    moneyActions
                }
            }
        }
        .navigationTitle("Money")
        .toolbar {
            if !accounts.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Reports") { MoneyReportView() }
                }
            }
        }
        .onChange(of: reminderRoute.expectationID, initial: true) { _, id in
            guard let id else { return }
            reminderRoute.expectationID = nil
            notificationExpectation = id
        }
        .navigationDestination(
            isPresented: Binding(
                get: { notificationExpectation != nil },
                set: { if !$0 { notificationExpectation = nil } })
        ) {
            if let record = expectations.first(where: { $0.id == notificationExpectation }) {
                ExpectedIncomeDetail(
                    entry: record, account: accounts.first { $0.id == record.accountID },
                    accounts: activeAccounts, today: today)
            } else {
                ContentUnavailableView("Expected income unavailable", systemImage: "wallet.bifold")
            }
        }
        .navigationDestination(item: $selectedAccountID) { id in
            if let account = accounts.first(where: { $0.id == id }) {
                accountDetail(account)
            }
        }
        .sheet(item: $editor) { editor in
            NavigationStack {
                switch editor.mode {
                case .account(let account):
                    AccountEditor(account: account, currency: reportingCurrency, today: today) {
                        selectedAccountID = nil
                        if accountFilter == account?.id { accountFilter = nil }
                    }
                case .transaction(let draft, let original):
                    TransactionEditor(
                        draft: draft, accounts: availableAccounts(for: original),
                        employers: availableEmployers(for: original),
                        today: today, original: original)
                }
            }
            .environment(\.calendar, LedgerDates.calendar)
            .environment(\.timeZone, .gmt)
        }
    }

    private var today: Date {
        LedgerDates.today(in: localTimeZone)
    }

    private var archivedIDs: Set<UUID> { Set(accountArchives.map(\.accountID)) }

    private var activeAccounts: [CashAccount] { availableAccounts(for: nil) }

    private func availableAccounts(for entry: LedgerEntry?) -> [CashAccount] {
        let archived = archivedIDs
        return accounts.filter {
            !archived.contains($0.id) || entry?.accountIDs.contains($0.id) == true
        }
    }

    private var balances: FundBalances {
        FundBalances(accounts: accounts, entries: entries, funds: funds, movements: fundMovements)
    }

    private var balanceSection: some View {
        let currencies = Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
        let primary = currencies.contains(reportingCurrency) ? reportingCurrency : currencies.first
        return Section("Balances") {
            if let primary {
                balance(for: primary, prominent: true)
            }
            if currencies.count > 1 {
                DisclosureGroup("Other currencies") {
                    ForEach(currencies.filter { $0 != primary }, id: \.self) { currency in
                        balance(for: currency, prominent: false)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func balance(for currency: Currency, prominent: Bool) -> some View {
        if let total = try? balances.totals(for: currency) {
            AvailableBalanceView(balance: total, prominent: prominent)
        } else {
            Text("\(currency.rawValue) balance unavailable")
        }
    }

    private var transactionsSection: some View {
        let currencies = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0.currency) })
        let matchedEmployers = payroll.filter(\.wasReceived).reduce(into: [UUID: UUID]()) {
            result, receipt in
            if let id = receipt.ledgerID { result[id] = receipt.employerID }
        }
        let filtered = entries.filter { entry in
            (accountFilter.map { entry.accountIDs.contains($0) } ?? true)
                && (kindFilter == nil || entry.kind == kindFilter) && includes(day: entry.day)
                && (currencyFilter == nil
                    || entry.accountIDs.contains { currencies[$0] == currencyFilter })
                && (categoryFilter == nil || entry.category == categoryFilter)
                && (sourceFilter == nil || (entry.kind == .income && entry.name == sourceFilter))
                && (employerFilter == nil
                    || (matchedEmployers[entry.id] ?? entry.employerID) == employerFilter)
        }
        let visible = showsHistory ? filtered : Array(filtered.prefix(5))
        return Section {
            if !entries.isEmpty { transactionFilters }
            if visible.isEmpty {
                Text("No transactions").foregroundStyle(.secondary)
            }
            ForEach(visible) { entry in transactionLink(entry) }
            if !showsHistory, filtered.count > visible.count {
                Button("View all transactions") { showsHistory = true }
            }
        } header: {
            Text(showsHistory ? "Transactions" : "Recent transactions")
        }
    }

    private var hasActiveFilters: Bool {
        accountFilter != nil || kindFilter != nil || currencyFilter != nil || categoryFilter != nil
            || sourceFilter != nil || employerFilter != nil || dateFilter != .all
    }

    private var transactionFilters: some View {
        DisclosureGroup {
            if accounts.count > 1 {
                Picker("Account", selection: $accountFilter) {
                    Text("All accounts").tag(UUID?.none)
                    ForEach(accounts) { account in
                        Text(account.name).tag(Optional(account.id))
                    }
                }
            }
            if !entries.isEmpty {
                Picker("Dates", selection: $dateFilter) {
                    ForEach(DateFilter.allCases, id: \.self) { filter in
                        Text(LocalizedStringKey(filter.rawValue)).tag(filter)
                    }
                }
                .onChange(of: dateFilter) {
                    if dateFilter == .custom, throughDay == .distantPast {
                        fromDay =
                            LedgerDates.calendar.dateInterval(of: .month, for: today)?.start
                            ?? today
                        throughDay = today
                    }
                }
                if dateFilter == .custom, throughDay != .distantPast {
                    Group {
                        DatePicker(
                            "From", selection: $fromDay, in: ...min(today, throughDay),
                            displayedComponents: .date)
                        DatePicker(
                            "Through", selection: $throughDay, in: min(fromDay, today)...today,
                            displayedComponents: .date)
                    }
                    .environment(\.calendar, LedgerDates.calendar)
                    .environment(\.timeZone, .gmt)
                }
                Picker("Type", selection: $kindFilter) {
                    Text("All types").tag(LedgerKind?.none)
                    ForEach(LedgerKind.allCases, id: \.self) { kind in
                        Text(kind.title).tag(Optional(kind))
                    }
                }
            }
            additionalFilters
            if hasActiveFilters {
                Button("Reset filters") {
                    accountFilter = nil
                    kindFilter = nil
                    dateFilter = .all
                    currencyFilter = nil
                    categoryFilter = nil
                    sourceFilter = nil
                    employerFilter = nil
                }
            }
        } label: {
            Label(
                hasActiveFilters ? "Filters applied" : "Filters",
                systemImage: "line.3.horizontal.decrease")
        }
        .accessibilityIdentifier("money-filters")
    }

    private var additionalFilters: some View {
        let categories = Set(entries.compactMap(\.category)).sorted()
        let incomeSources = Set(entries.filter { $0.kind == .income }.compactMap(\.name)).sorted()
        let currencies = Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
        return Group {
            if currencies.count > 1 {
                Picker("Currency", selection: $currencyFilter) {
                    Text("All currencies").tag(Currency?.none)
                    ForEach(currencies, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }
            }
            if !categories.isEmpty {
                Picker("Category", selection: $categoryFilter) {
                    Text("All categories").tag(String?.none)
                    ForEach(categories, id: \.self) { Text($0).tag(Optional($0)) }
                }
            }
            if !incomeSources.isEmpty {
                Picker("Income source", selection: $sourceFilter) {
                    Text("All sources").tag(String?.none)
                    ForEach(incomeSources, id: \.self) { Text($0).tag(Optional($0)) }
                }
            }
            if !employers.isEmpty {
                Picker("Employer", selection: $employerFilter) {
                    Text("All employers").tag(UUID?.none)
                    ForEach(employers) { Text($0.name).tag(Optional($0.id)) }
                }
            }
        }
    }

    private var moneyActions: some View {
        NummusActionBar {
            if activeAccounts.isEmpty {
                Button {
                    editor = Editor(mode: .account(nil))
                } label: {
                    NummusActionLabel(title: "Add account", icon: "building.columns")
                }
                .buttonStyle(.borderedProminent)
                .nummusControlTint()
            } else {
                Button {
                    addTransaction(.expense)
                } label: {
                    NummusActionLabel(title: "Add expense", icon: LedgerKind.expense.symbol)
                }
                .buttonStyle(.borderedProminent)
                .nummusControlTint()
                Button {
                    addTransaction(.income)
                } label: {
                    NummusActionLabel(title: "Add income", icon: LedgerKind.income.symbol)
                }
                .buttonStyle(.bordered)
                moreMoneyActions
            }
        }
    }

    private var moreMoneyActions: some View {
        Menu {
            Button {
                editor = Editor(mode: .account(nil))
            } label: {
                Label("Add account", systemImage: "building.columns")
            }
            if activeAccounts.count > 1 {
                Button {
                    addTransaction(.transfer)
                } label: {
                    Label(LedgerKind.transfer.title, systemImage: LedgerKind.transfer.symbol)
                }
            }
            Button {
                addTransaction(.adjustment)
            } label: {
                Label(LedgerKind.adjustment.title, systemImage: LedgerKind.adjustment.symbol)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel("Money actions")
    }

    private func transactionMenu(account: CashAccount) -> some View {
        NummusActionBar {
            Menu {
                ForEach(LedgerKind.allCases, id: \.self) { kind in
                    if kind != .transfer || activeAccounts.count > 1 {
                        Button {
                            addTransaction(kind, account: account)
                        } label: {
                            Label(kind.title, systemImage: kind.symbol)
                        }
                    }
                }
            } label: {
                NummusActionLabel(title: "Add transaction", icon: "plus")
            }
            .buttonStyle(.borderedProminent)
            .nummusControlTint()
        }
    }

    private func accountLink(_ account: CashAccount) -> some View {
        Button {
            selectedAccountID = account.id
        } label: {
            accountRow(account)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("money-account-row")
        .accessibilityHint("View account history")
    }

    private func accountRow(_ account: CashAccount) -> some View {
        let balance = try? balances.snapshot(for: account).unreserved
        let theme = NummusTheme(colorScheme: colorScheme)
        let color = AccentColor(rawValue: account.colorKey) ?? .indigo
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: account.kind.iconName)
                .foregroundStyle(color.color(using: theme))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(account.name).font(.headline)
                Text("\(account.currencyCode) · \(Text(account.kind.title))")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let balance {
                    Text(balance.displayText(locale: locale)).font(.title3.bold().monospacedDigit())
                } else {
                    Text("Balance unavailable").foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            NummusRowAccessory()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func accountDetail(_ account: CashAccount) -> some View {
        let history = entries.filter { $0.accountIDs.contains(account.id) }
        let balance = try? balances.snapshot(for: account)
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        return List {
            Section("Account balance") {
                if archivedIDs.contains(account.id) {
                    Label("Archived account", systemImage: "archivebox").foregroundStyle(.secondary)
                }
                if let balance {
                    AvailableBalanceView(balance: balance)
                    if balance.reserved.minorUnits > 0, balance.unreserved.minorUnits < 0 {
                        Label(
                            "Reserved amount exceeds this account balance",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.subheadline).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Balance unavailable")
                }
                if let currency = account.currency {
                    let opening = Money(minorUnits: account.openingMinorUnits, currency: currency)
                    LabeledContent("Opening balance", value: opening.displayText(locale: locale))
                }
                LabeledContent("Opening date", value: account.openingDay.formatted(style))
            }
            Section("Transactions") {
                if history.isEmpty {
                    Text("No transactions for this account").foregroundStyle(.secondary)
                }
                ForEach(history) { entry in transactionLink(entry, account: account) }
            }
        }
        .navigationTitle(account.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit account") { editor = Editor(mode: .account(account)) }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !archivedIDs.contains(account.id) { transactionMenu(account: account) }
        }
    }

    @ViewBuilder
    private func transactionLink(_ entry: LedgerEntry, account: CashAccount? = nil) -> some View {
        if billEvents.contains(where: { $0.ledgerID == entry.id })
            || billInstallments.contains(where: { $0.ledgerID == entry.id })
        {
            VStack(alignment: .leading, spacing: 4) {
                transactionRow(entry, account: account)
                Text("Bill payment · Manage in Budget")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else if payroll.contains(where: { $0.wasReceived && $0.ledgerID == entry.id }) {
            VStack(alignment: .leading, spacing: 4) {
                transactionRow(entry, account: account)
                Text("Payroll receipt · Manage in Work")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else if fundTransfers.contains(where: { $0.ledgerID == entry.id }) {
            VStack(alignment: .leading, spacing: 4) {
                transactionRow(entry, account: account)
                Text("Fund transfer · Manage in Funds").font(.caption).foregroundStyle(.secondary)
                if entry.reversedAt != nil {
                    Text("Reversed").font(.caption.bold()).foregroundStyle(.secondary)
                }
            }
        } else if expectations.contains(where: { $0.isReceived && $0.ledgerID == entry.id }) {
            VStack(alignment: .leading, spacing: 4) {
                transactionRow(entry, account: account)
                Text("Expected income receipt · Manage in Expected income").font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else if entry.reversedAt == nil {
            Button {
                editor = Editor(
                    mode: .transaction(
                        LedgerDraft(
                            entry: entry, accounts: accounts, locale: locale,
                            spendingBucket: assignments.first { $0.ledgerID == entry.id }?.bucket),
                        entry))
            } label: {
                transactionRow(entry, account: account)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("money-transaction-row")
            .accessibilityHint("Edit transaction")
        } else {
            transactionRow(entry, account: account).foregroundStyle(.secondary)
        }
    }

    private func transactionRow(_ entry: LedgerEntry, account: CashAccount?) -> some View {
        let source = accounts.first { $0.id == entry.accountID }
        let target = accounts.first { $0.id == entry.destinationID }
        let employer = employers.first { $0.id == entry.employerID }
        let kind = entry.kind ?? .adjustment
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: kind.symbol)
                .foregroundStyle(
                    kind == .income ? NummusTheme(colorScheme: colorScheme).positive : .secondary
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                if let source, let target {
                    Text("\(source.name) → \(target.name)").font(.headline)
                } else if let name = entry.name ?? employer?.name {
                    Text(name).font(.headline)
                    Text(kind.title).font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text(kind.title).font(.headline)
                }
                if let amount = transactionAmount(entry, account: account, source: source) {
                    Text(amount.displayText(locale: locale)).font(.headline.monospacedDigit())
                }
                if account == nil, let targetCurrency = target?.currency,
                    let received = entry.receivedAmount,
                    targetCurrency != source?.currency
                {
                    Text(
                        "Received \(Money(minorUnits: received, currency: targetCurrency).displayText(locale: locale))"
                    )
                    .foregroundStyle(.secondary)
                }
                Text(detail(for: entry, account: target == nil ? source : nil))
                    .font(.subheadline).foregroundStyle(.secondary)
                if entry.transferFee > 0, let currency = source?.currency,
                    account == nil || account?.id == source?.id
                {
                    let fee = Money(minorUnits: entry.transferFee, currency: currency).displayText(
                        locale: locale)
                    Text(account == nil ? "Fee \(fee)" : "Includes \(fee) fee")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if entry.reversedAt != nil {
                    Text("Reversed").font(.caption.bold()).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func transactionAmount(
        _ entry: LedgerEntry, account: CashAccount?, source: CashAccount?
    ) -> Money? {
        if let account, let currency = account.currency, let amount = entry.movement(in: account.id)
        {
            return Money(minorUnits: amount, currency: currency)
        }
        guard let currency = source?.currency else { return nil }
        return Money(
            minorUnits: entry.kind == .expense ? -entry.amount : entry.amount, currency: currency)
    }

    private func detail(for entry: LedgerEntry, account: CashAccount?) -> String {
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        return [account?.name, entry.category, entry.day.formatted(style), entry.note]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func availableEmployers(for entry: LedgerEntry?) -> [Employer] {
        let archived = Set(archives.map(\.employerID))
        return employers.filter { !archived.contains($0.id) || $0.id == entry?.employerID }
    }

    private func addTransaction(_ kind: LedgerKind, account: CashAccount? = nil) {
        guard
            let account = account ?? activeAccounts.first(where: { $0.id == accountFilter })
                ?? activeAccounts.first
        else { return }
        editor = Editor(
            mode: .transaction(LedgerDraft(kind: kind, accountID: account.id, day: today), nil))
    }

    private func includes(day: Date) -> Bool {
        let calendar = LedgerDates.calendar
        switch dateFilter {
        case .all:
            return true
        case .thisMonth, .lastMonth:
            guard let month = calendar.dateInterval(of: .month, for: today) else { return false }
            if dateFilter == .thisMonth { return day >= month.start && day < month.end }
            guard let start = calendar.date(byAdding: .month, value: -1, to: month.start) else {
                return false
            }
            return day >= start && day < month.start
        case .custom:
            return day >= calendar.startOfDay(for: fromDay)
                && day <= calendar.startOfDay(for: throughDay)
        }
    }

    private enum DateFilter: String, CaseIterable {
        case all = "All dates"
        case thisMonth = "This month"
        case lastMonth = "Last month"
        case custom = "Custom range"
    }

    private struct Editor: Identifiable {
        enum Mode {
            case account(CashAccount?)
            case transaction(LedgerDraft, LedgerEntry?)
        }

        let id = UUID()
        let mode: Mode
    }
}
