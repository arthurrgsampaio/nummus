import SwiftUI

enum AccentColor: String, CaseIterable {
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
