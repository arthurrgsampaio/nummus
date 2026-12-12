import SwiftUI

struct NummusTheme {
    let colorScheme: ColorScheme

    var background: Color { adaptive(light: 0xF5F6FC, dark: 0x10111A) }
    var surface: Color { adaptive(light: 0xFFFFFF, dark: 0x202232) }
    var accent: Color { adaptive(light: 0x424ACD, dark: 0xA7AEFF) }
    var accentSurface: Color { adaptive(light: 0xE9EBFF, dark: 0x272B50) }
    var onAccent: Color { adaptive(light: 0xFFFFFF, dark: 0x161935) }
    var text: Color { adaptive(light: 0x191B2A, dark: 0xF4F4FC) }
    var secondaryText: Color { adaptive(light: 0x535A72, dark: 0xB2B7D0) }
    var information: Color { adaptive(light: 0x086787, dark: 0x71D8F4) }
    var warning: Color { adaptive(light: 0x875114, dark: 0xFFC17A) }
    var purple: Color { adaptive(light: 0x7939A9, dark: 0xDBADFF) }
    var error: Color { adaptive(light: 0xAA3159, dark: 0xFF9AB8) }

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
