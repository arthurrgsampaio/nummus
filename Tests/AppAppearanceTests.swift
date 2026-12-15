import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Nummus

@MainActor
@Test
func appearancePreferencePersistsAcrossReaders() throws {
    let suiteName = "NummusTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let preference = AppStorage(
        wrappedValue: AppAppearance.system, AppAppearance.storageKey, store: defaults)
    #expect(preference.wrappedValue == .system)
    #expect(preference.wrappedValue.colorScheme == nil)
    preference.wrappedValue = .dark

    let reopened = AppStorage(
        wrappedValue: AppAppearance.system, AppAppearance.storageKey, store: defaults)
    #expect(reopened.wrappedValue.colorScheme == .dark)
    #expect(defaults.string(forKey: AppAppearance.storageKey) == AppAppearance.dark.rawValue)
}

@MainActor
@Test(arguments: [ColorScheme.light, ColorScheme.dark])
func semanticPaletteMeetsContrastTargets(in scheme: ColorScheme) {
    let theme = NummusTheme(colorScheme: scheme)
    for surface in [theme.background, theme.surface, theme.accentSurface] {
        for ink in [theme.text, theme.secondaryText, theme.accent] {
            #expect(contrast(ink, surface) >= 4.5)
        }
    }
    for ink in [
        theme.accent, theme.information, theme.positive, theme.warning, theme.purple, theme.error,
    ] {
        #expect(contrast(ink, theme.surface) >= 4.5)
        #expect(contrast(ink, theme.background) >= 4.5)
    }
    #expect(contrast(theme.onAccent, theme.controlFill) >= 4.5)
    #expect(contrast(theme.controlFill, theme.surface) >= 3)
    #expect(contrast(theme.controlFill, theme.background) >= 3)
}

@MainActor
private func contrast(_ first: Color, _ second: Color) -> Double {
    let values = [luminance(first), luminance(second)].sorted()
    return (values[1] + 0.05) / (values[0] + 0.05)
}

@MainActor
private func luminance(_ color: Color) -> Double {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    let resolved = UIColor(color)
    #expect(resolved.getRed(&red, green: &green, blue: &blue, alpha: nil))
    func linear(_ channel: CGFloat) -> Double {
        let value = Double(channel)
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
}

@MainActor
@Test
func categoricalPalettePreservesLegacyKeysAndAdaptsCustomColors() throws {
    #expect(AccentColor.allCases.count >= 24)
    #expect(Set(AccentColor.allCases.map(\.hex)).count == AccentColor.allCases.count)
    let custom = try #require(AccentColor(hex: " #ffaa00 "))
    #expect(custom.rawValue == "#FFAA00")
    #expect(AccentColor(rawValue: custom.rawValue) == custom)
    #expect(AccentColor(hex: "12Z45A") == nil)
    #expect(AccentColor(hex: "ffffff00") == nil)
    let suggested = AccentColor.suggested(excluding: ["forest", "blue", "#BC7A0A"])
    #expect(suggested.rawValue == "purple")
    for scheme in [ColorScheme.light, .dark] {
        let theme = NummusTheme(colorScheme: scheme)
        for option in AccentColor.allCases + [custom] {
            #expect(contrast(option.color(using: theme), theme.accentSurface) >= 4.5)
            #expect(contrast(option.color(using: theme), theme.surface) >= 4.5)
        }
    }
}
