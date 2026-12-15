import SwiftUI
import UIKit

struct CategoryColorPicker: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selection: AccentColor
    @State private var showsPalette = false
    @State private var hex = ""

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        DisclosureGroup(isExpanded: $showsPalette) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 4) {
                ForEach(AccentColor.allCases, id: \.self) { option in
                    Button {
                        selection = option
                    } label: {
                        swatch(option, theme: theme, selected: option == selection)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(option.title))
                    .accessibilityAddTraits(option == selection ? .isSelected : [])
                }
            }
            ColorPicker("Custom color", selection: nativeColor, supportsOpacity: false)
            TextField("HEX color", text: $hex, prompt: Text("#RRGGBB"))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Apply HEX color") {
                if let color = AccentColor(hex: hex) { selection = color }
            }
            .disabled(AccentColor(hex: hex) == nil)
            if !hex.isEmpty, AccentColor(hex: hex) == nil {
                Text("Enter six hexadecimal digits.").font(.caption).foregroundStyle(theme.error)
            }
        } label: {
            HStack {
                swatch(selection, theme: theme)
                    .accessibilityHidden(true)
                Text(selection.title)
                Spacer()
                Text(selection.hex).font(.caption.monospaced()).foregroundStyle(theme.secondaryText)
            }
        }
        .onChange(of: selection, initial: true) { _, selected in hex = selected.hex }
    }

    private func swatch(
        _ color: AccentColor, theme: NummusTheme, selected: Bool = false
    ) -> some View {
        Circle()
            .fill(color.color(using: theme))
            .frame(width: 26, height: 26)
            .overlay {
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(theme.surface, theme.text)
                }
            }
    }

    private var nativeColor: Binding<Color> {
        Binding {
            selection.original
        } set: { color in
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil) else {
                return
            }
            let channels = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
            if let value = AccentColor(
                hex: String(format: "#%02X%02X%02X", channels[0], channels[1], channels[2]))
            {
                selection = value
            }
        }
    }
}
