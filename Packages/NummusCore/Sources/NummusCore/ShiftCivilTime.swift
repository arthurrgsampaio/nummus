import Foundation

public enum ShiftCivilTime {
    public static func occurrences(of time: Date, on day: Date, in calendar: Calendar) -> [Date] {
        let start = calendar.startOfDay(for: day)
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        let matching = DateComponents(hour: clock.hour, minute: clock.minute, second: 0)
        let searchStart = start.addingTimeInterval(-1)
        let policies: [Calendar.RepeatedTimePolicy] = [.first, .last]
        let candidates = policies.compactMap { policy in
            calendar.nextDate(
                after: searchStart, matching: matching, matchingPolicy: .strict,
                repeatedTimePolicy: policy, direction: .forward)
        }
        return Set(candidates.filter { calendar.isDate($0, inSameDayAs: day) }).sorted()
    }
}
