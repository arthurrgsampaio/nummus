import SwiftUI

enum AccentColor: String, CaseIterable {
    case indigo = "forest"
    case blue
    case gold
    case purple

    var title: LocalizedStringKey {
        switch self {
        case .indigo: "Primary"
        case .blue: "Gray"
        case .gold: "Graphite"
        case .purple: "Silver"
        }
    }

    func color(using theme: NummusTheme) -> Color {
        switch self {
        case .indigo: theme.accent
        case .blue: theme.information
        case .gold: theme.mutedAccent
        case .purple: theme.purple
        }
    }
}
