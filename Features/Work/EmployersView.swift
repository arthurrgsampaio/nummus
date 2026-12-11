import SwiftData
import SwiftUI

struct EmployersView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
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
                List(employers) { employer in
                    employerRow(employer)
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
                NewEmployerView()
            }
        }
    }

    private func employerRow(_ employer: Employer) -> some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let color = EmployerColor(rawValue: employer.colorKey) ?? .forest

        return Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(employer.name)
                    .font(.headline)
                if let terms = employer.terms.first {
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
