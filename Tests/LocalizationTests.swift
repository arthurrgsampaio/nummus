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
    #expect(portuguese.localized("Open work calendar") == "Abrir calend\u{00E1}rio de trabalho")
    #expect(
        portuguese.localized("Unpaid break \u{00B7} %@")
            == "Pausa n\u{00E3}o remunerada \u{00B7} %@")
    #expect(portuguese.locale.decimalSeparator == ",")
    #expect(english.locale.decimalSeparator == ".")
    #expect(AccentColor(rawValue: "forest") == .indigo)
    #expect(AccentColor(rawValue: "blue") == .blue)
}
