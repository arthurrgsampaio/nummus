public struct BreakRule: Equatable, Sendable {
    public let minimumShiftMinutes: Int
    public let breakMinutes: Int
    public let isPaid: Bool

    public init?(minimumShiftMinutes: Int, breakMinutes: Int, isPaid: Bool) {
        guard minimumShiftMinutes > 0, (0...minimumShiftMinutes).contains(breakMinutes) else {
            return nil
        }
        self.minimumShiftMinutes = minimumShiftMinutes
        self.breakMinutes = breakMinutes
        self.isPaid = isPaid
    }

    public static func applicable(to durationMinutes: Int, among rules: [BreakRule]) -> BreakRule? {
        rules
            .filter { $0.minimumShiftMinutes <= durationMinutes }
            .max { $0.minimumShiftMinutes < $1.minimumShiftMinutes }
    }
}
