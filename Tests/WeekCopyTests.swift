import Foundation
import NummusCore
import SwiftData
import Testing

@testable import Nummus

@MainActor
@Test
func weekCopyKeepsWallTimesAndBreaksAndRollsBackOnConflict() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let container = try NummusStore.makeContainer(
        storeURL: directory.appendingPathComponent("work.store"))
    let context = ModelContext(container)
    var calendar = Calendar(identifier: .gregorian)
    calendar.firstWeekday = 2
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Dublin"))
    let monday = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 23)))
    let week = try #require(calendar.dateInterval(of: .weekOfYear, for: monday))
    let saturday = try #require(calendar.date(byAdding: .day, value: 5, to: monday))
    let terms = EmploymentTerms(
        hourlyRate: 16, currency: .eur, effectiveDate: monday,
        timeZoneIdentifier: calendar.timeZone.identifier)
    let employer = Employer(
        name: "Sample", colorKey: "forest", iconName: "briefcase", initialTerms: terms)
    context.insert(employer)
    try context.save()

    var early = ShiftDraft(employerID: employer.id, day: monday, calendar: calendar)
    early.breakMode = .paid
    early.breakText = "30"
    early.status = .completed
    try early.save(employer: employer, editing: nil, calendar: calendar, in: context)
    var weekend = ShiftDraft(employerID: employer.id, day: saturday, calendar: calendar)
    weekend.breakMode = .unpaid
    weekend.breakText = "45"
    try weekend.save(employer: employer, editing: nil, calendar: calendar, in: context)
    var conflict = weekend
    conflict.start = try #require(calendar.date(byAdding: .day, value: 7, to: weekend.start))
    conflict.end = try #require(calendar.date(byAdding: .day, value: 7, to: weekend.end))
    try conflict.save(employer: employer, editing: nil, calendar: calendar, in: context)
    #expect(throws: ShiftDraftError.duplicate) {
        try WeekCopy.save(week, employerFilter: employer.id, calendar: calendar, in: context)
    }
    #expect(try context.fetch(FetchDescriptor<ShiftRecord>()).count == 3)
    #expect(try context.fetch(FetchDescriptor<ShiftPaidBreak>()).count == 1)

    let blocking = try #require(
        context.fetch(FetchDescriptor<ShiftRecord>()).first { $0.start == conflict.start })
    conflict.status = .cancelled
    try conflict.save(employer: employer, editing: blocking, calendar: calendar, in: context)
    let nextWeekStart = try WeekCopy.save(
        week, employerFilter: employer.id, calendar: calendar, in: context)
    let copies = try context.fetch(FetchDescriptor<ShiftRecord>()).filter {
        $0.start >= nextWeekStart && $0.status == .scheduled
    }
    #expect(copies.count == 2)
    let copiedEarly = try #require(copies.first { $0.unpaidBreakMinutes == 0 })
    #expect(calendar.component(.hour, from: copiedEarly.start) == 9)
    #expect(copiedEarly.start.timeIntervalSince(early.start) == 167 * 3600)
    #expect(copies.contains { $0.unpaidBreakMinutes == 45 })
    #expect(
        try context.fetch(FetchDescriptor<ShiftPaidBreak>()).contains {
            $0.shiftID == copiedEarly.id && $0.minutes == 30
        })
}

@Test
func automaticBreakDefaultsApplyAtExactThresholdsAndCustomRulesReplaceThem() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let day = Date(timeIntervalSince1970: 0)
    var draft = ShiftDraft(employerID: UUID(), day: day, calendar: calendar)
    for (duration, expected) in [
        (299, 0), (300, 15), (359, 15), (360, 30), (420, 45), (480, 60), (600, 60),
    ] {
        draft.end = draft.start.addingTimeInterval(Double(duration * 60))
        #expect(try draft.resolve(in: calendar, rules: []).timing.unpaidBreakMinutes == expected)
    }

    let paid = try #require(BreakRule(minimumShiftMinutes: 480, breakMinutes: 20, isPaid: true))
    let summary = try draft.resolve(in: calendar, rules: [paid])
    #expect(summary.paidBreakMinutes == 20)
    #expect(summary.timing.unpaidBreakMinutes == 0)
    draft.breakMode = .unpaid
    #expect(try draft.resolve(in: calendar, rules: []).timing.unpaidBreakMinutes == 0)
}
