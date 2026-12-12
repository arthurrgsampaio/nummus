import Foundation
import NummusCore
import SwiftData

@Model
final class ExchangeQuote {
    @Attribute(.unique) private(set) var key: String
    private(set) var sourceCode: String
    private(set) var reportingCode: String
    private(set) var rate: Decimal
    private(set) var quotedAt: Date
    private(set) var fetchedAt: Date
    private(set) var isManual: Bool

    init(
        source: Currency, reporting: Currency, rate: Decimal, quotedAt: Date, fetchedAt: Date,
        manual: Bool
    ) {
        key = Self.identity(source: source, reporting: reporting, manual: manual)
        sourceCode = source.rawValue
        reportingCode = reporting.rawValue
        self.rate = rate
        self.quotedAt = quotedAt
        self.fetchedAt = fetchedAt
        isManual = manual
    }

    static func identity(source: Currency, reporting: Currency, manual: Bool) -> String {
        "\(source.rawValue):\(reporting.rawValue):\(manual ? "manual" : "reference")"
    }

    func update(rate: Decimal, quotedAt: Date, fetchedAt: Date) {
        self.rate = rate
        self.quotedAt = quotedAt
        self.fetchedAt = fetchedAt
    }
}
