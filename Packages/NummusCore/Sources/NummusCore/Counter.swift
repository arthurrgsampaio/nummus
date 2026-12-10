public enum Counter {
    public static func increment(_ value: Int) -> Int? {
        let (nextValue, overflow) = value.addingReportingOverflow(1)
        return overflow ? nil : nextValue
    }
}
