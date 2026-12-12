import NummusCore
import SwiftData
import SwiftUI

struct PayrollView: View {
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query(sort: \PayrollReceipt.receivedDay, order: .reverse) private var receipts:
        [PayrollReceipt]
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var archives: [EmployerArchive]
    @State private var selectedReceipt: UUID?
    @State private var showsEditor = false
    @State private var employerFilter: UUID?

    init(employerID: UUID? = nil) {
        _employerFilter = State(initialValue: employerID)
    }

    var body: some View {
        List {
            if employers.count > 1 {
                Picker("Employer", selection: $employerFilter) {
                    Text("All employers").tag(UUID?.none)
                    ForEach(employers) { employer in Text(employer.name).tag(Optional(employer.id))
                    }
                }
            }
            Section {
                NavigationLink("Pay periods") { PayPeriodsView(employerID: employerFilter) }
            }
            if !receivedThisMonth.isEmpty { monthlySummary }
            Section("Receipts") {
                if visible.isEmpty {
                    ContentUnavailableView(
                        "No payroll receipts", systemImage: "doc.text",
                        description: Text("Add a payslip or record the net amount you received."))
                }
                ForEach(visible) { receipt in
                    Button {
                        selectedReceipt = receipt.id
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(
                                employers.first { $0.id == receipt.employerID }?.name
                                    ?? NummusLanguage.text("Employer")
                            )
                            .font(.headline)
                            Text(receipt.receivedDay, format: dayFormat).foregroundStyle(.secondary)
                            if let currency = receipt.currency {
                                Text(
                                    Money(minorUnits: receipt.net, currency: currency).displayText(
                                        locale: locale)
                                )
                                .font(.title3.bold().monospacedDigit())
                            }
                            Text(
                                receipt.reversedAt != nil
                                    ? "Reversed" : receipt.wasReceived ? "Received" : "Draft"
                            )
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("payroll-receipt-row")
                }
            }
        }
        .navigationTitle("Payroll")
        .toolbar {
            if !eligibleEmployers.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showsEditor = true
                    } label: {
                        Label("Add payslip", systemImage: "plus")
                    }
                }
            }
        }
        .navigationDestination(item: $selectedReceipt) { id in
            if let receipt = receipts.first(where: { $0.id == id }) {
                PayrollReceiptDetail(
                    receipt: receipt, employer: employers.first { $0.id == receipt.employerID },
                    today: today)
            }
        }
        .sheet(isPresented: $showsEditor) {
            NavigationStack {
                if let employer = eligibleEmployers.first(where: { $0.id == employerFilter })
                    ?? eligibleEmployers.first
                {
                    let rate = employer.termsEffective(at: .now) ?? employer.nextTerms(after: .now)
                    let currency =
                        rate.flatMap { Currency(rawValue: $0.currencyCode) } ?? reportingCurrency
                    PayrollEditor(
                        draft: PayrollDraft(currency: currency, receivedDay: today),
                        employerID: employer.id, employers: eligibleEmployers, today: today,
                        receipt: nil)
                }
            }
            .environment(\.calendar, LedgerDates.calendar)
            .environment(\.timeZone, .gmt)
        }
    }

    private var today: Date { LedgerDates.today(in: timeZone) }

    private var dayFormat: Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale,
            calendar: LedgerDates.calendar, timeZone: .gmt)
    }

    private var eligibleEmployers: [Employer] {
        let archived = Set(archives.map(\.employerID))
        return employers.filter { !archived.contains($0.id) || $0.id == employerFilter }
    }

    private var visible: [PayrollReceipt] {
        receipts.filter { employerFilter == nil || $0.employerID == employerFilter }
    }

    private var receivedThisMonth: [PayrollReceipt] {
        guard let month = LedgerDates.calendar.dateInterval(of: .month, for: today) else {
            return []
        }
        return visible.filter {
            $0.wasReceived && $0.receivedDay >= month.start && $0.receivedDay < month.end
        }
    }

    private var monthlySummary: some View {
        let groups = Dictionary(grouping: receivedThisMonth, by: \.currencyCode)
        return Section("Received this month") {
            ForEach(groups.keys.sorted(), id: \.self) { code in
                if let currency = Currency(rawValue: code), let amounts = groups[code]?.map(\.net),
                    let total = try? Money.total(minorUnits: amounts, currency: currency)
                {
                    LabeledContent(code, value: total.displayText(locale: locale))
                        .font(.title3.bold().monospacedDigit())
                }
            }
        }
    }
}
struct PayrollReceiptDetail: View {
    @Query private var recordedHours: [PayrollReceiptHours]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.locale) private var locale
    @Query(sort: \CashAccount.name) private var accounts: [CashAccount]
    @Query private var accountArchives: [AccountArchive]
    @State private var showsEditor = false
    @State private var confirmsReverse = false
    @State private var error: LocalizedStringKey?

    let receipt: PayrollReceipt
    let employer: Employer?
    let today: Date

    var body: some View {
        List {
            if let currency = receipt.currency {
                let money = Money(minorUnits: receipt.net, currency: currency)
                Section("Receipt") {
                    Text(money.displayText(locale: locale)).font(
                        .largeTitle.bold().monospacedDigit())
                    LabeledContent("Status") {
                        Text(
                            receipt.reversedAt != nil
                                ? "Reversed" : receipt.wasReceived ? "Received" : "Draft")
                    }
                    LabeledContent("Payment date", value: receipt.receivedDay.formatted(dayFormat))
                    if let start = receipt.periodStart, let end = receipt.periodEnd {
                        Text(
                            "Work period \(start.formatted(dayFormat)) – \(end.formatted(dayFormat))"
                        )
                    }
                    if let minutes = recordedHours.first(where: { $0.receiptID == receipt.id })?
                        .minutes
                    {
                        LabeledContent("Paid time on payslip", value: minutesText(minutes))
                    }
                    if let reference = receipt.reference {
                        LabeledContent("Reference", value: reference)
                    }
                    if let note = receipt.note { Text(note) }
                }
                breakdown(currency)
                if let expected = receipt.expectedNet {
                    Section("Compared with estimate") {
                        let estimate = Money(minorUnits: expected, currency: currency)
                        LabeledContent("Expected net", value: estimate.displayText(locale: locale))
                        if let difference = try? money.subtracting(estimate) {
                            LabeledContent(
                                "Difference", value: difference.displayText(locale: locale))
                        }
                    }
                }
            }

            if receipt.isDraft {
                Section {
                    if compatibleAccounts.isEmpty {
                        Text(
                            "Add an account in Money with the same currency to confirm this receipt."
                        )
                        .foregroundStyle(.secondary)
                    } else {
                        NavigationLink("Confirm receipt") {
                            PayrollConfirmForm(
                                receipt: receipt, accounts: compatibleAccounts, today: today)
                        }
                    }
                    Button("Edit draft") { showsEditor = true }
                }
            } else if receipt.wasReceived {
                Section {
                    Button("Reverse confirmation", role: .destructive) { confirmsReverse = true }
                }
            }
        }
        .navigationTitle(employer?.name ?? NummusLanguage.text("Payslip"))
        .sheet(isPresented: $showsEditor) {
            NavigationStack {
                PayrollEditor(
                    draft: PayrollDraft(
                        receipt: receipt, locale: locale,
                        paid: recordedHours.first { $0.receiptID == receipt.id }?.minutes),
                    employerID: receipt.employerID,
                    employers: employer.map { [$0] } ?? [], today: today, receipt: receipt)
            }
            .environment(\.calendar, LedgerDates.calendar)
            .environment(\.timeZone, .gmt)
        }
        .alert("Reverse this confirmation?", isPresented: $confirmsReverse) {
            Button("Cancel", role: .cancel) {}
            Button("Reverse confirmation", role: .destructive) {
                do { try PayrollPosting.reverse(receipt, in: modelContext) } catch {
                    self.error = PayrollIssue.message(for: error)
                }
            }
        } message: {
            if receipt.ownsLedgerEntry {
                Text(
                    "The linked income will be reversed in Money. The payslip stays in the history."
                )
            } else {
                Text("This unlinks the payslip from the existing income in Money.")
            }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var compatibleAccounts: [CashAccount] {
        let archived = Set(accountArchives.map(\.accountID))
        return accounts.filter { $0.currency == receipt.currency && !archived.contains($0.id) }
    }

    private var dayFormat: Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale,
            calendar: LedgerDates.calendar, timeZone: .gmt)
    }

    private func breakdown(_ currency: Currency) -> some View {
        let actual: [(String, LocalizedStringKey, Int64?)] = [
            ("gross", "Gross pay", receipt.gross), ("paye", "PAYE", receipt.paye),
            ("usc", "USC", receipt.usc), ("prsi", "PRSI", receipt.prsi),
            ("other", "Other deductions", receipt.otherDeductions),
        ]
        let recorded = actual.filter { $0.2 != nil }
        return Group {
            if !recorded.isEmpty {
                Section("Actual payslip amounts") {
                    ForEach(recorded, id: \.0) { item in
                        if let amount = item.2 {
                            LabeledContent {
                                Text(
                                    Money(minorUnits: amount, currency: currency).displayText(
                                        locale: locale))
                            } label: {
                                Text(item.1)
                            }
                        }
                    }
                }
            }
        }
    }
}
