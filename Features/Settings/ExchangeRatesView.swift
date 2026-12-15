import NummusCore

import SwiftData

import SwiftUI

struct ExchangeRatesView: View {
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsView.reportingCurrencyKey) private var reporting: Currency = .eur
    @AppStorage(ExchangeRates.onlineKey) private var online = false
    @Query private var accounts: [CashAccount]
    @Query private var quotes: [ExchangeQuote]
    @State private var editing: Currency?
    @State private var refreshing = false
    @State private var staleError = false

    var body: some View {
        Form {
            Section {
                Picker("Reporting currency", selection: $reporting) {
                    ForEach(Currency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("Refresh reference rates automatically", isOn: $online)
                    .nummusControlTint()
                if !sources.isEmpty {
                    Button(action: refresh) {
                        Label("Refresh rates", systemImage: "arrow.clockwise")
                    }
                    .disabled(refreshing)
                }
                if refreshing { ProgressView("Refreshing rates") }
                if staleError {
                    Text("Could not refresh rates. Saved rates are still available.")
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text(
                    "Frankfurter receives only currency codes. Reference and manual rates are used for reporting estimates."
                )
            }

            Section("Exchange rates") {
                if sources.isEmpty {
                    Text("No accounts need conversion.").foregroundStyle(.secondary)
                }
                ForEach(sources, id: \.self) { source in
                    Button {
                        editing = source
                    } label: {
                        row(source)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("Exchange rates")
        .sheet(isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            if let source = editing {
                NavigationStack {
                    ManualExchangeRateForm(
                        source: source, reporting: reporting,
                        manual: quotes.first {
                            $0.key
                                == ExchangeQuote.identity(
                                    source: source, reporting: reporting, manual: true)
                        })
                }
            }
        }
    }

    private var sources: [Currency] {
        Set(accounts.compactMap(\.currency)).subtracting([reporting]).sorted {
            $0.rawValue < $1.rawValue
        }
    }

    private func row(_ source: Currency) -> some View {
        let quote = ExchangeRates.select(source: source, reporting: reporting, from: quotes)
        let style = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: LedgerDates.calendar,
            timeZone: .gmt)
        return VStack(alignment: .leading, spacing: 4) {
            if let quote {
                LabeledContent(
                    "1 \(source.rawValue) in \(reporting.rawValue)",
                    value: quote.rate.formatted(
                        .number.locale(locale).precision(.fractionLength(2...8))))
                Text(
                    quote.isManual
                        ? "Manual rate" : "Reference quote · \(quote.quotedAt.formatted(style))"
                )
                .font(.subheadline).foregroundStyle(.secondary)
            } else {
                LabeledContent(source.rawValue, value: NummusLanguage.text("Rate missing"))
            }
            Text("Set manual rate").font(.caption).foregroundStyle(.tint)
        }
        .contentShape(Rectangle())
    }

    private func refresh() {
        refreshing = true
        staleError = false
        Task {
            defer { refreshing = false }
            do {
                try await ExchangeRates.refresh(reporting: reporting, force: true, in: context)
            } catch { staleError = true }
        }
    }
}
private struct ManualExchangeRateForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var context
    @State private var input = ""
    @State private var error: LocalizedStringKey?

    let source: Currency
    let reporting: Currency
    let manual: ExchangeQuote?

    var body: some View {
        Form {
            Section {
                TextField("\(reporting.rawValue) per 1 \(source.rawValue)", text: $input)
                    .keyboardType(.decimalPad)
                if let manual {
                    Button("Use reference rate instead", role: .destructive) {
                        do {
                            context.delete(manual)
                            try LedgerDraft.commit(in: context)
                            dismiss()
                        } catch { self.error = LedgerIssue.message(for: error) }
                    }
                }
            } footer: {
                Text(
                    "This rate overrides the reference quote for reporting. Original transactions retain their amounts."
                )
            }
        }
        .navigationTitle("Manual exchange rate")
        .onAppear {
            if input.isEmpty, let manual {
                input = manual.rate.formatted(
                    .number.locale(locale).grouping(.never).precision(.fractionLength(0...12)))
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).bold() }
        }
        .modifier(LedgerSaveAlert(error: $error))
    }

    private func save() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let separator = locale.decimalSeparator ?? "."
        let pieces = text.components(separatedBy: separator)
        guard pieces.count <= 2, !pieces.joined().isEmpty,
            pieces.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
            let rate = Decimal(string: text, locale: locale), rate > 0, !rate.isNaN
        else {
            error = "Enter a positive rate without grouping separators."
            return
        }
        do {
            try ExchangeRates.store(
                source: source, reporting: reporting, rate: rate, date: .now, now: .now,
                manual: true, in: context)
            try LedgerDraft.commit(in: context)
            dismiss()
        } catch { self.error = LedgerIssue.message(for: error) }
    }
}
