import NummusCore
import SwiftData
import SwiftUI

struct WorkCalendarView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var archives: [EmployerArchive]
    @Query private var paidBreaks: [ShiftPaidBreak]
    @Query(sort: \ShiftRecord.start) private var shifts: [ShiftRecord]
    @Query private var payPeriods: [PayrollPeriod]
    @Environment(BillNotificationRoute.self) private var reminderRoute
    @State private var notifiedPeriod: UUID?
    @State private var selectedDay: Date = .now
    @State private var employerFilter: UUID?
    @State private var editor: Editor?
    @State private var confirmsWeekCopy = false
    @State private var copyError: LocalizedStringKey?

    var body: some View {
        List {
            Section {
                monthCalendar
            }
            if employers.count > 1 {
                Picker("Employer", selection: $employerFilter) {
                    Text("All employers").tag(UUID?.none)
                    ForEach(employers) { employer in
                        Text(employer.name).tag(Optional(employer.id))
                    }
                }
            }
            Section {
                if dayShifts.isEmpty {
                    Text("No shifts for this day")
                        .foregroundStyle(.secondary)
                }
                ForEach(dayShifts) { shift in
                    Button {
                        openEditor(for: shift)
                    } label: {
                        HStack {
                            shiftRow(shift)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            NummusRowAccessory(symbol: "pencil")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("shift-row")
                    .accessibilityHint("Edit shift")
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if activeEmployers.contains(where: { $0.id == shift.employerID }) {
                            Button {
                                openEditor(for: shift, duplicate: true)
                            } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                            }
                        }
                    }
                }
            } header: {
                Text(selectedDay, format: .dateTime.weekday(.wide).day().month(.wide))
            }
            if let week = calendar.dateInterval(of: .weekOfYear, for: selectedDay), !shifts.isEmpty
            {
                weeklySummary(week)
            }
            if !employers.isEmpty {
                Section { PaydaySummaryView(date: selectedDay, employerID: employerFilter) }
            }
            if !shifts.isEmpty {
                Section {
                    NavigationLink("Work history") {
                        WorkHistoryView(date: selectedDay, employerID: employerFilter)
                    }
                }
            }
            if activeEmployers.isEmpty {
                Section {
                    NavigationLink("Manage employers") { EmployersView() }
                }
            }
        }
        .nummusCanvas()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !activeEmployers.isEmpty {
                addShiftButton
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    PayrollView()
                } label: {
                    Label("Payroll", systemImage: "doc.text")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    EmployersView()
                } label: {
                    Label("Employers", systemImage: "briefcase")
                }
            }
        }
        .onChange(of: reminderRoute.shiftID, initial: true) { _, id in
            guard let id else { return }
            reminderRoute.shiftID = nil
            if let shift = shifts.first(where: { $0.id == id }) {
                selectedDay = shift.start
                employerFilter = nil
                openEditor(for: shift)
            }
        }
        .onChange(of: reminderRoute.periodID, initial: true) { _, id in
            guard let id else { return }
            reminderRoute.periodID = nil
            notifiedPeriod = id
        }
        .navigationDestination(item: $notifiedPeriod) { id in
            if let period = payPeriods.first(where: { $0.id == id }),
                let employer = employers.first(where: { $0.id == period.employerID })
            {
                PayPeriodDetail(
                    period: period, employer: employer,
                    today: LedgerDates.today(in: calendar.timeZone)
                )
                .environment(\.calendar, LedgerDates.calendar)
                .environment(\.timeZone, .gmt)
            } else {
                ContentUnavailableView("Pay period unavailable", systemImage: "doc.text")
            }
        }
        .sheet(item: $editor) { editor in
            NavigationStack {
                ShiftForm(
                    draft: editor.draft, calendar: editor.calendar,
                    employers: activeEmployers
                        + employers.filter {
                            $0.id == editor.editing?.employerID
                                && !activeEmployerIDs.contains($0.id)
                        },
                    otherShifts: shifts, editing: editor.editing
                ) { date in
                    selectedDay = date
                    employerFilter = nil
                }
            }
        }
        .alert("Copy to next week?", isPresented: $confirmsWeekCopy) {
            Button("Cancel", role: .cancel) {}
            Button("Copy week", action: copyWeek)
        } message: {
            Text(
                "Copy shifts starting in the selected week for the employers shown. Copies are scheduled and keep the original break lengths."
            )
        }
        .alert("Could not copy week", isPresented: showsCopyError) {
            Button("OK", role: .cancel) {}
        } message: {
            if let copyError { Text(copyError) }
        }
    }

    private var activeEmployerIDs: Set<UUID> {
        Set(employers.map(\.id)).subtracting(archives.map(\.employerID))
    }

    private var activeEmployers: [Employer] {
        let ids = activeEmployerIDs
        return employers.filter { ids.contains($0.id) }
    }

    private var dayShifts: [ShiftRecord] {
        shifts(on: selectedDay, in: visibleShifts)
    }

    private var visibleShifts: [ShiftRecord] {
        shifts.filter { employerFilter == nil || $0.employerID == employerFilter }
    }

    private var addShiftButton: some View {
        let theme = NummusTheme(colorScheme: colorScheme)
        return Button(action: addShift) {
            Label("Add shift", systemImage: "plus")
                .font(.headline)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.vertical, 4)
                .foregroundStyle(theme.onAccent)
                .background(theme.controlFill, in: RoundedRectangle(cornerRadius: 13))
                .contentShape(RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func weeklySummary(_ week: DateInterval) -> some View {
        let activeIDs = activeEmployerIDs
        let canCopy = visibleShifts.contains {
            $0.start >= week.start && $0.start < week.end
                && WeekCopy.canCopy($0, activeEmployerIDs: activeIDs)
        }
        return Section {
            DisclosureGroup("Hours worked and scheduled") {
                weeklyHours(
                    .scheduled, in: week, duration: "Scheduled duration",
                    paidTime: "Scheduled paid time")
                weeklyHours(
                    .completed, in: week, duration: "Completed duration",
                    paidTime: "Completed paid time")
                if canCopy {
                    Button("Copy to next week") { confirmsWeekCopy = true }
                }
            }
        } header: {
            HStack {
                Text(
                    "Week of \(week.start.formatted(.dateTime.day().month(.abbreviated).locale(locale)))"
                )
                Spacer()
                periodButton(.weekOfYear, -1, title: "Previous week", icon: "chevron.left")
                periodButton(.weekOfYear, 1, title: "Next week", icon: "chevron.right")
            }
        } footer: {
            Text(
                "Unpaid breaks in shifts spanning weeks are split in proportion to the time in each week."
            )
        }
    }

    private func weeklyHours(
        _ status: ShiftStatus, in week: DateInterval, duration: LocalizedStringKey,
        paidTime: LocalizedStringKey
    ) -> some View {
        let timings = visibleShifts.filter { $0.status == status }.compactMap(\.timing)
        let total = timings.reduce(0) { $0 + $1.durationMinutes(in: week) }
        let paid = timings.reduce(0) { $0 + $1.paidMinutes(in: week) }
        let unpaid = total - paid

        return Group {
            LabeledContent {
                Text(minutesText(total))
            } label: {
                Text(duration)
            }
            LabeledContent {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(minutesText(paid))
                    if unpaid > 0 {
                        Text("\(minutesText(unpaid)) unpaid break")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } label: {
                Text(paidTime)
            }
        }
    }

    private var showsCopyError: Binding<Bool> {
        Binding(get: { copyError != nil }, set: { if !$0 { copyError = nil } })
    }

    private func copyWeek() {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: selectedDay) else { return }
        do {
            selectedDay = try WeekCopy.save(
                week, employerFilter: employerFilter, calendar: calendar, in: modelContext)
        } catch ShiftDraftError.duplicate {
            copyError =
                "A shift already exists at the destination. Review next week or duplicate individual shifts."
        } catch ShiftDraftError.overlap(_), WeekCopyError.overlapWithinCopy {
            copyError =
                "The copies would overlap. Review next week or duplicate the shifts individually to resolve conflicts."
        } catch WeekCopyError.invalidLocalTime, ShiftTimingError.invalidBreak, ShiftTimingError
            .invalidDuration
        {
            copyError =
                "A shift does not fit next week at the same local time. Duplicate that shift individually and review its dates and break."
        } catch WeekCopyError.noShifts {
            copyError = "There are no shifts for active employers to copy."
        } catch {
            copyError = "The week could not be saved. Try again."
        }
    }

    private var monthCalendar: some View {
        let month = calendar.dateInterval(of: .month, for: selectedDay)
        let first = month?.start ?? selectedDay
        let dayCount = calendar.range(of: .day, in: .month, for: first)?.count ?? 0
        let weekdayOffset =
            (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        let monthShifts = visibleShifts.filter { shift in
            guard let month else { return false }
            return shift.timing?.touches(month) == true
        }

        return VStack(spacing: 8) {
            HStack {
                Text(first, format: .dateTime.month(.wide).year())
                    .font(.headline)
                Spacer()
                periodButton(.month, -1, title: "Previous month", icon: "chevron.left")
                periodButton(.month, 1, title: "Next month", icon: "chevron.right")
            }
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(0..<7, id: \.self) { column in
                    Text(
                        calendar.veryShortStandaloneWeekdaySymbols[
                            (column + calendar.firstWeekday - 1) % 7
                        ]
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                }
                ForEach(0..<(dayCount + weekdayOffset), id: \.self) { index in
                    if index < weekdayOffset {
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    } else if let date = calendar.date(
                        byAdding: .day, value: index - weekdayOffset, to: first)
                    {
                        dayButton(date, shifts: shifts(on: date, in: monthShifts))
                    }
                }
            }
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
    }

    private func dayButton(_ date: Date, shifts: [ShiftRecord]) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selectedDay)
        let theme = NummusTheme(colorScheme: colorScheme)
        let count = shifts.filter { $0.status != .cancelled }.count
        let fill = count == 0 ? Color.clear : theme.accentSurface
        let ink = count == 0 ? theme.text : theme.accent

        return Button {
            selectedDay = date
        } label: {
            VStack(spacing: 2) {
                Text(calendar.component(.day, from: date), format: .number)
                    .font(.subheadline.weight(count > 0 ? .bold : .regular))
                if count > 0 {
                    Image(systemName: count > 1 ? "square.stack.fill" : "briefcase.fill")
                        .font(.caption2)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(ink)
            .background(fill, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(theme.accent, lineWidth: 2)
                        .padding(3)
                }
            }
            .padding(.horizontal, 1)
            .padding(.vertical, 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(Text("\(count) shifts"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func periodButton(
        _ component: Calendar.Component, _ offset: Int, title: LocalizedStringKey, icon: String
    ) -> some View {
        Button {
            if let date = calendar.date(byAdding: component, value: offset, to: selectedDay) {
                selectedDay = date
            }
        } label: {
            Image(systemName: icon)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }

    private func shifts(on date: Date, in records: [ShiftRecord]) -> [ShiftRecord] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        return records.filter { $0.timing?.touches(day) == true }
    }

    private func shiftRow(_ shift: ShiftRecord) -> some View {
        let employer = employers.first { $0.id == shift.employerID }
        let shiftCalendar = localCalendar(for: shift)
        let crossesDates = !shiftCalendar.isDate(shift.start, inSameDayAs: shift.end)
        let style = Date.FormatStyle(
            date: crossesDates ? .abbreviated : .omitted, time: .shortened, locale: locale,
            calendar: shiftCalendar,
            timeZone: shiftCalendar.timeZone)

        return VStack(alignment: .leading, spacing: 4) {
            Text(employer?.name ?? NummusLanguage.text("Employer"))
                .font(.headline)
                .foregroundStyle(employerColor(employer))
            Text("\(shift.start.formatted(style)) – \(shift.end.formatted(style))")
            HStack {
                Text(shift.status.title)
                Spacer()
                if shift.status != .cancelled, let timing = shift.timing {
                    Text("\(minutesText(timing.paidMinutes)) paid")
                }
            }
            .foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private func employerColor(_ employer: Employer?) -> Color {
        let option = employer.flatMap { AccentColor(rawValue: $0.colorKey) } ?? .indigo
        return option.color(using: NummusTheme(colorScheme: colorScheme))
    }

    private func localCalendar(for shift: ShiftRecord) -> Calendar {
        var local = calendar
        local.timeZone = TimeZone(identifier: shift.timeZoneIdentifier) ?? calendar.timeZone
        return local
    }

    private func addShift() {
        let employer = activeEmployers.first { $0.id == employerFilter } ?? activeEmployers.first
        guard let employer else { return }
        editor = Editor(
            draft: ShiftDraft(employerID: employer.id, day: selectedDay, calendar: calendar),
            calendar: calendar, editing: nil)
    }

    private func openEditor(for shift: ShiftRecord, duplicate: Bool = false) {
        let local = localCalendar(for: shift)
        let paidMinutes = paidBreaks.first { $0.shiftID == shift.id }?.minutes ?? 0
        editor = Editor(
            draft: ShiftDraft(
                shift: shift, calendar: local, duplicate: duplicate, paidBreakMinutes: paidMinutes),
            calendar: local, editing: duplicate ? nil : shift)
    }

    private struct Editor: Identifiable {
        let id = UUID()
        let draft: ShiftDraft
        let calendar: Calendar
        let editing: ShiftRecord?
    }
}
