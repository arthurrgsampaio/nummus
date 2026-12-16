import SwiftUI

struct NummusActionLabel: View {
    let title: LocalizedStringKey
    let icon: String

    var body: some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44)
    }
}

struct NummusActionBar<Actions: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let actions: Actions

    init(@ViewBuilder actions: () -> Actions) {
        self.actions = actions()
    }

    var body: some View {
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            actions
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct NummusDestinationLabel: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: LocalizedStringKey
    let icon: String

    var body: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        Label {
            Text(title)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 32, height: 32)
                .background(theme.accentSurface, in: RoundedRectangle(cornerRadius: 9))
        }
        .frame(minHeight: 44, alignment: .leading)
    }
}
