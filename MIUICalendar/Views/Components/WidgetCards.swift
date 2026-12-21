import SwiftUI
import WidgetKit

enum CalendarCard: String, CaseIterable {
    case date, month, desk, agenda, overview, countdown, special

    var title: String {
        switch self {
        case .date: return "日期"
        case .month: return "月历"
        case .desk: return "精选台历"
        case .agenda: return "临近日程"
        case .overview: return "日程与月历"
        case .countdown: return "倒数日"
        case .special: return "特殊日程"
        }
    }
    var caption: String {
        switch self {
        case .date: return "今天的日期、星期和农历。"
        case .month: return "本月日历。大号还显示农历、节气与调休。"
        case .desk: return "雪山日出与本月日历。"
        case .agenda: return "查看未来七天的日程，轻点加号新建。"
        case .overview: return "在月历旁查看下一项日程。"
        case .countdown: return "距离下一个生日、纪念日或节日还有几天。"
        case .special: return "即将到来的生日、纪念日和节日。"
        }
    }
    var sizes: [WidgetFamily] {
        switch self {
        case .date, .countdown: return [.systemSmall]
        case .month: return [.systemSmall, .systemMedium, .systemLarge]
        case .desk: return [.systemLarge]
        case .agenda: return [.systemMedium, .systemLarge]
        case .overview, .special: return [.systemMedium]
        }
    }

    func link(for info: WidgetDay) -> URL {
        switch self {
        case .month, .desk: return WidgetDestination.link(.month, info.date)
        case .countdown, .special: return WidgetDestination.link(.day, info.milestones.first?.date ?? info.date)
        case .agenda, .overview:
            return WidgetDestination.link(info.snapshot.records == nil ? .settings : .day,
                                          max(info.date, info.agenda.first?.start ?? info.date))
        case .date: return WidgetDestination.link(.day, info.date)
        }
    }
}

private let cardBlue = Color(red: 0.19, green: 0.49, blue: 0.99)

struct CalendarCardView: View {
    let style: CalendarCard
    let family: WidgetFamily
    let info: WidgetDay
    private var large: Bool { family == .systemLarge }
    private var small: Bool { family == .systemSmall }
    private var dateNumber: String { String(info.day.day) }

    var body: some View {
        Group {
            switch style {
            case .date: dateCard
            case .month:
                if family == .systemMedium { splitMonth(withAgenda: false) }
                else { monthCard }
            case .desk: deskCard
            case .overview: splitMonth(withAgenda: true)
            case .agenda: agendaCard
            case .countdown: countdownCard
            case .special: specialCard
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.67)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(style == .desk ? 7 : (small ? 12 : 15))
        .environment(\.layoutDirection, .leftToRight)
    }

    private var dateCard: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(dateNumber).font(.system(size: 60, weight: .semibold, design: .rounded))
                .foregroundStyle(cardBlue).widgetAccentable()
            Spacer(minLength: 0)
            Text(CalendarMath.weekdayName(info.date)).font(.system(size: 17, weight: .semibold))
            Text(info.lunar.isEmpty ? info.yearMonth : "农历 \(info.lunar)")
                .font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
    }

    private var monthCard: some View {
        VStack(spacing: large ? 7 : 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(info.yearMonth).font(.system(size: large ? 24 : 14, weight: .semibold))
                Spacer(minLength: 0)
                Text(info.lunar).font(.system(size: large ? 14 : 11, weight: .medium)).foregroundStyle(.secondary)
            }
            WidgetMonthGrid(info: info, detailed: large)
        }
    }

    private func splitMonth(withAgenda: Bool) -> some View {
        GeometryReader { geo in
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(withAgenda ? "\(CalendarMath.dateText(info.date)) \(info.weekday)" : info.yearMonth)
                        .font(.system(size: withAgenda ? 16 : 20, weight: .semibold))
                    Text(withAgenda ? info.lunar : "\(info.weekday)  \(info.lunar)")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if withAgenda {
                        if let item = info.agenda.first {
                            Text(when(item)).font(.system(size: 13, weight: .medium)).foregroundStyle(cardBlue)
                            Text(item.event.title).font(.system(size: 16, weight: .semibold))
                                .privacySensitive()
                        } else {
                            Text(info.snapshot.records == nil ? "开启日程共享" : "近期暂无日程")
                                .font(.system(size: 13)).foregroundStyle(.secondary)
                        }
                    } else {
                        Text(dateNumber).font(.custom("Didot", fixedSize: geo.size.height * 0.59))
                    }
                }.frame(width: geo.size.width * 0.39, height: geo.size.height, alignment: .leading)
                WidgetMonthGrid(info: info, detailed: false)
            }
        }
    }

    private var deskCard: some View {
        GeometryReader { geo in
            VStack(spacing: 10) {
                Image("WinterSunrise").resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height * 0.545, alignment: .center)
                    .clipped().clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .accessibilityHidden(true)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(info.weekday).font(.system(size: 15, weight: .medium)).foregroundStyle(cardBlue)
                        Spacer(minLength: 0)
                        Text(dateNumber).font(.custom("Didot", fixedSize: geo.size.height * 0.19))
                        Text(info.lunar).font(.system(size: 14)).foregroundStyle(.secondary)
                    }.frame(width: geo.size.width * 0.33, alignment: .leading)
                    WidgetMonthGrid(info: info, detailed: false)
                }.padding(.horizontal, 10).padding(.bottom, 8)
            }
        }
    }

    private func when(_ item: EventOccurrence) -> String {
        let delta = CalendarMath.daysBetween(info.date, item.start)
        if delta > 0 { return delta == 1 ? "明天" : CalendarMath.dateText(item.start) }
        if item.isAllDay { return "全天" }
        if item.start <= info.date { return "进行中" }
        return CalendarMath.timeText(item.start, use24Hour: info.snapshot.clock24)
    }

    private var agendaCard: some View {
        VStack(spacing: large ? 9 : 5) {
            HStack(spacing: 6) {
                Text(info.snapshot.records == nil ? "临近日程" : "今日还有\(info.totalToday)个日程")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(cardBlue)
                Spacer(minLength: 0)
                Text("\(CalendarMath.dateText(info.date)) \(info.weekday)").foregroundStyle(.secondary)
                    .font(.system(size: 13))
                Link(destination: WidgetDestination.link(.add, info.date)) {
                    Image(systemName: "plus").font(.system(size: 17, weight: .medium))
                        .frame(width: 26, height: 26)
                }.foregroundStyle(cardBlue).accessibilityLabel("新建日程")
            }
            if info.agenda.isEmpty {
                Spacer(minLength: 0)
                Image(systemName: "calendar").font(.system(size: 22)).foregroundStyle(.secondary)
                Text(info.snapshot.records == nil ? "在日历设置中开启日程共享" : "未来七天暂无日程")
                    .font(.system(size: 14)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ForEach(info.agenda.prefix(large ? 4 : 2)) { item in
                    Link(destination: WidgetDestination.link(.day, max(info.date, item.start))) {
                        HStack(spacing: 10) {
                            Circle().fill(dot(item.event.categoryID)).frame(width: 7, height: 7)
                            Text(when(item)).font(.system(size: 14, weight: .medium)).frame(width: 65, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.event.title).font(.system(size: large ? 17 : 15, weight: .semibold))
                                if large && !item.isAllDay {
                                    Text("\(time(item.start)) – \(time(item.end))").font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(.primary).padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, maxHeight: large ? 65 : 44)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                        .privacySensitive()
                    }.tint(Color.primary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func dot(_ category: String) -> Color {
        switch category {
        case "birthday": return .orange
        case "anniversary": return .pink
        case "life": return .green
        default: return cardBlue
        }
    }

    private func time(_ date: Date) -> String {
        CalendarMath.timeText(date, use24Hour: info.snapshot.clock24)
    }

    private var countdownCard: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let event = info.milestones.first {
                Text(event.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(cardBlue)
                    .privacySensitive(info.snapshot.records != nil)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(event.days == 0 ? "今天" : String(event.days))
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                    if event.days > 0 { Text("天").font(.system(size: 15)) }
                }
                Spacer(minLength: 0)
                Text(CalendarMath.dateText(event.date)).font(.system(size: 15, weight: .medium))
                Text(CalendarMath.weekdayName(event.date)).font(.system(size: 13)).foregroundStyle(.secondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(3)
    }

    private var specialCard: some View {
        GeometryReader { geo in
            HStack(spacing: 15) {
                VStack(alignment: .leading, spacing: 3) {
                    Spacer(minLength: 0)
                    Text(info.weekday).font(.system(size: 16, weight: .medium))
                    Text("\(info.day.month)/\(info.day.day)")
                        .font(.system(size: 39, weight: .semibold, design: .rounded))
                }.frame(width: geo.size.width * 0.42, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(info.milestones.indices, id: \.self) { index in
                        let event = info.milestones[index]
                        Link(destination: WidgetDestination.link(.day, event.date)) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(event.title).font(.system(size: 14, weight: .medium)).foregroundStyle(.primary)
                                Text(event.days == 0 ? "今天" : "\(event.days)天")
                                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(cardBlue)
                            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }.tint(Color.primary).privacySensitive(info.snapshot.records != nil)
                    }
                }
            }
        }
        .background(RadialGradient(colors: [.yellow.opacity(0.22), .clear], center: .topLeading,
                                   startRadius: 0, endRadius: 150).padding(-16))
    }
}

private struct WidgetMonthGrid: View {
    let info: WidgetDay
    let detailed: Bool

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width / 7
            let header: CGFloat = detailed ? 21 : 16
            let h = max(1, (geometry.size.height - header) / CGFloat(info.month.visibleRows))
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(CalendarMath.weekdaySymbols, id: \.self) { text in
                        Text(text).font(.system(size: detailed ? 13 : 10, weight: .medium))
                            .frame(width: w, height: header)
                    }
                }
                ForEach(0..<info.month.visibleRows, id: \.self) { i in
                    HStack(spacing: 0) {
                        ForEach(info.month.weeks[i]) { cell in
                            entry(cell, width: w, height: h)
                        }
                    }
                }
            }
        }
    }

    private func entry(_ cell: DayCell, width: CGFloat, height: CGFloat) -> some View {
        let selected = cell.dayKey == info.day.dayKey
        let badge = info.snapshot.badges ? cell.badge : nil
        let holiday = badge == .rest || (badge == nil && cell.isWeekend)
        let ink: Color = selected ? .white : (holiday ? cardBlue : .primary)
        let side = max(1, min(width, height) - (detailed ? 1 : 0))
        return VStack(spacing: 1) {
            Text(String(cell.day))
                .font(.system(size: detailed ? 16 : min(13, side * 0.74), weight: .medium))
                .foregroundStyle(ink)
            if detailed, let label = cell.gridLabel(showLunar: info.snapshot.lunar, showFestivals: info.snapshot.festivals) {
                Text(label).font(.system(size: 10)).foregroundStyle(selected ? Color.white : Color.secondary)
            }
        }
        .frame(width: side, height: side)
        .background(selected ? cardBlue : (detailed && badge == .rest ? cardBlue.opacity(0.08) : Color.clear),
                    in: RoundedRectangle(cornerRadius: detailed ? 9 : 5, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if detailed, let badge {
                Text(badge.rawValue).font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 11, height: 11).background(badge == .rest ? cardBlue : Color.orange, in: Circle())
            }
        }
        .opacity(cell.month == info.day.month ? 1 : 0.18)
        .frame(width: width, height: height)
    }
}
