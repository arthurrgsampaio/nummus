import NummusCore
import SwiftData
import SwiftUI

struct PayPeriodDetail: View {
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var context
    @Query(sort: \PayrollReceipt.receivedDay, order: .reverse) private var receipts:
        [PayrollReceipt]
    @Query private var allLinks: [PayrollPeriodReceipt]
    @Query private var recordedHours: [PayrollReceiptHours]
    @Query private var assignments: [PayrollPeriodShift]
    @Query private var adjustments: [PayrollAdjustment]
    @State private var addsPayslip = false
    @State private var addsAdjustment = false
    @State private var confirmsCancel = false
    @State private var receiptID: UUID?
    @State private var isFinal = true
    @State private var error: LocalizedStringKey?

    let period: PayrollPeriod
    let employer: Employer
    let today: Date

    var body: some View {
        List {
            Section("Work period") {
                EmployerIdentityLabel(employer: employer)
                LabeledContent("Starts", value: period.start.formatted(dateStyle))
                LabeledContent("Cutoff", value: period.cutoff.formatted(dateStyle))
                LabeledContent("Payday", value: period.payday.formatted(dateStyle))
                LabeledContent("Paid time forecast", value: minutesText(period.paidMinutes))
                if period.cancelledAt != nil { Text("Cancelled").foregroundStyle(.secondary) }
                if period.cancelledAt == nil, !hasHistory {
                    NavigationLink("Revise dates and forecast") {
                        PayrollPeriodEditor(
                            employer: employer, existing: period, dates: period.dates, today: today)
                    }
                }
            }
            if let currency = period.currency { financialSummary(currency) }
            receiptsSection
            if !adjustments.isEmpty || period.cancelledAt == nil { adjustmentSection }
            if period.cancelledAt == nil, !hasHistory {
                Button("Cancel period", role: .destructive) { confirmsCancel = true }
            }
        }
        .navigationTitle(employer.name)
        .sheet(isPresented: $addsPayslip) {
            NavigationStack {
                if let currency = period.currency {
                    PayrollEditor(
                        draft: draft(currency), employerID: employer.id, employers: [employer],
                        today: today, receipt: nil)
                }
            }
            .environment(\.calendar, LedgerDates.calendar)
            .environment(\.timeZone, .gmt)
        }
        .sheet(isPresented: $addsAdjustment) {
            if let currency = period.currency {
                NavigationStack { PayrollAdjustmentForm(period: period, currency: currency) }
            }
        }
        .alert("Cancel this pay period?", isPresented: $confirmsCancel) {
            Button("Keep", role: .cancel) {}
            Button("Cancel period", role: .destructive) {
                do { try PayrollPeriods.cancel(period, in: context) } catch {
                    self.error = payPeriodMessage(error)
                }
            }
        } message: {
            Text("Its shifts can be assigned to another period.")
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
    }

    private var listedAdjustments: [PayrollAdjustment] {
        adjustments.filter { $0.periodID == period.id }
    }
    private var active: [(link: PayrollPeriodReceipt, receipt: PayrollReceipt)] {
        PayrollPeriods.received(for: period, links: allLinks, receipts: receipts)
    }
    private var hasHistory: Bool { allLinks.contains { $0.periodID == period.id } }
    private var isClosed: Bool { active.contains { $0.link.isFinal } }

    private var candidates: [PayrollReceipt] {
        let used = Set(allLinks.map(\.receiptID))
        return receipts.filter {
            $0.employerID == employer.id && $0.currencyCode == period.currencyCode
                && ($0.isDraft || $0.wasReceived) && !used.contains($0.id)
        }
    }

    private var receiptsSection: some View {
        Section {
            ForEach(active.map(\.receipt)) { receipt in
                NavigationLink {
                    PayrollReceiptDetail(receipt: receipt, employer: employer, today: today)
                } label: {
                    receiptLabel(receipt)
                }
            }
            if period.cancelledAt == nil, !isClosed {
                Button("Add payslip for this period") { addsPayslip = true }
                let drafts = candidates.filter(\.isDraft)
                ForEach(drafts) { receipt in
                    NavigationLink {
                        PayrollReceiptDetail(receipt: receipt, employer: employer, today: today)
                    } label: {
                        HStack {
                            Text("Draft")
                            receiptLabel(receipt)
                        }
                    }
                }
                let received = candidates.filter(\.wasReceived)
                if !received.isEmpty {
                    Picker("Confirmed receipt", selection: $receiptID) {
                        Text("Choose receipt").tag(UUID?.none)
                        ForEach(received) { receipt in
                            receiptLabel(receipt).tag(Optional(receipt.id))
                        }
                    }
                    Picker("Payment status", selection: $isFinal) {
                        Text("Final payment").tag(true)
                        Text("Partial payment").tag(false)
                    }
                    Button("Link receipt to period") { attach(received) }.disabled(receiptID == nil)
                }
            }
        } header: {
            Text("Payroll receipts")
        } footer: {
            Text(
                "Confirm deposits in Money through the payslip first. Linking a receipt here updates the period without creating another transaction."
            )
        }
    }

    private var adjustmentSection: some View {
        Section("Payment adjustments") {
            ForEach(listedAdjustments) { item in
                if let currency = period.currency {
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(item.name, value: display(item.units, currency: currency))
                        Text(item.affectsNet ? "Net difference" : "Gross only")
                            .font(.caption).foregroundStyle(.secondary)
                        if let note = item.note { Text(note).font(.subheadline) }
                    }
                }
            }
            if period.cancelledAt == nil { Button("Add adjustment") { addsAdjustment = true } }
        }
    }

    private func financialSummary(_ currency: Currency) -> some View {
        Section("Reconciliation") {
            LabeledContent("Estimated gross", value: display(period.gross, currency: currency))
            LabeledContent(
                "Expected net",
                value: period.expectedNet.map { display($0, currency: currency) }
                    ?? NummusLanguage.text("Unavailable"))
            if let paid = try? Money.total(
                minorUnits: active.map { $0.receipt.net }, currency: currency)
            {
                LabeledContent("Received", value: paid.displayText(locale: locale))
                if isClosed {
                    actualBreakdown(paid, currency: currency)
                }
                if let expected = period.expectedNet {
                    let estimate = Money(minorUnits: expected, currency: currency)
                    if isClosed, let difference = try? paid.subtracting(estimate),
                        let explained = try? Money.total(
                            minorUnits: listedAdjustments.filter(\.affectsNet).map(\.units),
                            currency: currency),
                        let remaining = try? difference.subtracting(explained)
                    {
                        LabeledContent(
                            "Total difference", value: difference.displayText(locale: locale))
                        LabeledContent(
                            "Unexplained difference", value: remaining.displayText(locale: locale))
                    } else if period.cancelledAt == nil, !isClosed {
                        LabeledContent(
                            "Outstanding",
                            value: display(max(0, expected - paid.minorUnits), currency: currency))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func actualBreakdown(_ paid: Money, currency: Currency) -> some View {
        let receipts = active.map(\.receipt)
        let grossAmounts = receipts.compactMap(\.gross)
        if grossAmounts.count == receipts.count,
            let actual = try? Money.total(minorUnits: grossAmounts, currency: currency),
            let difference = try? actual.subtracting(
                Money(minorUnits: period.gross, currency: currency))
        {
            LabeledContent("Gross received", value: actual.displayText(locale: locale))
            LabeledContent("Gross pay difference", value: difference.displayText(locale: locale))
        }
        if let minutes = PayrollReceiptHours.total(for: receipts, recorded: recordedHours) {
            LabeledContent("Paid time on payslip", value: minutesText(minutes))
            LabeledContent(
                "Paid time difference", value: signedMinutes(minutes - period.paidMinutes))
            if minutes > 0 {
                let hourlyRate = paid.majorUnits * 60 / Decimal(minutes)
                LabeledContent(
                    "Received per paid hour",
                    value: hourlyRate.formatted(.currency(code: currency.rawValue).locale(locale)))
            }
        }
    }

    private func signedMinutes(_ value: Int) -> String {
        if value == 0 { return minutesText(0) }
        return (value < 0 ? "−" : "+") + minutesText(abs(value))
    }

    private func draft(_ currency: Currency) -> PayrollDraft {
        var draft = PayrollDraft(currency: currency, receivedDay: min(period.payday, today))
        draft.hasPeriod = true
        draft.periodStart = period.start
        draft.periodEnd = period.cutoff
        return draft
    }

    private func receiptLabel(_ receipt: PayrollReceipt) -> Text {
        let day = receipt.receivedDay.formatted(dateStyle)
        let amount = receipt.currency.map { display(receipt.net, currency: $0) } ?? ""
        return Text("\(day) · \(amount)")
    }

    private func display(_ units: Int64, currency: Currency) -> String {
        Money(minorUnits: units, currency: currency).displayText(locale: locale)
    }

    private func attach(_ candidates: [PayrollReceipt]) {
        guard let receipt = candidates.first(where: { $0.id == receiptID }) else { return }
        do {
            try PayrollPeriods.attach(receipt, to: period, final: isFinal, in: context)
            receiptID = nil
        } catch { self.error = payPeriodMessage(error) }
    }
}
private struct PayrollAdjustmentForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var context
    @State private var category = ""
    @State private var amount = ""
    @State private var affectsNet = true
    @State private var note = ""
    @State private var error: LocalizedStringKey?

    let period: PayrollPeriod
    let currency: Currency

    var body: some View {
        Form {
            Section {
                TextField("Category", text: $category)
                TextField("Signed amount", text: $amount).keyboardType(.numbersAndPunctuation)
                Toggle("Explains the net difference", isOn: $affectsNet)
                    .nummusControlTint()
                TextField("Note (optional)", text: $note)
            } footer: {
                Text(
                    "Use a positive or negative amount. Record gross-only details separately. An adjustment explains the receipt and does not create another income entry."
                )
            }
        }
        .navigationTitle("Payment adjustment")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        do {
            let category = category.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !category.isEmpty else {
                error = "Enter an adjustment category."
                return
            }
            let units = try Money(entered: amount, currency: currency, locale: locale).minorUnits
            guard units != 0 else { throw LedgerIssue.invalidAmount }
            let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            context.insert(
                PayrollAdjustment(
                    periodID: period.id, name: category, units: units,
                    affectsNet: affectsNet, note: note.isEmpty ? nil : note))
            try LedgerDraft.commit(in: context)
            dismiss()
        } catch { self.error = LedgerIssue.message(for: error) }
    }
}
