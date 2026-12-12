import SwiftData
import SwiftUI

struct EmployerDetailView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query private var deductions: [EstimatedDeduction]
    @Query(sort: \PayTermsRevision.correctedOn, order: .reverse) private var revisions:
        [PayTermsRevision]
    @State private var showsEditProfile = false
    @State private var termsEditor: TermsEditor?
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
                NavigationLink("Payroll") { PayrollView(employerID: employer.id) }
            }

            Section("Pay terms") {
                ForEach(employer.termsByNewestDate) { terms in
                    Button {
                        termsEditor = TermsEditor(
                            mode: .correctTerms(
                                employer, terms, percentage: deduction(for: terms)))
                    } label: {
                        termRow(terms)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pay-terms-row")
                    .accessibilityHint("Edit pay terms")
                }
                Button("Add pay terms") {
                    let current =
                        employer.termsEffective(at: .now) ?? employer.nextTerms(after: .now)
                    termsEditor = TermsEditor(
                        mode: .addTerms(
                            employer, percentage: current.flatMap { deduction(for: $0) }))
                }
            }

            let history = revisions.filter { revision in
                employer.terms.contains { $0.id == revision.termsID }
            }
            if !history.isEmpty {
                Section {
                    DisclosureGroup("Previous values before corrections") {
                        ForEach(history) { revision in
                            VStack(alignment: .leading, spacing: 4) {
                                let amount = revision.hourlyRate.formatted(.number.locale(locale))
                                Text("\(revision.currencyCode) \(amount) per hour")
                                Text(
                                    "Previously effective \(revision.effectiveDate.formatted(dateStyle(timeZone: revision.timeZoneIdentifier)))"
                                )
                                if let deduction = revision.deduction {
                                    Text("\(percentageText(deduction)) estimated deduction")
                                }
                            }
                            .font(.subheadline)
                        }
                    }
                }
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
        .sheet(item: $termsEditor) { editor in
            NavigationStack {
                EmployerForm(mode: editor.mode, locale: locale)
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
        let dateFormat = dateStyle(timeZone: terms.timeZoneIdentifier)

        return VStack(alignment: .leading, spacing: 4) {
            Text("\(terms.currencyCode) \(rate) per hour")
                .font(.headline)
            Text("Effective \(terms.effectiveDate.formatted(dateFormat))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let deduction = deduction(for: terms) {
                Text("\(percentageText(deduction)) estimated deduction")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func deduction(for terms: EmploymentTerms) -> Decimal? {
        let key = EstimatedDeduction.Owner.terms(terms.id).key
        return deductions.first { $0.key == key }?.percentage
    }

    private func percentageText(_ deduction: Decimal) -> String {
        (deduction / 100).formatted(.percent.locale(locale).precision(.significantDigits(1...38)))
    }

    private func dateStyle(timeZone identifier: String) -> Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: locale, calendar: calendar,
            timeZone: TimeZone(identifier: identifier) ?? calendar.timeZone)
    }

    private struct TermsEditor: Identifiable {
        let id = UUID()
        let mode: EmployerForm.Mode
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
