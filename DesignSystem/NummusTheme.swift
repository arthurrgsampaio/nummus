import SwiftUI

struct NummusTheme {
    let colorScheme: ColorScheme

    var background: Color { adaptive(light: 0xF5F5F5, dark: 0x101010) }
    var surface: Color { adaptive(light: 0xFFFFFF, dark: 0x1C1C1C) }
    var accent: Color { adaptive(light: 0x141414, dark: 0xFAFAFA) }
    var accentSurface: Color { adaptive(light: 0xE7E7E7, dark: 0x303030) }
    var onAccent: Color { adaptive(light: 0xFFFFFF, dark: 0x131313) }
    var text: Color { adaptive(light: 0x171717, dark: 0xF7F7F7) }
    var secondaryText: Color { adaptive(light: 0x535353, dark: 0xB8B8B8) }
    var mutedAccent: Color { adaptive(light: 0x383838, dark: 0xDEDEDE) }
    var information: Color { adaptive(light: 0x505050, dark: 0xC4C4C4) }
    var warning: Color { adaptive(light: 0x624116, dark: 0xFFBD70) }
    var purple: Color { adaptive(light: 0x626262, dark: 0xB0B0B0) }
    var error: Color { adaptive(light: 0xA5282F, dark: 0xFF9D9D) }

    private func adaptive(light: UInt32, dark: UInt32) -> Color {
        let rgb = colorScheme == .dark ? dark : light
        return Color(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

private struct NummusCanvas: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(NummusTheme(colorScheme: colorScheme).background.ignoresSafeArea())
    }
}

extension View {
    func nummusCanvas() -> some View {
        modifier(NummusCanvas())
    }
}
