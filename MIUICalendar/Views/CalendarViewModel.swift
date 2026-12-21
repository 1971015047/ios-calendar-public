import Foundation
import Observation

enum CalendarMode: String, CaseIterable, Identifiable, Hashable {
    case year
    case month
    case week
    case day

    var id: String { rawValue }

    var title: String {
        switch self {
        case .year: return "年"
        case .month: return "月"
        case .week: return "周"
        case .day: return "日"
        }
    }
}

@MainActor
@Observable
final class CalendarViewModel {
    private(set) var mode: CalendarMode = .month
    var today: Date
    var selection: Date
    var displayedMonth: Date
    var displayedYear: Int
    var agendaExpanded = false

    @ObservationIgnored private var contexts: [Int: YearContext] = [:]

    init(now: Date = Date()) {
        let day = CalendarMath.startOfDay(now)
        today = day
        selection = day
        displayedMonth = CalendarMath.monthStart(day)
        displayedYear = CalendarMath.calendar.component(.year, from: day)
        #if DEBUG && targetEnvironment(simulator)
        if let requested = ProcessInfo.processInfo.environment["CALENDAR_PREVIEW_MODE"],
           let preview = CalendarMode(rawValue: requested) {
            mode = preview
            if let reference = CalendarMath.date(year: 2026, month: 12, day: 20) {
                select(reference)
            }
        }
        #endif
    }

    var selectedDayKey: Int { CalendarMath.dayKey(selection) }
    var displayedMonthNumber: Int {
        CalendarMath.calendar.component(.month, from: displayedMonth)
    }
    var displayedMonthContext: MonthContext? {
        context(for: displayedYear).month(displayedMonthNumber)
    }
    var displayedMonthDay: DayCell? {
        context(for: displayedYear).day(for: selection)
    }
    var weekDates: [Date] { CalendarMath.weekDates(selection) }
    var weekNumber: Int { CalendarMath.weekNumber(selection) }

    func refreshToday(now: Date = Date()) {
        let currentDay = CalendarMath.startOfDay(now)
        guard currentDay != today else { return }
        let followingToday = CalendarMath.isSameDay(selection, today)
        today = currentDay
        if followingToday { select(currentDay) }
    }

    func context(for year: Int) -> YearContext {
        if let cached = contexts[year] {
            return cached
        }
        let built = YearContextBuilder.build(year: year)
        contexts[year] = built
        return built
    }

    func day(for date: Date) -> DayCell? {
        let year = CalendarMath.calendar.component(.year, from: date)
        return context(for: year).day(for: date)
    }

    func select(_ date: Date, mode newMode: CalendarMode? = nil) {
        let day = CalendarMath.startOfDay(date)
        selection = day
        displayedMonth = CalendarMath.monthStart(day)
        displayedYear = CalendarMath.calendar.component(.year, from: day)
        if let newMode, mode != newMode {
            agendaExpanded = false
            mode = newMode
        }
    }

    func setMode(_ newMode: CalendarMode) {
        guard mode != newMode else { return }
        #if DEBUG && targetEnvironment(simulator)
        if mode == .month, newMode == .year,
           let source = ProcessInfo.processInfo.environment["CALENDAR_FRAME_PROBE"] {
            YearFrameProbe().begin(source: source)
        }
        #endif
        mode = newMode
        // Selection and paging already keep the year/month in sync. Reassigning
        // them on a pure tab switch would invalidate both grids.
        if agendaExpanded { agendaExpanded = false }
    }

    func shiftMonth(_ delta: Int) {
        guard delta != 0 else { return }
        let target = CalendarMath.add(.month, value: delta, to: displayedMonth)
        let targetMonth = CalendarMath.monthStart(target)
        let day = CalendarMath.calendar.component(.day, from: selection)
        let maximum = CalendarMath.daysInMonth(targetMonth)
        let year = CalendarMath.calendar.component(.year, from: targetMonth)
        let month = CalendarMath.calendar.component(.month, from: targetMonth)
        let newDate = CalendarMath.date(year: year, month: month, day: min(day, maximum)) ?? targetMonth
        selection = CalendarMath.startOfDay(newDate)
        displayedMonth = targetMonth
        displayedYear = year
    }

    func shiftWeek(_ delta: Int) {
        guard delta != 0 else { return }
        selection = CalendarMath.add(.day, value: delta * 7, to: selection)
        displayedMonth = CalendarMath.monthStart(selection)
        displayedYear = CalendarMath.calendar.component(.year, from: selection)
    }

    func shiftYear(_ delta: Int) {
        guard delta != 0 else { return }
        let targetYear = displayedYear + delta
        let month = CalendarMath.calendar.component(.month, from: selection)
        let desiredDay = CalendarMath.calendar.component(.day, from: selection)
        let first = CalendarMath.date(year: targetYear, month: month, day: 1) ?? Date()
        let maximum = CalendarMath.daysInMonth(first)
        let newDate = CalendarMath.date(year: targetYear, month: month, day: min(desiredDay, maximum)) ?? first
        selection = CalendarMath.startOfDay(newDate)
        displayedYear = targetYear
        displayedMonth = CalendarMath.monthStart(newDate)
    }

    func goToToday() {
        refreshToday()
        select(today)
    }

    func showMonth(_ month: Int, year: Int? = nil) {
        let targetYear = year ?? displayedYear
        guard let first = CalendarMath.date(year: targetYear, month: month, day: 1) else { return }
        let day = CalendarMath.calendar.component(.day, from: selection)
        let validDay = min(day, CalendarMath.daysInMonth(first))
        let date = CalendarMath.date(year: targetYear, month: month, day: validDay) ?? first
        select(date, mode: .month)
    }

    func upcomingFestivals(limit: Int = 6) -> [FestivalOccurrence] {
        let start = CalendarMath.startOfDay(selection)
        let year = CalendarMath.calendar.component(.year, from: start)
        var items = context(for: year).festivals
        items.append(contentsOf: context(for: year + 1).festivals)

        var seen = Set<String>()
        let filtered = items
            .filter { $0.date >= start && $0.countsInCountdown }
            .filter { seen.insert($0.id).inserted }
            .sorted {
                if $0.date != $1.date { return $0.date < $1.date }
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                return $0.name < $1.name
            }
        return Array(filtered.prefix(limit))
    }
}
