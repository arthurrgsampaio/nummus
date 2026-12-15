import NummusCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct PayrollHistoryView: View {
    @Environment(\.locale) private var locale
    @Query private var periods: [PayrollPeriod]
    @Query private var receipts: [PayrollReceipt]
    @Query private var links: [PayrollPeriodReceipt]
    @Query private var adjustments: [PayrollAdjustment]
    @Query private var hours: [PayrollReceiptHours]
    @Query private var entries: [LedgerEntry]
    @State private var selectedCurrency: Currency?
    @State private var document: CSVReportDocument?
    @State private var confirmsExport = false
    @State private var exports = false
    @State private var exportFailed = false

    let window: DateInterval
    let employerID: UUID?

    private var currencies: [Currency] {
        let eligible = receipts.filter {
            $0.wasReceived && (employerID == nil || employerID == $0.employerID)
        }
        return Set(eligible.compactMap(\.currency)).sorted { $0.rawValue < $1.rawValue }
    }

    var body: some View {
        List {
            if let currency = selectedCurrency ?? currencies.first {
                if currencies.count > 1 {
                    Picker(
                        "Currency",
                        selection: Binding(
                            get: { selectedCurrency ?? currency }, set: { selectedCurrency = $0 }
                        )
                    ) {
                        ForEach(currencies, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }
                if let report = try? PayrollHistory(
                    currency: currency, window: window, employerID: employerID, periods: periods,
                    receipts: receipts, links: links, adjustments: adjustments, hours: hours,
                    entries: entries)
                {
                    reportSections(report)
                } else {
                    Text("Payroll history unavailable")
                }
            } else {
                Text("No confirmed payroll in this period").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Payroll history")
        .alert("Export unencrypted CSV?", isPresented: $confirmsExport) {
            Button("Cancel", role: .cancel) {}
            Button("Export CSV") { exports = true }
        } message: {
            Text("The file contains work and pay information. Save it somewhere private.")
        }
        .fileExporter(
            isPresented: $exports, document: document, contentType: .commaSeparatedText,
            defaultFilename: "Nummus payroll history"
        ) { result in
            if case .failure = result { exportFailed = true }
        }
        .alert("Could not export Work report", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func reportSections(_ report: PayrollHistory) -> some View {
        if report.receiptCount > 0 {
            Section {
                lines(report, comparisons: false)
                if let hours = report.hours {
                    LabeledContent("Paid time on payslip", value: minutesText(hours))
                }
                if let rate = report.effectiveRate {
                    LabeledContent(
                        "Effective net per paid hour",
                        value: rate.formatted(
                            .currency(code: report.currency.rawValue).locale(locale)))
                }
            } header: {
                Text("Received in this period")
            } footer: {
                Text(
                    "Gross, taxes and paid time are shown when recorded on every included payslip.")
            }
        } else {
            Text("No confirmed payroll in this period").foregroundStyle(.secondary)
        }
        if report.comparedPeriods > 0 {
            Section {
                lines(report, comparisons: true)
            } header: {
                Text("Pay periods closed in this interval")
            } footer: {
                Text("Comparisons include earlier installments for each closed period.")
            }
            if !report.adjustments.isEmpty {
                Section("Net adjustments by category") {
                    ForEach(report.adjustments) { item in
                        LabeledContent(item.name, value: item.amount.displayText(locale: locale))
                    }
                }
            }
        }

        if report.receiptCount > 0 || report.comparedPeriods > 0 {
            Button {
                document = CSVReportDocument(csv: report.csv())
                confirmsExport = true
            } label: {
                Label("Export CSV", systemImage: "square.and.arrow.up")
            }
        }
    }

    private func lines(_ report: PayrollHistory, comparisons: Bool) -> some View {
        ForEach(report.lines.filter { $0.metric.isComparison == comparisons }, id: \.metric) {
            line in
            LabeledContent(line.metric.title, value: line.amount.displayText(locale: locale))
        }
    }
}

extension PayrollHistory.Metric {
    fileprivate var isComparison: Bool {
        switch self {
        case .closedExpectedNet, .closedReceivedNet, .closedExpectedGross, .closedReceivedGross,
            .difference, .unexplained:
            true
        default:
            false
        }
    }

    fileprivate var title: LocalizedStringKey {
        switch self {
        case .receivedNet, .closedReceivedNet: "Actual net"
        case .receivedGross, .closedReceivedGross: "Gross received"
        case .paye: "PAYE"
        case .usc: "USC"
        case .prsi: "PRSI"
        case .otherDeductions: "Other deductions"
        case .closedExpectedNet: "Expected net"
        case .closedExpectedGross: "Estimated gross"
        case .difference: "Total difference"
        case .unexplained: "Unexplained difference"
        }
    }
}
