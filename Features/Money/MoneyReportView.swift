import NummusCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct MoneyReportView: View {
    private enum Period: CaseIterable {
        case month, year

        var title: LocalizedStringKey { self == .month ? "Month" : "Year" }
        var component: Calendar.Component { self == .month ? .month : .year }
    }

    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.timeZone) private var timeZone
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query private var entries: [LedgerEntry]
    @Query private var funds: [SavingsFund]
    @Query private var movements: [FundMovement]
    @Query private var employers: [Employer]
    @Query private var payroll: [PayrollReceipt]
    private var forecast = PaymentAgendaSources()
    @Query private var billPlans: [BillPlan]
    @Query private var billRevisions: [BillScheduleRevision]
    @Query private var billEvents: [BillEvent]
    @Query private var billInstallments: [BillInstallment]
    @State private var period: Period = .month
    @State private var date: Date?
    @State private var currencySelection: Currency?
    @State private var accountID: UUID?
    @State private var document: CSVReportDocument?
    @State private var exports = false
    @State private var confirmsExport = false
    @State private var error: LocalizedStringKey?

    var body: some View {
        List {
            if let currency {
                filters(currency)
                if let window = calendar.dateInterval(of: period.component, for: date ?? today) {
                    let report = report(currency, in: window)
                    let portfolio = portfolio(currency, in: window)
                    summary(report)
                    if let portfolio { portfolioSection(portfolio) }
                    if period == .month {
                        monthReview(
                            report, currency: currency, window: window, portfolio: portfolio)
                    }
                    if let expected = forecastTotal(currency, window: window),
                        expected.minorUnits > 0
                    {
                        Section("Forecast") {
                            LabeledContent(
                                "Expected net still due",
                                value: expected.displayText(locale: locale))
                        }
                    }
                    breakdown("Income by source", for: report, kind: .income) {
                        $0.source ?? $0.employer ?? NummusLanguage.text("Unassigned")
                    }
                    breakdown(
                        "Income by employer", for: report, kind: .income, color: employerColor
                    ) {
                        $0.employer ?? NummusLanguage.text("Unassigned")
                    }
                    breakdown("Income by category", for: report, kind: .income) {
                        $0.category ?? NummusLanguage.text("Uncategorized")
                    }
                    breakdown("Spending by category", for: report, kind: .expense) {
                        $0.category ?? NummusLanguage.text("Uncategorized")
                    }
                    if !report.items.isEmpty || portfolio != nil {
                        Button {
                            document = CSVReportDocument(csv: report.csv(portfolio: portfolio))
                            confirmsExport = true
                        } label: {
                            Label("Export CSV", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .navigationTitle("Money reports")
        .alert("Export unencrypted CSV?", isPresented: $confirmsExport) {
            Button("Cancel", role: .cancel) {}
            Button("Export CSV") { exports = true }
        } message: {
            Text("The file contains financial activity. Save it somewhere private.")
        }
        .fileExporter(
            isPresented: $exports, document: document, contentType: .commaSeparatedText,
            defaultFilename: "Nummus money report"
        ) { result in
            if case .failure = result { error = "Unable to export the report." }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var calendar: Calendar { LedgerDates.calendar }
    private var today: Date { LedgerDates.today(in: timeZone) }

    private var currencies: [Currency] {
        Set(accounts.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
    }

    private var currency: Currency? {
        currencySelection
            ?? (currencies.contains(reportingCurrency) ? reportingCurrency : currencies.first)
    }

    private func filters(_ currency: Currency) -> some View {
        Section {
            Picker("Period", selection: $period) {
                ForEach(Period.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            HStack {
                Text(periodLabel).font(.headline)
                Spacer()
                Button {
                    move(-1)
                } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous period")
                Button {
                    move(1)
                } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next period")
            }
            if currencies.count > 1 {
                Picker(
                    "Currency",
                    selection: Binding(
                        get: { currency },
                        set: {
                            currencySelection = $0
                            accountID = nil
                        })
                ) {
                    ForEach(currencies, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            Picker("Account", selection: $accountID) {
                Text("All accounts").tag(UUID?.none)
                ForEach(accounts.filter { $0.currency == currency }) {
                    Text($0.name).tag(Optional($0.id))
                }
            }
        }
    }

    private var periodLabel: String {
        let format = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: .gmt).year()
        return (date ?? today).formatted(period == .month ? format.month(.wide) : format)
    }

    private func move(_ step: Int) {
        let start = calendar.dateInterval(of: period.component, for: date ?? today)?.start ?? today
        date = calendar.date(byAdding: period.component, value: step, to: start)
    }

    private func portfolio(_ currency: Currency, in window: DateInterval) -> MoneyReport.Portfolio?
    {
        guard window.start <= today,
            let lastDay = calendar.date(byAdding: .day, value: -1, to: window.end)
        else { return nil }
        let day = min(lastDay, today)
        let visible = accounts.filter { accountID == nil || accountID == $0.id }
        guard visible.contains(where: { $0.currency == currency && $0.openingDay <= day })
        else { return nil }
        let balances = FundBalances(
            accounts: visible, entries: entries, funds: funds, movements: movements)
        guard let snapshot = try? balances.totals(for: currency, through: day),
            let saved = try? balances.netContributions(for: currency, during: window)
        else { return nil }
        return MoneyReport.Portfolio(
            day: day, accountName: visible.first(where: { $0.id == accountID })?.name,
            balances: snapshot, saved: saved)
    }

    private func portfolioSection(_ report: MoneyReport.Portfolio) -> some View {
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: calendar, timeZone: .gmt)
        return Section {
            AvailableBalanceView(balance: report.balances, prominent: false)
            LabeledContent(
                "Net fund contributions", value: report.saved.displayText(locale: locale))
        } header: {
            Text("Balances on \(report.day.formatted(style))")
        } footer: {
            Text(
                "Fund movements change the reserved balance and are separate from income and expenses."
            )
        }
    }

    @ViewBuilder
    private func monthReview(
        _ current: MoneyReport, currency: Currency, window: DateInterval,
        portfolio: MoneyReport.Portfolio?
    ) -> some View {
        if let priorDay = calendar.date(byAdding: .day, value: -1, to: window.start),
            let priorWindow = calendar.dateInterval(of: .month, for: priorDay)
        {
            let previous = report(currency, in: priorWindow)
            let previousPortfolio = self.portfolio(currency, in: priorWindow)
            Section {
                DisclosureGroup("Compare with previous month") {
                    difference(
                        "Change in actual income", current: try? current.total(.income),
                        previous: try? previous.total(.income))
                    difference(
                        "Change in actual expenses", current: try? current.total(.expense),
                        previous: try? previous.total(.expense), reverseSign: true)
                    difference(
                        "Change in net contributions", current: portfolio?.saved,
                        previous: previousPortfolio?.saved)
                    recurringChanges(currency, window: window, previous: priorWindow)
                }
            }
        }
    }

    private func forecastTotal(_ currency: Currency, window: DateInterval) -> Money? {
        let start = max(today, window.start)
        let ids = Set(
            accounts.filter { $0.currency == currency && (accountID == nil || accountID == $0.id) }
                .map(\.id))
        guard let agenda = forecast.agenda(from: start, until: window.end, today: today) else {
            return nil
        }
        return try? Money.total(
            minorUnits: agenda.cashReceipts(from: today).filter { ids.contains($0.accountID) }.map(
                \.amount),
            currency: currency)
    }

    @ViewBuilder
    private func difference(
        _ title: LocalizedStringKey, current: Money?, previous: Money?, reverseSign: Bool = false
    ) -> some View {
        if let current, let previous,
            let result = try?
                (reverseSign ? previous.subtracting(current) : current.subtracting(previous))
        {
            LabeledContent(title, value: result.displayText(locale: locale))
        }
    }

    @ViewBuilder
    private func recurringChanges(
        _ currency: Currency, window: DateInterval, previous: DateInterval
    )
        -> some View
    {
        let ids = Set(
            accounts.filter { $0.currency == currency && (accountID == nil || accountID == $0.id) }
                .map(\.id))
        let plans = billPlans.filter { ids.contains($0.accountID) && $0.recurrence != .once }
        let current = Dictionary(
            grouping: BillOccurrence.make(
                plans: plans, events: billEvents, revisions: billRevisions,
                installments: billInstallments,
                in: window), by: \.plan.id)
        let prior = Dictionary(
            grouping: BillOccurrence.make(
                plans: plans, events: billEvents, revisions: billRevisions,
                installments: billInstallments,
                in: previous), by: \.plan.id)
        ForEach(plans) { plan in
            if let latest = current[plan.id]?.last, let earlier = prior[plan.id]?.last,
                latest.amount != earlier.amount
            {
                LabeledContent(
                    latest.name,
                    value: Money(
                        minorUnits: latest.amount - earlier.amount,
                        currency: currency
                    ).displayText(locale: locale)
                )
                .accessibilityHint("Recurring bill amount change")
            }
        }
    }

    private func report(_ currency: Currency, in window: DateInterval) -> MoneyReport {
        let byLedger = payroll.filter(\.wasReceived).reduce(into: [UUID: UUID]()) {
            result, receipt in
            if let id = receipt.ledgerID { result[id] = receipt.employerID }
        }
        return MoneyReport(
            currency: currency, window: window, accountID: accountID, accounts: accounts,
            entries: entries,
            employerByID: Dictionary(uniqueKeysWithValues: employers.map { ($0.id, $0.name) }),
            matchedEmployerByLedger: byLedger)
    }

    private func summary(_ report: MoneyReport) -> some View {
        Section {
            LabeledContent("Actual income", value: display(try? report.total(.income)))
            LabeledContent("Actual expenses", value: display(try? report.total(.expense)))
            LabeledContent("Transfer fees", value: display(try? report.total(.transferFee)))
            LabeledContent("Net activity") {
                Text(display(try? report.total())).font(.title2.bold().monospacedDigit())
            }
        } header: {
            Text("Actual activity")
        } footer: {
            Text(
                "Net activity excludes transfers of principal, opening balances, balance adjustments and previews."
            )
        }
    }

    @ViewBuilder
    private func breakdown(
        _ title: LocalizedStringKey, for report: MoneyReport, kind: MoneyReport.Kind,
        color: @escaping (String) -> Color? = { _ in nil }, label: (MoneyReport.Item) -> String
    ) -> some View {
        if let groups = try? report.breakdown(kind, by: label),
            let maximum = groups.first?.amount.minorUnits.magnitude
        {
            Section(title) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent(group.label, value: group.amount.displayText(locale: locale))
                        ProgressView(
                            value: Double(group.amount.minorUnits.magnitude), total: Double(maximum)
                        )
                        .tint(color(group.label) ?? NummusTheme(colorScheme: colorScheme).accent)
                        .accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private func employerColor(_ name: String) -> Color? {
        let matches = employers.filter { $0.name == name }
        guard matches.count == 1, let employer = matches.first else { return nil }
        return AccentColor(rawValue: employer.colorKey)?
            .color(using: NummusTheme(colorScheme: colorScheme))
    }

    private func display(_ amount: Money?) -> String {
        amount?.displayText(locale: locale) ?? NummusLanguage.text("Unavailable")
    }
}
struct CSVReportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    let csv: String

    init(csv: String) { self.csv = csv }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
            let csv = String(data: data, encoding: .utf8)
        else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.csv = csv
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(csv.utf8))
    }
}
