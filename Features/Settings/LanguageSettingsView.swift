import SwiftUI

struct LanguageSettingsView: View {
    @Binding var language: NummusLanguage

    var body: some View {
        List {
            ForEach(NummusLanguage.allCases, id: \.self) { option in
                Button {
                    language = option
                } label: {
                    HStack {
                        LanguageName(option)
                        Spacer()
                        if option == language {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == language ? .isSelected : [])
                .accessibilityIdentifier("language-\(option.rawValue)")
            }
        }
        .nummusCanvas()
        .navigationTitle("Language")
    }
}

struct LanguageName: View {
    let language: NummusLanguage

    init(_ language: NummusLanguage) {
        self.language = language
    }

    var body: some View {
        switch language {
        case .system: Text("System")
        case .english: Text(verbatim: "English")
        case .brazilianPortuguese: Text(verbatim: "Português (Brasil)")
        }
    }
}
