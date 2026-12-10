import SwiftUI

struct NummusTheme {
    let colorScheme: ColorScheme

    var background: Color { adaptive(light: 0xF5F6F5, dark: 0x101317) }
    var surface: Color { adaptive(light: 0xFFFFFF, dark: 0x262A30) }
    var accent: Color { adaptive(light: 0x237D55, dark: 0x92E5B3) }
    var accentSurface: Color { adaptive(light: 0xE0EFE7, dark: 0x1D3329) }
    var onAccent: Color { adaptive(light: 0xFFFFFF, dark: 0x193127) }
    var text: Color { adaptive(light: 0x101317, dark: 0xF5F6F5) }
    var secondaryText: Color { adaptive(light: 0x58636C, dark: 0xA0A6AD) }
    var error: Color { adaptive(light: 0xAE3546, dark: 0xEE8585) }

    private func adaptive(light: UInt32, dark: UInt32) -> Color {
        let rgb = colorScheme == .dark ? dark : light
        return Color(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}
