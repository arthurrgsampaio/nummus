import SwiftUI

struct NummusMark: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)

        Text("N")
            .font(.system(size: 38, weight: .semibold))
            .frame(width: 60, height: 60)
            .overlay(Circle().strokeBorder(theme.accent, lineWidth: 1))
            .frame(width: 84, height: 84)
            .foregroundStyle(theme.accent)
            .background(theme.accentSurface.gradient, in: RoundedRectangle(cornerRadius: 20))
            .accessibilityHidden(true)
    }
}
