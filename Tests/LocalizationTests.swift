import Foundation
import Testing

@testable import Nummus

@Test
func theAppBundlesBothLanguagesAndPreservesSavedColorKeys() throws {
    let english = NummusLanguage.english
    let portuguese = NummusLanguage.brazilianPortuguese

    #expect(english.localized("Overview") == "Overview")
    #expect(portuguese.localized("Overview") == "Visão geral")
    #expect(portuguese.localized("Backup and restore") == "Backup e restauração")
    #expect(portuguese.localized("Bill payment reminder") == "Lembrete de pagamento")
    #expect(portuguese.locale.decimalSeparator == ",")
    #expect(english.locale.decimalSeparator == ".")
    #expect(AccentColor(rawValue: "forest") == .indigo)
    #expect(AccentColor(rawValue: "blue") == .blue)
}
