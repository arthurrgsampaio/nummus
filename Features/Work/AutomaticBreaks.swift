import NummusCore

enum AutomaticBreaks {
    static let defaults = [(300, 15), (360, 30), (420, 45), (480, 60)].compactMap {
        BreakRule(minimumShiftMinutes: $0.0, breakMinutes: $0.1, isPaid: false)
    }

    static func rules(using customRules: [BreakRule]) -> [BreakRule] {
        customRules.isEmpty ? defaults : customRules
    }
}
