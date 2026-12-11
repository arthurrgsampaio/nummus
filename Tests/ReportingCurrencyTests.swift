import Foundation
import NummusCore
import SwiftUI
import Testing

@testable import Nummus

@MainActor
@Test
func reportingCurrencyPersistsAndCanBeCleared() throws {
    let suiteName = "NummusTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let key = SettingsView.reportingCurrencyKey
    let preference = AppStorage<Currency?>(key, store: defaults)
    #expect(preference.wrappedValue == nil)

    preference.wrappedValue = .eur
    #expect(defaults.string(forKey: key) == "EUR")
    let reopenedPreference = AppStorage<Currency?>(key, store: defaults)
    #expect(reopenedPreference.wrappedValue == .eur)

    reopenedPreference.wrappedValue = nil
    #expect(AppStorage<Currency?>(key, store: defaults).wrappedValue == nil)
}
