import Foundation
import SwiftUI
import Testing

@testable import Nummus

@MainActor
@Test
func appearancePreferencePersistsAcrossReaders() throws {
    let suiteName = "NummusTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let preference = AppStorage(
        wrappedValue: AppAppearance.system, AppAppearance.storageKey, store: defaults)
    #expect(preference.wrappedValue == .system)
    #expect(preference.wrappedValue.colorScheme == nil)
    preference.wrappedValue = .dark

    let reopened = AppStorage(
        wrappedValue: AppAppearance.system, AppAppearance.storageKey, store: defaults)
    #expect(reopened.wrappedValue.colorScheme == .dark)
    #expect(defaults.string(forKey: AppAppearance.storageKey) == AppAppearance.dark.rawValue)
}
