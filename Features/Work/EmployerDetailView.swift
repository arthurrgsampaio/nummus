import SwiftData
import SwiftUI

struct EmployerDetailView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query private var archives: [EmployerArchive]
    @State private var showsEditProfile = false
    @State private var showsNewTerms = false
    @State private var showsSaveError = false

    let employer: Employer

    init(employer: Employer) {
        self.employer = employer
        _archives = Query(filter: EmployerArchive.matching(employer.id))
    }

    var body: some View {
        List {
            Section("Employer") {
                Button("Edit employer") { showsEditProfile = true }
            }

            Section("Pay terms") {
                ForEach(employer.termsByNewestDate) { terms in
                    termRow(terms)
                }
                Button("Add pay terms") { showsNewTerms = true }
            }

            Section {
                Button(archives.isEmpty ? "Archive employer" : "Restore employer") {
                    toggleArchive()
                }
            } footer: {
                Text("Archived employers keep their pay history.")
            }
        }
        .navigationTitle(employer.name)
        .sheet(isPresented: $showsEditProfile) {
            NavigationStack {
                EmployerForm(mode: .editProfile(employer))
            }
        }
        .sheet(isPresented: $showsNewTerms) {
            NavigationStack {
                EmployerForm(mode: .addTerms(employer))
            }
        }
        .alert("Could not update employer", isPresented: $showsSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Nummus could not save the archive status. Try again.")
        }
    }

    private func termRow(_ terms: EmploymentTerms) -> some View {
        let rate = terms.hourlyRate.formatted(
            .number.locale(locale).precision(.significantDigits(1...38)))
        let dateFormat = Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale,
            calendar: calendar,
            timeZone: TimeZone(identifier: terms.timeZoneIdentifier) ?? calendar.timeZone)

        return VStack(alignment: .leading, spacing: 4) {
            Text("\(terms.currencyCode) \(rate) per hour")
                .font(.headline)
            Text("Effective \(terms.effectiveDate.formatted(dateFormat))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func toggleArchive() {
        do {
            try EmployerArchive.setArchived(
                archives.isEmpty, employerID: employer.id, in: modelContext)
        } catch {
            showsSaveError = true
        }
    }
}
