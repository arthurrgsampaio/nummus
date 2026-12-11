import SwiftData
import SwiftUI

struct EmployerDetailView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query private var deductions: [EstimatedDeduction]
    @State private var showsEditProfile = false
    @State private var showsNewTerms = false
    @State private var showsSaveError = false
    @State private var confirmsArchiveChange = false

    let employer: Employer
    let isArchived: Bool

    var body: some View {
        List {
            Section("Employer") {
                if isArchived {
                    Label("Archived", systemImage: "archivebox")
                }
                Button("Edit employer") { showsEditProfile = true }
                NavigationLink("Break rules") { EmployerBreakRulesView(employerID: employer.id) }
            }

            Section("Pay terms") {
                ForEach(employer.termsByNewestDate) { terms in
                    termRow(terms)
                }
                Button("Add pay terms") { showsNewTerms = true }
            }

            Section {
                Button(archiveAction) {
                    confirmsArchiveChange = true
                }
            } footer: {
                Text("Archived employers keep their pay history.")
            }
        }
        .alert(archiveAction, isPresented: $confirmsArchiveChange) {
            Button("Cancel", role: .cancel) {}
            Button(isArchived ? "Restore" : "Archive", action: toggleArchive)
        } message: {
            if isArchived {
                Text("This employer will be available for new shifts again.")
            } else {
                Text(
                    "This employer will move to Archived employers. Its pay terms and shifts will stay available."
                )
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

    private var archiveAction: LocalizedStringKey {
        isArchived ? "Restore employer" : "Archive employer"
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
            if let deduction = deductions.first(where: {
                $0.key == EstimatedDeduction.Owner.terms(terms.id).key
            }) {
                let percentage = (deduction.percentage / 100).formatted(
                    .percent.locale(locale).precision(.significantDigits(1...38)))
                Text("\(percentage) estimated deduction")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func toggleArchive() {
        do {
            try EmployerArchive.setArchived(
                !isArchived, employerID: employer.id, in: modelContext)
            dismiss()
        } catch {
            showsSaveError = true
        }
    }
}
