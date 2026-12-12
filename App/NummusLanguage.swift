import Foundation

enum NummusLanguage: String, CaseIterable {
    case system
    case english = "en"
    case brazilianPortuguese = "pt-BR"

    static let storageKey = "appLanguage"

    static var current: Self {
        let saved = UserDefaults.standard.string(forKey: storageKey)
        return saved.flatMap(Self.init(rawValue:)) ?? .system
    }

    var locale: Locale {
        switch self {
        case .system:
            Locale.preferredLanguages.first?.hasPrefix("pt") == true
                ? Locale(identifier: "pt_BR") : .current
        case .english:
            Locale(identifier: "en_IE")
        case .brazilianPortuguese:
            Locale(identifier: "pt_BR")
        }
    }

    var resourceBundle: Bundle {
        let language =
            self == .system
            ? (Locale.preferredLanguages.first?.hasPrefix("pt") == true ? "pt-BR" : "en")
            : rawValue
        guard let url = Bundle.main.url(forResource: language, withExtension: "lproj"),
            let bundle = Bundle(url: url)
        else { return .main }
        return bundle
    }

    func localized(_ value: String.LocalizationValue) -> String {
        String(localized: value, bundle: resourceBundle, locale: locale)
    }

    static func text(_ value: String.LocalizationValue) -> String {
        current.localized(value)
    }
}
