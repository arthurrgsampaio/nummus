import SwiftUI

struct AccentColor: Hashable, RawRepresentable {
    let rawValue: String

    private struct Preset {
        let key: String
        let title: String
        let rgb: UInt32

        init(_ key: String, _ title: String, _ rgb: UInt32) {
            self.key = key
            self.title = title
            self.rgb = rgb
        }
    }

    private static let presets: [Preset] = [
        .init("forest", "Indigo", 0x384FD6),
        .init("blue", "Blue", 0x1762C4),
        .init("gold", "Gold", 0xBC7A0A),
        .init("purple", "Purple", 0x7842B2),
        .init("red", "Red", 0xD12E40),
        .init("crimson", "Crimson", 0xA51245),
        .init("orange", "Orange", 0xDD5519),
        .init("amber", "Amber", 0xE79015),
        .init("yellow", "Yellow", 0xD9AA14),
        .init("olive", "Olive", 0x78851B),
        .init("green", "Green", 0x4A8B1E),
        .init("pine", "Pine", 0x246245),
        .init("emerald", "Emerald", 0x0B9A5D),
        .init("teal", "Teal", 0x007A70),
        .init("turquoise", "Turquoise", 0x12A398),
        .init("cyan", "Cyan", 0x0895C3),
        .init("navy", "Navy", 0x26366A),
        .init("sky", "Sky blue", 0x388DEA),
        .init("violet", "Violet", 0x6733DB),
        .init("plum", "Plum", 0x73205F),
        .init("magenta", "Magenta", 0xBA288C),
        .init("pink", "Pink", 0xD94275),
        .init("brown", "Brown", 0x905032),
        .init("gray", "Gray", 0x65727F),
    ]

    static var allCases: [Self] { presets.map { Self(preset: $0) } }
    static var indigo: Self { Self(preset: presets[0]) }
    static var blue: Self { Self(preset: presets[1]) }

    init?(rawValue: String) {
        if let preset = Self.presets.first(where: { $0.key == rawValue }) {
            self.init(preset: preset)
        } else if let custom = Self(hex: rawValue) {
            self = custom
        } else {
            return nil
        }
    }

    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = cleaned.hasPrefix("#") ? String(cleaned.dropFirst()) : cleaned
        guard digits.utf8.count == 6,
            digits.utf8.allSatisfy({
                (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
            })
        else { return nil }
        rawValue = "#" + digits.uppercased()
    }

    private init(preset: Preset) { rawValue = preset.key }

    static func suggested(excluding saved: [String]) -> Self {
        let taken = Set(saved.compactMap { Self(rawValue: $0)?.hex })
        return allCases.first { !taken.contains($0.hex) } ?? allCases[saved.count % allCases.count]
    }

    private var preset: Preset? { Self.presets.first { $0.key == rawValue } }

    private var rgb: UInt32 {
        preset?.rgb ?? UInt32(rawValue.dropFirst(), radix: 16) ?? 0x384FD6
    }

    var hex: String { String(format: "#%06X", rgb) }
    var title: LocalizedStringKey { preset.map { LocalizedStringKey($0.title) } ?? "Custom color" }
    var original: Color { Self.makeColor(redChannel, greenChannel, blueChannel) }

    private var redChannel: Double { Double((rgb >> 16) & 255) / 255 }
    private var greenChannel: Double { Double((rgb >> 8) & 255) / 255 }
    private var blueChannel: Double { Double(rgb & 255) / 255 }

    func color(using theme: NummusTheme) -> Color {
        let isDark = theme.colorScheme == .dark
        // Choose against the most demanding surface used by categorical indicators.
        let surface =
            isDark
            ? Self.luminance(0x25 / 255.0, 0x2F / 255.0, 0x54 / 255.0)
            : Self.luminance(0xE9 / 255.0, 0xED / 255.0, 1)
        let target = isDark ? 1.0 : 0.0
        for step in 0...20 {
            let mix = Double(step) / 20
            let r = redChannel + (target - redChannel) * mix
            let g = greenChannel + (target - greenChannel) * mix
            let b = blueChannel + (target - blueChannel) * mix
            let value = Self.luminance(r, g, b)
            if (max(surface, value) + 0.05) / (min(surface, value) + 0.05) >= 4.5 {
                return Self.makeColor(r, g, b)
            }
        }
        return isDark ? .white : .black
    }

    private static func makeColor(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(.sRGB, red: red, green: green, blue: blue)
    }

    private static func luminance(_ red: Double, _ green: Double, _ blue: Double) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
