import NummusCore
import SwiftData
import SwiftUI

struct FundsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var transfers: [FundTransfer]
    @State private var reversesMovement: FundMovement?
    @State private var transferError: LocalizedStringKey?
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(SettingsView.reportingCurrencyKey) private var reporting: Currency = .eur
    @Query(sort: \SavingsFund.name) private var funds: [SavingsFund]
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query private var accountArchives: [AccountArchive]
    @Query(sort: [
        SortDescriptor(\FundMovement.day, order: .reverse),
        SortDescriptor(\FundMovement.createdAt, order: .reverse),
    ]) private var movements: [FundMovement]
    @State private var selectedFundID: UUID?
    @State private var editor: Editor?

    let openMoney: () -> Void

    var body: some View {
        Group {
            if funds.isEmpty {
                ContentUnavailableView {
                    Label("No funds yet", systemImage: "banknote")
                } description: {
                    Text("Set money aside for a goal from an existing account.")
                } actions: {
                    if activeAccounts.isEmpty {
                        Button("Open Money", action: openMoney).buttonStyle(.borderedProminent)
                            .nummusControlTint()
                    } else {
                        Button("Create fund", action: newFund).buttonStyle(.borderedProminent)
                            .nummusControlTint()
                    }
                }
            } else {
                List {
                    reservedOverview
                    Section("Your funds") {
                        ForEach(funds) { fund in
                            VStack(alignment: .leading, spacing: 8) {
                                Button {
                                    selectedFundID = fund.id
                                } label: {
                                    HStack {
                                        fundCard(fund)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        NummusRowAccessory()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("fund-row")

                                if let account = account(for: fund),
                                    !archivedIDs.contains(account.id),
                                    let currency = account.currency,
                                    let saved = try? fund.reserved(
                                        currency: currency, movements: movements)
                                {
                                    Button {
                                        editor = Editor(
                                            mode: .movement(fund, account, saved, false))
                                    } label: {
                                        Label("Add money", systemImage: "plus")
                                            .frame(minHeight: 44)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityHint(Text(fund.name))
                                }
                            }
                        }
                    }
                }
                .nummusCanvas()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !activeAccounts.isEmpty {
                        NummusActionBar {
                            Button(action: newFund) {
                                NummusActionLabel(title: "Create fund", icon: "plus")
                            }
                            .buttonStyle(.borderedProminent)
                            .nummusControlTint()
                        }
                    }
                }
            }
        }
        .navigationTitle("Funds")
        .alert(
            "Reverse linked transfer?", isPresented: confirmsTransfer, presenting: reversesMovement
        ) { movement in
            Button("Cancel", role: .cancel) {}
            Button("Reverse transfer", role: .destructive) {
                guard let link = transfers.first(where: { $0.movementID == movement.id }) else {
                    return
                }
                do { try link.reverse(movement, in: modelContext) } catch {
                    transferError = FundIssue.message(for: error)
                }
            }
        } message: { _ in
            Text("Money will reverse the transfer and Funds will record the opposite movement.")
        }
        .modifier(LedgerSaveAlert(error: $transferError))
        .navigationDestination(item: $selectedFundID) { id in
            if let fund = funds.first(where: { $0.id == id }), let account = account(for: fund) {
                detail(fund, account: account)
            }
        }
        .sheet(item: $editor) { route in
            NavigationStack {
                switch route.mode {
                case .profile(let fund, let account):
                    FundEditor(
                        fund: fund, account: account,
                        accounts: fund == nil ? activeAccounts : accounts, today: today,
                        locale: locale)
                case .movement(let fund, let account, let balance, let withdrawal):
                    FundMovementForm(
                        fund: fund, account: account, current: balance, isWithdrawal: withdrawal,
                        today: today,
                        otherAccounts: archivedIDs.contains(account.id) ? [] : activeAccounts)
                }
            }
            .environment(\.calendar, LedgerDates.calendar)
            .environment(\.timeZone, .gmt)
        }
    }

    private var confirmsTransfer: Binding<Bool> {
        Binding(get: { reversesMovement != nil }, set: { if !$0 { reversesMovement = nil } })
    }

    private var archivedIDs: Set<UUID> { Set(accountArchives.map(\.accountID)) }

    private var activeAccounts: [CashAccount] {
        let archived = archivedIDs
        return accounts.filter { !archived.contains($0.id) }
    }

    private var currencies: [Currency] {
        Set(funds.compactMap { account(for: $0)?.currency }).sorted { $0.rawValue < $1.rawValue }
    }

    private var reservedOverview: some View {
        let primary = currencies.contains(reporting) ? reporting : currencies.first
        return Section("Total reserved") {
            if let primary {
                reservedTotal(primary)
                    .font(.title2.bold().monospacedDigit())
            }
            if currencies.count > 1 {
                DisclosureGroup("Other currencies") {
                    ForEach(currencies.filter { $0 != primary }, id: \.self) { reservedTotal($0) }
                }
            }
        }
    }

    private func reservedTotal(_ currency: Currency) -> some View {
        let ids = Set(funds.filter { account(for: $0)?.currency == currency }.map(\.id))
        let amounts = movements.filter { ids.contains($0.fundID) }.map(\.minorUnits)
        let total = try? Money.total(minorUnits: amounts, currency: currency)
        return AdaptiveMetricRow {
            Text(currency.rawValue)
        } value: {
            if let total {
                Text(total.displayText(locale: locale))
            } else {
                Text("Balance unavailable")
            }
        }
    }

    private var today: Date { LedgerDates.today(in: timeZone) }

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale,
            calendar: LedgerDates.calendar, timeZone: .gmt)
    }

    private func account(for fund: SavingsFund) -> CashAccount? {
        accounts.first { $0.id == fund.accountID }
    }

    private func newFund() {
        guard let account = activeAccounts.first else { return }
        editor = Editor(mode: .profile(nil, account))
    }

    private func fundCard(_ fund: SavingsFund) -> some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let tint = (AccentColor(rawValue: fund.colorKey) ?? .indigo).color(using: theme)
        return VStack(alignment: .leading, spacing: 8) {
            Label(fund.name, systemImage: fund.iconName).font(.headline).foregroundStyle(tint)
            if let account = account(for: fund), let currency = account.currency,
                let saved = try? fund.reserved(currency: currency, movements: movements)
            {
                let target = Money(minorUnits: fund.target, currency: currency)
                let ratio = Decimal(saved.minorUnits) / Decimal(fund.target)
                Text(saved.displayText(locale: locale)).font(.title.bold().monospacedDigit())
                ProgressView(value: NSDecimalNumber(decimal: min(max(ratio, 0), 1)).doubleValue)
                    .tint(tint)
                    .accessibilityLabel("Goal progress")
                    .accessibilityValue(Text(ratio.formatted(.percent.locale(locale))))
                AdaptiveMetricRow {
                    Text("Goal")
                } value: {
                    Text(target.displayText(locale: locale))
                }
                .foregroundStyle(.secondary)
                if let deadline = fund.deadline {
                    Text("Target date \(deadline.formatted(dateStyle))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            } else {
                Text("Balance unavailable").foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private func detail(_ fund: SavingsFund, account: CashAccount) -> some View {
        let history = movements.filter { $0.fundID == fund.id }
        return List {
            Section("Reserved") {
                fundCard(fund)
                AdaptiveMetricRow {
                    Text("Linked account")
                } value: {
                    Text(account.name)
                }
            }
            if let currency = account.currency,
                let saved = try? fund.reserved(currency: currency, movements: history)
            {
                Section {
                    if archivedIDs.contains(account.id) {
                        Text("Restore the linked account to add money.").foregroundStyle(.secondary)
                    } else {
                        Button {
                            editor = Editor(mode: .movement(fund, account, saved, false))
                        } label: {
                            Label("Add money", systemImage: "plus")
                        }
                    }
                    Button {
                        editor = Editor(mode: .movement(fund, account, saved, true))
                    } label: {
                        Label("Withdraw", systemImage: "arrow.up.right")
                    }
                    .disabled(saved.minorUnits == 0)
                }
                Section("Movements") {
                    if history.isEmpty {
                        Text("No movements yet").foregroundStyle(.secondary)
                    }
                    ForEach(history) { movement in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(
                                movement.minorUnits > 0 ? "Manual deposit" : "Withdrawal",
                                value: Money(minorUnits: movement.minorUnits, currency: currency)
                                    .displayText(locale: locale))
                            Text(movement.day.formatted(dateStyle)).foregroundStyle(.secondary)
                            if let note = movement.note { Text(note).foregroundStyle(.secondary) }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("fund-movement-row")
                        if let link = transfers.first(where: { $0.movementID == movement.id }) {
                            if link.reversalID == nil {
                                Button("Reverse linked transfer", role: .destructive) {
                                    reversesMovement = movement
                                }
                            } else {
                                Text("Transfer reversed").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    NavigationLink {
                        FundPaydayPlanView(fund: fund, account: account, saved: saved)
                    } label: {
                        NummusDestinationLabel(
                            title: "Contributions by payday", icon: "calendar.badge.clock")
                    }
                }
            }
        }
        .navigationTitle(fund.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit fund") { editor = Editor(mode: .profile(fund, account)) }
            }
        }
    }

    private struct Editor: Identifiable {
        enum Mode {
            case profile(SavingsFund?, CashAccount)
            case movement(SavingsFund, CashAccount, Money, Bool)
        }
        let id = UUID()
        let mode: Mode
    }
}
