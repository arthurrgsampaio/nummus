import LocalAuthentication

import Observation

@MainActor
@Observable
final class AppProtection {
    static let preferenceKey = "requiresDeviceAuthentication"
    private(set) var unlocked = false
    private(set) var authenticating = false

    func lock() { unlocked = false }

    func authenticate() async -> Bool {
        guard !authenticating else { return false }
        authenticating = true
        defer { authenticating = false }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            return false
        }
        do {
            let verified = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: NummusLanguage.text("Unlock your local Nummus data."))
            unlocked = verified
            return verified
        } catch { return false }
    }
}
