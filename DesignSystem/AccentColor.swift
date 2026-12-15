import SwiftUI

enum AccentColor: String, CaseIterable {
    case indigo = "forest"
    case blue
    case gold
    case purple

    var title: LocalizedStringKey {
        switch self {
        case .indigo: "Indigo"
        case .blue: "Blue"
        case .gold: "Gold"
        case .purple: "Purple"
        }
    }

    func color(using theme: NummusTheme) -> Color {
        switch self {
        case .indigo: theme.accent
        case .blue: theme.information
        case .gold: theme.warning
        case .purple: theme.purple
        }
    }
}
