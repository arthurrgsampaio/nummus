import NummusCore
import SwiftData
import SwiftUI

struct EmployersView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var archives: [EmployerArchive]
    @State private var showsNewEmployer = false
    @State private var selectedEmployerID: UUID?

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

        return Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(employer.name)
                    .font(.headline)
                if let terms = employer.termsByNewestDate.first(where: { $0.effectiveDate <= .now })
                {
                    let rate = terms.hourlyRate.formatted(
                        .number.locale(locale).precision(.significantDigits(1...38)))
                    Text("\(terms.currencyCode) \(rate) per hour")
                        .font(.subheadline)
                        .foregroundStyle(theme.secondaryText)
                }
            }
        } icon: {
            Image(systemName: employer.iconName)
                .foregroundStyle(color.color(using: theme))
        }
    }
}
