import NummusCore
import SwiftData
import SwiftUI

struct WorkCalendarView: View {
    @Environment(\.calendar) private var systemCalendar
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.timeZone) private var timeZone
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @AppStorage(SettingsView.reportingCurrencyKey) private var reportingCurrency: Currency = .eur
    @Query(sort: \Employer.name) private var employers: [Employer]
    @Query private var archives: [EmployerArchive]
    @Query private var paidBreaks: [ShiftPaidBreak]
    @Query(sort: \ShiftRecord.start) private var shifts: [ShiftRecord]
    @Query private var deductions: [EstimatedDeduction]
    @Query private var premiums: [ShiftPayAddition]
    @Query private var payPeriods: [PayrollPeriod]
    @Environment(BillNotificationRoute.self) private var reminderRoute
    @State private var notifiedPeriod: UUID?
    @State private var selectedDay: Date = .now
    @State private var currentDay: Date = .now
    @State private var employerFilter: UUID?
    @State private var editor: Editor?
    @State private var addsEmployer = false
    @State private var confirmsWeekCopy = false
    @State private var copyError: LocalizedStringKey?

    let isActive: Bool

    private var calendar: Calendar {
        var local = systemCalendar
        local.timeZone = timeZone
        return local
    }

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    monthCalendar.id("work-calendar")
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
                if !employers.isEmpty {
                    workDestinations
                }
                if let week = calendar.dateInterval(of: .weekOfYear, for: selectedDay),
                    !shifts.isEmpty
                {
                    weeklySummary(week)
                }
                if employers.isEmpty {
                    Section {
                        Text("No employers yet").foregroundStyle(.secondary)
                    }
                }
            }
            .onChange(of: isActive) { _, active in
                if active { proxy.scrollTo("work-calendar", anchor: .top) }
            }
        }
        .nummusCanvas()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if activeEmployers.isEmpty {
                NummusActionBar {
                    Button {
                        addsEmployer = true
                    } label: {
                        NummusActionLabel(title: "Add employer", icon: "briefcase")
                    }
                    .buttonStyle(.borderedProminent)
                    .nummusControlTint()
                }
            } else {
                addShiftButton
            }
        }
        .toolbar {
            if !employers.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Payroll") {
                        PayrollView(employerID: employerFilter)
                    }
                }
            }
        }
        .onChange(of: isActive, initial: true) { _, active in
            guard active else { return }
            currentDay = .now
            selectedDay = currentDay
            employerFilter = nil
            openReminder()
        }
        .onChange(of: reminderRoute.shiftID) { openReminder() }
        .onChange(of: reminderRoute.periodID) { openReminder() }
        .onChange(of: timeZone) { updateToday() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            updateToday()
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
        .sheet(isPresented: $addsEmployer) {
            NavigationStack {
                EmployerForm(
                    mode: .create(
                        reportingCurrency,
                        AccentColor.suggested(excluding: employers.map(\.colorKey))))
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
                    if editor.editing == nil {
                        selectedDay = date
                        employerFilter = nil
                    }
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

    private func openReminder() {
        guard isActive else { return }
        if let id = reminderRoute.shiftID {
            reminderRoute.shiftID = nil
            if let shift = shifts.first(where: { $0.id == id }) {
                selectedDay = shift.start
                employerFilter = nil
                openEditor(for: shift)
            }
        }
        if let id = reminderRoute.periodID {
            reminderRoute.periodID = nil
            notifiedPeriod = id
        }
    }

    private func updateToday() {
        let wasOnToday = calendar.isDate(selectedDay, inSameDayAs: currentDay)
        currentDay = .now
        if isActive, wasOnToday { selectedDay = currentDay }
    }

    private var activeEmployerIDs: Set<UUID> {
        Set(employers.map(\.id)).subtracting(archives.map(\.employerID))
    }

    private var activeEmployers: [Employer] {
        let ids = activeEmployerIDs
        return employers.filter { ids.contains($0.id) }
    }

    private var dayShifts: [ShiftRecord] {
        shifts(on: selectedDay, in: visibleShifts).sorted { $0.start < $1.start }
    }

    private var visibleShifts: [ShiftRecord] {
        shifts.filter { employerFilter == nil || $0.employerID == employerFilter }
    }

    private var addShiftButton: some View {
        NummusActionBar {
            Button(action: addShift) {
                NummusActionLabel(title: "Add shift", icon: "plus")
            }
            .buttonStyle(.borderedProminent)
            .nummusControlTint()
        }
    }

    private var workDestinations: some View {
        Section("Work tools") {
            NavigationLink {
                EmployersView()
            } label: {
                NummusDestinationLabel(title: "Employers", icon: "briefcase")
            }
            if !shifts.isEmpty {
                NavigationLink {
                    WorkHistoryView(date: selectedDay, employerID: employerFilter)
                } label: {
                    NummusDestinationLabel(title: "Work history", icon: "clock.arrow.circlepath")
                }
            }
        }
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

        let monthEmployerIDs = Set(monthShifts.filter { $0.status != .cancelled }.map(\.employerID))
        let legend = employers.filter { monthEmployerIDs.contains($0.id) }

        return VStack(spacing: 8) {
            HStack {
                Text(first, format: .dateTime.month(.wide).year())
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if !calendar.isDate(selectedDay, inSameDayAs: currentDay) {
                    Button("Today") { selectedDay = currentDay }
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("calendar-today")
                }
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
                        dayButton(date, shifts: shifts(on: date, in: monthShifts), legend: legend)
                    }
                }
            }
            if !legend.isEmpty {
                DisclosureGroup("Calendar legend") {
                    ForEach(Array(legend.enumerated()), id: \.element.id) { index, employer in
                        Label(employer.name, systemImage: marker(at: index))
                            .foregroundStyle(employerColor(employer))
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, 4)
            }
        }
        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
    }

    private func dayButton(_ date: Date, shifts: [ShiftRecord], legend: [Employer]) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selectedDay)
        let theme = NummusTheme(colorScheme: colorScheme)
        let active = shifts.filter { $0.status != .cancelled }
        let employerIDs = Set(active.map(\.employerID))
        let markers = legend.enumerated().filter { employerIDs.contains($0.element.id) }
        let isToday = calendar.isDate(date, inSameDayAs: currentDay)
        let fill = markers.isEmpty ? Color.clear : theme.accentSurface

        return Button {
            selectedDay = date
        } label: {
            VStack(spacing: 2) {
                Text(calendar.component(.day, from: date), format: .number)
                    .font(.subheadline.weight(isToday || !markers.isEmpty ? .bold : .regular))
                    .underline(isToday)
                    .foregroundStyle(isToday ? theme.accent : theme.text)
                if !markers.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(Array(markers.prefix(2)), id: \.element.id) { index, employer in
                            Image(systemName: marker(at: index))
                                .font(.system(size: 6))
                                .foregroundStyle(employerColor(employer))
                        }
                        if markers.count > 2 {
                            Text("+\(markers.count - 2)").font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(theme.text)
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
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
        .accessibilityValue(
            Text("\(active.count) shifts") + Text(verbatim: markers.isEmpty ? "" : ": ")
                + Text(verbatim: markers.map(\.element.name).joined(separator: ", "))
        )
        .accessibilityIdentifier("calendar-day-\(calendar.component(.day, from: date))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func marker(at index: Int) -> String {
        let markers = [
            "circle.fill", "square.fill", "diamond.fill", "triangle.fill", "hexagon.fill",
        ]
        return markers[index % markers.count]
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
            Text(shift.status.title).foregroundStyle(.secondary)
            if let timing = shift.timing {
                LabeledContent("Duration", value: minutesText(timing.durationMinutes))
                if timing.unpaidBreakMinutes > 0 {
                    LabeledContent("Unpaid break", value: minutesText(timing.unpaidBreakMinutes))
                }
                if let paid = paidBreaks.first(where: { $0.shiftID == shift.id }), paid.minutes > 0
                {
                    LabeledContent("Paid break", value: minutesText(paid.minutes))
                }
                if shift.status != .cancelled {
                    LabeledContent("Paid time", value: minutesText(timing.paidMinutes))
                    if let code = shift.currencyCode, let currency = Currency(rawValue: code),
                        let estimate = try? PayrollPeriodEstimate(
                            shifts: [shift], deductions: deductions, currency: currency,
                            addition: 0, premiums: premiums)
                    {
                        let amount = Money(
                            minorUnits: estimate.net ?? estimate.gross, currency: currency)
                        LabeledContent(
                            estimate.net == nil ? "Estimated gross" : "Estimated net",
                            value: amount.displayText(locale: locale))
                    }
                }
            }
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
