import SwiftUI
import Foundation

struct WeekView: View {
    let fromMonth: Bool
    @Environment(CalendarViewModel.self) private var model
    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var gutter: CGFloat { settings.use24Hour ? 38 : 64 }

    private var days: [Date] { model.weekDates }

    var body: some View {
        let week = days
        let start = week.first ?? CalendarMath.startOfDay(model.selection)
        let end = CalendarMath.add(.day, value: 7, to: start)
        let weekOccurrences = store.occurrences(from: start, to: end)
        let allDayOccurrences = weekOccurrences.filter { $0.isAllDay }
        VStack(spacing: 0) {
            CalendarHeader(title: CalendarMath.monthTitle(model.selection))

            weekStrip

            if !allDayOccurrences.isEmpty {
                allDayStrip(allDayOccurrences)
            }

            WeekTimeline(
                days: week,
                segments: weekOccurrences.flatMap { $0.timedSegments(in: week) },
                categories: store.categories,
                use24Hour: settings.use24Hour,
                gutter: gutter,
                onSelect: { router.detailEvent = $0 }
            )
            .padding(.bottom, 4)
            .offset(y: fromMonth ? 100 : 0)
        }
        .background(Theme.card.ignoresSafeArea())
        .simultaneousGesture(weekSwipe)
    }

    private var weekStrip: some View {
        HStack(spacing: 0) {
            Group {
                if settings.showWeekNumbers {
                    Text("\(model.weekNumber)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 21)
                } else {
                    Color.clear.frame(height: 1)
                }
            }
            .frame(width: gutter)

            ForEach(Array(days.enumerated()), id: \.offset) { _, date in
                if let cell = model.day(for: date) {
                    Button {
                        Haptics.selection(enabled: settings.hapticsEnabled)
                        model.select(date)
                    } label: {
                        WeekDayButton(
                            cell: cell,
                            isSelected: CalendarMath.isSameDay(date, model.selection),
                            isToday: CalendarMath.isSameDay(date, model.today),
                            showLunar: settings.showLunar,
                            showFestivals: settings.showFestivals
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(CalendarMath.isSameDay(date, model.selection) ? [.isSelected] : [])
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 62)
                }
            }
        }
        .padding(.top, 2)
        .padding(.bottom, 8)
    }

    private func allDayStrip(_ allDayOccurrences: [EventOccurrence]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(allDayOccurrences) { occurrence in
                    Button {
                        router.detailEvent = occurrence.event
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(Color(hex: store.category(id: occurrence.event.categoryID).colorHex))
                                .frame(width: 6, height: 6)
                            Text(occurrence.event.trimmedTitle.isEmpty ? "全天日程" : occurrence.event.trimmedTitle)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            Text(CalendarMath.dateText(occurrence.start))
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.bottom, 6)
    }

    private var weekSwipe: some Gesture {
        DragGesture(minimumDistance: 28)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > abs(value.translation.height) * 1.4,
                      abs(horizontal) > 46 else { return }
                Haptics.impact(.light, enabled: settings.hapticsEnabled)
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.3, extraBounce: 0.02)) {
                    model.shiftWeek(horizontal < 0 ? 1 : -1)
                }
            }
    }
}

private struct WeekDayButton: View {
    let cell: DayCell
    let isSelected: Bool
    let isToday: Bool
    let showLunar: Bool
    let showFestivals: Bool

    var body: some View {
        VStack(spacing: 6) {
            Text(CalendarMath.weekdayShortName(cell.date))
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Theme.primary)

            VStack(spacing: 1) {
                Text("\(cell.day)")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(numberColor)

                if let label = cell.gridLabel(showLunar: showLunar, showFestivals: showFestivals) {
                    Text(label)
                        .font(.system(size: 10.5))
                        .foregroundStyle(isSelected ? Color.white.opacity(0.92) : Theme.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 51)
            .background(isSelected ? Theme.accent : (isToday ? Theme.softAccent : Color.clear),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .padding(.horizontal, 1.5)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var numberColor: Color {
        if isSelected { return .white }
        if isToday { return Theme.accent }
        return cell.isWeekend || (showFestivals && cell.labelIsSpecial) ? Theme.accent : Theme.primary
    }
}

private struct WeekTimeline: View {
    let days: [Date]
    let segments: [TimelineSegment]
    let categories: [EventCategory]
    let use24Hour: Bool
    let gutter: CGFloat
    let onSelect: (CalendarEvent) -> Void

    private let hourHeight: CGFloat = 54
    private let rowCount = 24
    private let gridInset: CGFloat = 9

    var body: some View {
        GeometryReader { viewport in
            timeline(viewportHeight: viewport.size.height)
        }
    }

    private func timeline(viewportHeight: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    hourGrid

                    GeometryReader { geometry in
                        let columnWidth = max(1, (geometry.size.width - gutter) / 7)
                        ZStack(alignment: .topLeading) {
                            todayColumn(width: columnWidth)

                            ForEach(0..<7, id: \.self) { index in
                                Rectangle()
                                    .fill(Theme.separator)
                                    .frame(width: 0.5, height: geometry.size.height)
                                    .offset(x: gutter + CGFloat(index) * columnWidth)
                            }

                            ForEach(segments) { segment in
                                eventBlock(segment, columnWidth: columnWidth)
                            }

                            nowIndicator(columnWidth: columnWidth)
                        }
                    }
                    .frame(height: CGFloat(rowCount) * hourHeight)
                    .padding(.top, gridInset)
                }
            }
            .onAppear {
                let now = Date()
                let hour = CalendarMath.calendar.component(.hour, from: now)
                let containsToday = days.contains { CalendarMath.isSameDay($0, now) }
                let lookback = max(0, Int(viewportHeight / hourHeight) - 2)
                let target = max(0, containsToday ? hour - lookback : 8)
                proxy.scrollTo(target, anchor: .top)
            }
        }
    }

    private var hourGrid: some View {
        VStack(spacing: 0) {
            ForEach(0..<rowCount, id: \.self) { hour in
                HStack(alignment: .top, spacing: 0) {
                    Text(hourLabel(hour))
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: gutter - 8, alignment: .trailing)
                        .padding(.trailing, 8)
                        .offset(y: -5)

                    Rectangle()
                        .fill(Theme.separator)
                        .frame(height: 0.5)
                        .offset(y: -0.25)
                }
                .padding(.top, gridInset)
                .frame(height: hourHeight, alignment: .top)
                .id(hour)
            }

            HStack(spacing: 0) {
                Text(hourLabel(0))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: gutter - 8, alignment: .trailing)
                    .padding(.trailing, 8)
                Spacer()
            }
            .padding(.top, gridInset - 5)
            .frame(height: 22, alignment: .top)
        }
    }

    @ViewBuilder
    private func todayColumn(width: CGFloat) -> some View {
        if let index = days.firstIndex(where: { CalendarMath.isSameDay($0, Date()) }) {
            Rectangle()
                .fill(Theme.accent.opacity(0.018))
                .frame(width: width, height: CGFloat(rowCount) * hourHeight)
                .offset(x: gutter + CGFloat(index) * width)
        }
    }

    @ViewBuilder
    private func nowIndicator(columnWidth: CGFloat) -> some View {
        if let index = days.firstIndex(where: { CalendarMath.isSameDay($0, Date()) }) {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let components = CalendarMath.calendar.dateComponents([.hour, .minute], from: context.date)
                let minutes = CGFloat((components.hour ?? 0) * 60 + (components.minute ?? 0))
                let y = minutes / 60 * hourHeight

                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(Theme.red.opacity(0.9))
                        .frame(width: columnWidth, height: 1.2)
                        .offset(x: gutter + CGFloat(index) * columnWidth, y: y)

                    Text(CalendarMath.timeText(context.date, use24Hour: use24Hour))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2.5)
                        .background(Theme.red, in: Capsule())
                        .offset(x: 2, y: max(0, y - 8))
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func eventBlock(_ segment: TimelineSegment, columnWidth: CGFloat) -> some View {
        let occurrence = segment.occurrence
        let y = CGFloat(segment.startMinute) / 60 * hourHeight
        let rawHeight = CGFloat(segment.endMinute - segment.startMinute) / 60 * hourHeight
        let height = min(max(rawHeight, 22), CGFloat(rowCount) * hourHeight - y)
        let category = categories.first { $0.id == occurrence.event.categoryID } ?? categories.first ?? EventCategory.life

        return Button {
            onSelect(occurrence.event)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(occurrence.event.trimmedTitle.isEmpty ? "未命名日程" : occurrence.event.trimmedTitle)
                    .font(.system(size: 9.5, weight: .semibold))
                    .lineLimit(height > 40 ? 3 : 1)

                if height > 32 {
                    Text(CalendarMath.timeText(segment.start, use24Hour: use24Hour))
                        .font(.system(size: 8.5, weight: .regular))
                        .opacity(0.9)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 3.5)
            .padding(.vertical, 3)
            .frame(width: max(4, columnWidth - 3), height: height, alignment: .topLeading)
            .background(
                Color(hex: category.colorHex).opacity(0.92),
                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
            )
            .clipped()
        }
        .buttonStyle(.plain)
        .offset(
            x: gutter + CGFloat(segment.column) * columnWidth + 1.5,
            y: y
        )
    }

    private func hourLabel(_ hour: Int) -> String {
        if use24Hour {
            return String(format: "%02d:00", hour)
        }
        let suffix = hour < 12 ? "上午" : "下午"
        let display = hour % 12 == 0 ? 12 : hour % 12
        return "\(suffix)\(display):00"
    }
}
