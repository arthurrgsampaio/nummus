import Foundation
import SwiftData

@Model
final class PayrollAdjustment {
    @Attribute(.unique) private(set) var id: UUID
    private(set) var periodID: UUID
    private(set) var name: String
    private(set) var units: Int64
    private(set) var affectsNet: Bool
    private(set) var note: String?

    init(periodID: UUID, name: String, units: Int64, affectsNet: Bool, note: String?) {
        id = UUID()
        self.periodID = periodID
        self.name = name
        self.units = units
        self.affectsNet = affectsNet
        self.note = note
    }
}
