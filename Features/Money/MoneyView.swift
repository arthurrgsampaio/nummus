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
    @Query private var payroll: [PayrollReceipt]
    @State private var accountFilter: UUID?
    @State private var kindFilter: LedgerKind?
    @State private var showsHistory = false
    @State private var editor: Editor?
    @State private var selectedAccountID: UUID?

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
                }
            } else {
                List {
                    balanceSection
                    Section("Accounts") {
                        ForEach(accounts) { account in
                            Button {
                                selectedAccountID = account.id
                            } label: {
                                accountRow(account)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("money-account-row")
                            .accessibilityHint("View account history")
                        }
                    }
                    transactionsSection
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            editor = Editor(mode: .account(nil))
                        } label: {
                            Label("Add account", systemImage: "plus")
                        }
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    transactionMenu()
                }
            }
        }
        .navigationTitle("Money")
        .navigationDestination(item: $selectedAccountID) { id in
            if let account = accounts.first(where: { $0.id == id }) {
                accountDetail(account)
            }
        }
        .sheet(item: $editor) { editor in
            NavigationStack {
                switch editor.mode {
                case .account(let account):
                    AccountEditor(account: account, currency: reportingCurrency, today: today)
                case .transaction(let draft, let original):
                    TransactionEditor(
                        draft: draft, accounts: accounts,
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

    private var balanceSection: some View {
        let values = Dictionary(grouping: accounts, by: \.currencyCode)
        return Section("Balances") {
            ForEach(values.keys.sorted(), id: \.self) { code in
                if let group = values[code], let currency = Currency(rawValue: code),
                    let total = try? Money.total(
                        minorUnits: group.map { try $0.balance(entries: entries).minorUnits },
                        currency: currency)
                {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(code).font(.subheadline).foregroundStyle(.secondary)
                        Text(total.displayText(locale: locale))
                            .font(.largeTitle.bold().monospacedDigit())
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    Text("\(code) balance unavailable")
                }
            }
        }
    }

    private var transactionsSection: some View {
        let filtered = entries.filter { entry in
            (accountFilter.map { entry.accountIDs.contains($0) } ?? true)
                && (kindFilter == nil || entry.kind == kindFilter)
        }
        let visible = showsHistory ? filtered : Array(filtered.prefix(15))
        return Section {
            if accounts.count > 1 {
                Picker("Account", selection: $accountFilter) {
                    Text("All accounts").tag(UUID?.none)
                    ForEach(accounts) { account in
                        Text(account.name).tag(Optional(account.id))
                    }
                }
            }
            if !entries.isEmpty {
                Picker("Type", selection: $kindFilter) {
                    Text("All types").tag(LedgerKind?.none)
                    ForEach(LedgerKind.allCases, id: \.self) { kind in
                        Text(kind.title).tag(Optional(kind))
                    }
                }
            }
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

    private func transactionMenu(account: CashAccount? = nil) -> some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        return Menu {
            ForEach(LedgerKind.allCases, id: \.self) { kind in
                if kind != .transfer || accounts.count > 1 {
                    Button {
                        addTransaction(kind, account: account)
                    } label: {
                        Label(kind.title, systemImage: kind.symbol)
                    }
                }
            }
        } label: {
            Label("Add transaction", systemImage: "plus")
                .font(.headline)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.vertical, 4)
                .foregroundStyle(theme.onAccent)
                .background(theme.accent, in: RoundedRectangle(cornerRadius: 13))
                .contentShape(RoundedRectangle(cornerRadius: 13))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func accountRow(_ account: CashAccount) -> some View {
        let balance = try? account.balance(entries: entries)
        let theme = NummusTheme(colorScheme: colorScheme)
        let color = AccentColor(rawValue: account.colorKey) ?? .forest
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func accountDetail(_ account: CashAccount) -> some View {
        let history = entries.filter { $0.accountIDs.contains(account.id) }
        let balance = try? account.balance(entries: history)
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        return List {
            Section("Account balance") {
                if let balance {
                    Text(balance.displayText(locale: locale))
                        .font(.largeTitle.bold().monospacedDigit())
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
        .safeAreaInset(edge: .bottom, spacing: 0) { transactionMenu(account: account) }
    }

    @ViewBuilder
    private func transactionLink(_ entry: LedgerEntry, account: CashAccount? = nil) -> some View {
        if billEvents.contains(where: { $0.ledgerID == entry.id }) {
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
        } else if entry.reversedAt == nil {
            Button {
                editor = Editor(
                    mode: .transaction(
                        LedgerDraft(entry: entry, accounts: accounts, locale: locale), entry))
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
            Image(systemName: kind.symbol).foregroundStyle(.secondary).accessibilityHidden(true)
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

    private func addTransaction(_ kind: LedgerKind, account: CashAccount?) {
        guard
            let account = account ?? accounts.first(where: { $0.id == accountFilter })
                ?? accounts.first
        else { return }
        editor = Editor(
            mode: .transaction(LedgerDraft(kind: kind, accountID: account.id, day: today), nil))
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
