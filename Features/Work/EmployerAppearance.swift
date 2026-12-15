import SwiftUI

enum EmployerIcon: String, CaseIterable {
    case briefcase
    case building = "building.2"
    case storefront
    case computer = "laptopcomputer"

    var title: LocalizedStringKey {
        switch self {
        case .briefcase: "Briefcase"
        case .building: "Building"
        case .storefront: "Storefront"
        case .computer: "Computer"
        }
    }
}

struct EmployerIdentityLabel: View {
    @Environment(\.colorScheme) private var colorScheme
    let employer: Employer

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        let color = AccentColor(rawValue: employer.colorKey) ?? .indigo
        Label {
            Text(employer.name)
        } icon: {
            Image(systemName: employer.iconName).foregroundStyle(color.color(using: theme))
        }
    }
}
