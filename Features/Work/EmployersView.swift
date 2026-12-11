import NummusCore
import SwiftData
import SwiftUI

struct EmployersView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var archives: [EmployerArchive]
    @State private var showsNewEmployer = false
    @State private var selectedEmployerID: UUID?
    @State private var ratesAsOf: Date = .now

    var body: some View {
        Group {
            if employers.isEmpty {
                ContentUnavailableView {
                    Label("No employers yet", systemImage: "briefcase")
                } description: {
                    Text("Add an employer to save your first hourly rate.")
                } actions: {
                    Button("Add employer") { showsNewEmployer = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            } else {
                List {
                    Section("Active employers") {
                        if activeEmployers.isEmpty {
                            Text("No active employers")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(activeEmployers) { employer in
                            employerLink(employer)
                        }
                    }
                    if !archivedEmployers.isEmpty {
                        Section("Archived employers") {
                            ForEach(archivedEmployers) { employer in
                                employerLink(employer)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Employers")
        .onAppear { ratesAsOf = .now }
        .navigationDestination(item: $selectedEmployerID) { id in
            if let employer = employers.first(where: { $0.id == id }) {
                EmployerDetailView(employer: employer, isArchived: archivedIDs.contains(id))
            }
        }
        .toolbar {
            if !employers.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showsNewEmployer = true
                    } label: {
                        Label("Add employer", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showsNewEmployer) {
            NavigationStack {
                EmployerForm(mode: .create(reportingCurrency))
            }
        }
    }

    private var archivedIDs: Set<UUID> {
        Set(archives.map(\.employerID))
    }

    private var activeEmployers: [Employer] {
        let ids = archivedIDs
        return employers.filter { !ids.contains($0.id) }
    }

    private var archivedEmployers: [Employer] {
        let ids = archivedIDs
        return employers.filter { ids.contains($0.id) }
    }

    private func employerLink(_ employer: Employer) -> some View {
        Button {
            selectedEmployerID = employer.id
        } label: {
            employerRow(employer)
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier("employer-row")
    }

    private func employerRow(_ employer: Employer) -> some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let color = EmployerColor(rawValue: employer.colorKey) ?? .forest

        return HStack(spacing: 12) {
            Image(systemName: employer.iconName)
                .foregroundStyle(color.color(using: theme))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(employer.name)
                    .font(.headline)
                if let terms = employer.termsEffective(at: ratesAsOf) {
                    Text("\(rateText(terms)) per hour")
                        .font(.subheadline).foregroundStyle(theme.secondaryText)
                } else if let terms = employer.nextTerms(after: ratesAsOf) {
                    let startFormat = Date.FormatStyle(
                        date: .abbreviated, time: .omitted, locale: locale, calendar: calendar,
                        timeZone: TimeZone(identifier: terms.timeZoneIdentifier)
                            ?? calendar.timeZone)
                    Text(
                        "\(rateText(terms)) per hour from \(terms.effectiveDate.formatted(startFormat))"
                    )
                    .font(.subheadline).foregroundStyle(theme.secondaryText)
                }
            }
        }
    }

    private func rateText(_ terms: EmploymentTerms) -> String {
        let amount = terms.hourlyRate.formatted(
            .number.locale(locale).precision(.significantDigits(1...38)))
        return "\(terms.currencyCode) \(amount)"
    }
}
