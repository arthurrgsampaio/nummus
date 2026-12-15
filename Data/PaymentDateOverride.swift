import Foundation
import SwiftData

@Model
final class PaymentDateOverride {
    @Attribute(.unique) private(set) var paymentID: String
    private(set) var day: Date

    init(paymentID: String, day: Date) {
        self.paymentID = paymentID
        self.day = day
    }

    func move(to day: Date) { self.day = day }
}
