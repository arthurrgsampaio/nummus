public enum Currency: String, CaseIterable, Hashable, Sendable {
    case brl = "BRL"
    case eur = "EUR"
    case gbp = "GBP"
    case jpy = "JPY"
    case kwd = "KWD"
    case usd = "USD"

    /// The number of decimal digits in the ISO 4217 minor unit.
    public var minorUnitDigits: Int {
        switch self {
        case .jpy: 0
        case .kwd: 3
        case .brl, .eur, .gbp, .usd: 2
        }
    }
}
