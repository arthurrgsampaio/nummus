import SwiftUI

enum EmployerColor: String, CaseIterable {
    case forest
    case blue
    case gold
    case purple

    var title: LocalizedStringKey {
        switch self {
        case .forest: "Forest"
        case .blue: "Blue"
        case .gold: "Gold"
        case .purple: "Purple"
        }
    }

    func color(using theme: NummusTheme) -> Color {
        switch self {
        case .forest: theme.accent
        case .blue: theme.information
        case .gold: theme.warning
        case .purple: theme.purple
        }
    }
}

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
