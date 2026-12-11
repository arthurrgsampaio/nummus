import Foundation
import NummusCore
import SwiftUI
import Testing

@testable import Nummus

@MainActor
@Test
func reportingCurrencyDefaultsToEuroAndPreservesSavedChoices() throws {
    let suiteName = "NummusTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let key = SettingsView.reportingCurrencyKey
    let preference = AppStorage(wrappedValue: Currency.eur, key, store: defaults)
    #expect(preference.wrappedValue == .eur)

    let oldPreference = AppStorage<Currency?>(key, store: defaults)
    oldPreference.wrappedValue = .gbp
    let reopened = AppStorage(wrappedValue: Currency.eur, key, store: defaults)
    #expect(reopened.wrappedValue == .gbp)
    reopened.wrappedValue = .usd
    #expect(defaults.string(forKey: key) == "USD")
}
