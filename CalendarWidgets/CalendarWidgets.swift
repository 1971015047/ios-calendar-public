import SwiftUI
import WidgetKit

struct CalendarEntry: TimelineEntry {
    let date: Date
    let info: WidgetDay
}

struct CalendarProvider: TimelineProvider {
    let style: CalendarCard

    func placeholder(in context: Context) -> CalendarEntry {
        entry(Date(), preview: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (CalendarEntry) -> Void) {
        completion(entry(Date(), preview: context.isPreview))
    }

    private func entry(_ now: Date, preview: Bool) -> CalendarEntry {
        let year = YearContextBuilder.build(year: CalendarMath.calendar.component(.year, from: now))
        let snapshot = preview ? WidgetSnapshot.demonstration(on: now) : WidgetSnapshot.read()
        let info = WidgetDay(date: now, snapshot: snapshot, year: year)
        return CalendarEntry(date: now, info: info)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CalendarEntry>) -> Void) {
        let snapshot = WidgetSnapshot.read()
        let now = Date()
        let points = snapshot.timeline(from: now, agenda: style == .agenda || style == .overview)
        var years: [Int: YearContext] = [:]
        let entries = points.map { date -> CalendarEntry in
            let key = CalendarMath.calendar.component(.year, from: date)
            let year = years[key] ?? YearContextBuilder.build(year: key)
            years[key] = year
            return CalendarEntry(date: date, info: WidgetDay(date: date, snapshot: snapshot, year: year))
        }
        let midnight = CalendarMath.add(.day, value: 1, to: CalendarMath.startOfDay(now))
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }
}

struct CalendarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let style: CalendarCard
    let entry: CalendarEntry

    var body: some View {
        CalendarCardView(style: style, family: family, info: entry.info)
            .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
            .widgetURL(style.link(for: entry.info))
    }
}

protocol CalendarWidget: Widget {
    var style: CalendarCard { get }
}

extension CalendarWidget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Calendar." + style.rawValue, provider: CalendarProvider(style: style)) { entry in
            CalendarWidgetView(style: style, entry: entry)
        }
        .configurationDisplayName(Text(style.title))
        .description(Text(style.caption))
        .supportedFamilies(style.sizes)
        .contentMarginsDisabled()
    }
}

struct DateCardWidget: CalendarWidget { let style = CalendarCard.date }
struct MonthCardWidget: CalendarWidget { let style = CalendarCard.month }
struct DeskCardWidget: CalendarWidget { let style = CalendarCard.desk }
struct AgendaCardWidget: CalendarWidget { let style = CalendarCard.agenda }
struct OverviewCardWidget: CalendarWidget { let style = CalendarCard.overview }
struct CountdownCardWidget: CalendarWidget { let style = CalendarCard.countdown }
struct SpecialCardWidget: CalendarWidget { let style = CalendarCard.special }

struct AgendaWidgets: WidgetBundle {
    var body: some Widget {
        AgendaCardWidget()
        OverviewCardWidget()
        CountdownCardWidget()
        SpecialCardWidget()
    }
}

@main
struct CalendarWidgets: WidgetBundle {
    var body: some Widget {
        DateCardWidget()
        MonthCardWidget()
        DeskCardWidget()
        AgendaWidgets().body
    }
}
