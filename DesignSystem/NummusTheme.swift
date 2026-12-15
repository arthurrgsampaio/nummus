import SwiftUI

struct NummusTheme {
    let colorScheme: ColorScheme

    var background: Color { adaptive(light: 0xF5F6F8, dark: 0x111216) }
    var surface: Color { adaptive(light: 0xFFFFFF, dark: 0x1C1E24) }
    var accent: Color { adaptive(light: 0x2447CD, dark: 0xA6B6FF) }
    var accentSurface: Color { adaptive(light: 0xE9EDFF, dark: 0x252F54) }
    var controlFill: Color { adaptive(light: 0x2447CD, dark: 0x4160E8) }
    var onAccent: Color { .white }
    var text: Color { adaptive(light: 0x181A21, dark: 0xF4F5F8) }
    var secondaryText: Color { adaptive(light: 0x545B69, dark: 0xB9BFCC) }
    var information: Color { adaptive(light: 0x065A75, dark: 0x69CFE9) }
    var positive: Color { adaptive(light: 0x067052, dark: 0x77D5AF) }
    var warning: Color { adaptive(light: 0x624116, dark: 0xFFBD70) }
    var purple: Color { adaptive(light: 0x713C9B, dark: 0xD6A9FF) }
    var error: Color { adaptive(light: 0xA5282F, dark: 0xFF9D9D) }

    private func adaptive(light: UInt32, dark: UInt32) -> Color {
        let rgb = colorScheme == .dark ? dark : light
        return Color(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

struct NummusRowAccessory: View {
    var symbol = "chevron.forward"

    var body: some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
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

private struct NummusTint: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let filled: Bool

    func body(content: Content) -> some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        content.tint(filled ? theme.controlFill : theme.accent)
    }
}

extension View {
    func nummusTint() -> some View {
        modifier(NummusTint(filled: false))
    }

    func nummusControlTint() -> some View {
        modifier(NummusTint(filled: true))
    }

    func nummusCanvas() -> some View {
        modifier(NummusCanvas())
    }
}
