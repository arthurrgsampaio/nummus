import NummusCore
import SwiftData
import SwiftUI

struct EmployersView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query(sort: \Employer.name) private var employers: [Employer]
    @State private var showsNewEmployer = false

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

    private var activeEmployers: [Employer] {
        employers.filter { $0.archivedAt == nil }
    }

    private var archivedEmployers: [Employer] {
        employers.filter { $0.archivedAt != nil }
    }

    private func employerLink(_ employer: Employer) -> some View {
        NavigationLink {
            EmployerDetailView(employer: employer)
        } label: {
            employerRow(employer)
        }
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
