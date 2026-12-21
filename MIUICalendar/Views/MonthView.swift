import Foundation
import SwiftUI

struct MonthView: View {
    let foldToWeek: Bool
    let fromYear: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(CalendarViewModel.self) private var model
    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                CalendarHeader(title: "\(model.displayedMonthNumber)月")
                weekdayHeader
                if let month = model.displayedMonthContext {
                    foldingGrid(month)
                        .scaleEffect(fromYear ? 0.82 : 1, anchor: .center)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .background {
                UnevenRoundedRectangle(bottomLeadingRadius: 18, bottomTrailingRadius: 18)
                    .fill(Theme.card)
                    .ignoresSafeArea(edges: .top)
            }

            agenda
                .offset(y: fromYear ? 68 : 0)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.30), value: model.agendaExpanded)
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                Text(CalendarMath.weekdaySymbols[index])
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.primary.opacity(0.82))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
        .padding(.bottom, 6)
    }

    private func foldingGrid(_ month: MonthContext) -> some View {
        let fold = CalendarFold(month: month, dayKey: model.selectedDayKey)
        return FoldPanel(fold: fold, foldToWeek: foldToWeek, grid: monthGrid(month))
    }

    private func monthGrid(_ month: MonthContext) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(month.weeks.prefix(month.visibleRows).enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(week) { cell in
                        MonthDayCell(
                            cell: cell,
                            isSelected: CalendarMath.isSameDay(cell.date, model.selection),
                            isCurrentMonth: cell.month == month.month && cell.year == model.displayedYear,
                            showLunar: settings.showLunar,
                            showFestivals: settings.showFestivals,
                            showBadge: settings.showHolidayBadges,
                            categories: store.categories(on: cell.date),
                            onTap: {
                                Haptics.selection(enabled: settings.hapticsEnabled)
                                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                                    model.select(cell.date)
                                }
                            }
                        )
                    }
                }
                .frame(height: month.visibleRows == 6 ? 57 : 70)
                .accessibilityHidden(model.agendaExpanded && !week.contains { $0.dayKey == model.selectedDayKey })
            }
        }
        .padding(.horizontal, 8)
    }

    private var agenda: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 12) {
                if settings.showLunar, let cell = model.day(for: model.selection) {
                    LunarInfoCard(cell: cell)
                }

                let upcoming = model.upcomingFestivals(limit: model.agendaExpanded ? 10 : 4)
                if settings.showFestivals, !upcoming.isEmpty {
                    CountdownCard(items: upcoming, reference: model.selection)
                }

                AgendaList(
                    occurrences: store.occurrences(on: model.selection),
                    onSelect: { router.detailEvent = $0 },
                    onAdd: { router.addEvent(on: model.selection) }
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 112)
        }
        .frame(maxHeight: .infinity)
    }
}

// Isolate per-frame drag state from the store and lunar/agenda lookups.
private struct FoldPanel<Grid: View>: View {
    let fold: CalendarFold
    let foldToWeek: Bool
    let grid: Grid
    @Environment(CalendarViewModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var translation: CGSize = .zero

    var body: some View {
        let progress = fold.progress(compact: model.agendaExpanded || foldToWeek,
                                     translation: translation.height)
        return VStack(spacing: 0) {
            grid
                .fixedSize(horizontal: false, vertical: true)
                .offset(x: reduceMotion ? 0 : translation.width * 0.45,
                        y: fold.offset(progress))
                .frame(height: fold.height(progress), alignment: .top)
                .clipped()
                .contentShape(Rectangle())
            handle
        }
        .contentShape(Rectangle())
        .simultaneousGesture(calendarDrag(fold))
        .animation(translation == .zero && !reduceMotion ? .smooth(duration: 0.26) : nil,
                   value: translation == .zero)
    }

    private func calendarDrag(_ fold: CalendarFold) -> some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .updating($translation) { value, state, transaction in
                transaction.animation = nil
                let delta = value.translation
                if state.width != 0 || (state.height == 0 && abs(delta.width) > abs(delta.height)) {
                    state = CGSize(width: delta.width, height: 0)
                } else {
                    state = CGSize(width: 0, height: delta.height)
                }
            }
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                let horizontal = translation.width != 0 || (translation == .zero && abs(dx) > abs(dy))
                if horizontal {
                    let distance = dx * 0.55 + value.predictedEndTranslation.width * 0.45
                    guard abs(distance) > 48 else { return }
                    Haptics.impact(.light, enabled: settings.hapticsEnabled)
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.28)) {
                        if model.agendaExpanded {
                            model.shiftWeek(distance < 0 ? 1 : -1)
                        } else {
                            model.shiftMonth(distance < 0 ? 1 : -1)
                        }
                    }
                } else {
                    let compact = fold.endState(compact: model.agendaExpanded, translation: dy,
                                                projected: value.predictedEndTranslation.height)
                    guard compact != model.agendaExpanded else { return }
                    Haptics.impact(.light, enabled: settings.hapticsEnabled)
                    model.agendaExpanded = compact
                }
            }
    }

    private var handle: some View {
        Button {
            Haptics.selection(enabled: settings.hapticsEnabled)
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
                model.agendaExpanded.toggle()
            }
        } label: {
            Capsule()
                .fill(Theme.secondary.opacity(0.26))
                .frame(width: 34, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.agendaExpanded ? "收起日程" : "展开日程")
    }

}

private struct MonthDayCell: View {
    let cell: DayCell
    let isSelected: Bool
    let isCurrentMonth: Bool
    let showLunar: Bool
    let showFestivals: Bool
    let showBadge: Bool
    let categories: [EventCategory]
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 1.5) {
            Text("\(cell.day)")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(numberColor)
                .frame(height: 24)

            if let label = cell.gridLabel(showLunar: showLunar, showFestivals: showFestivals) {
                Text(label)
                    .font(.system(size: 10.5))
                    .foregroundStyle(labelColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .frame(height: 12)
            }

            if !categories.isEmpty {
                HStack(spacing: 2.5) {
                    ForEach(categories.prefix(3)) { category in
                        Circle()
                            .fill(Color(hex: category.colorHex))
                            .frame(width: 3.6, height: 3.6)
                    }
                }
                .frame(height: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 54)
        .background {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(background)
                .padding(.horizontal, 3)
        }
        .overlay {
            if isSelected && !cell.isToday {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Theme.accent, lineWidth: 1.3)
                    .padding(.horizontal, 3)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showBadge, let badge = cell.badge {
                badgeView(badge)
                    .padding(.trailing, 4)
            }
        }
        .opacity(isCurrentMonth ? 1 : 0.42)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var background: Color {
        if isSelected { return cell.isToday ? Theme.accent : .clear }
        if cell.isToday || (showBadge && cell.badge == .rest) { return Theme.softAccent }
        return .clear
    }

    private var numberColor: Color {
        if isSelected { return cell.isToday ? .white : Theme.primary }
        if cell.isToday { return Theme.accent }
        if showBadge && cell.badge == .rest { return Theme.accent }
        if !isCurrentMonth { return Theme.secondary }
        return cell.isWeekend || (showFestivals && cell.labelIsSpecial) ? Theme.accent : Theme.primary
    }

    private var labelColor: Color {
        if isSelected && cell.isToday { return .white.opacity(0.92) }
        return Theme.secondary
    }

    private func badgeView(_ badge: HolidayBadge) -> some View {
        let isRest = badge == .rest
        return Text(badge.rawValue)
            .font(.system(size: 7.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 13, height: 13)
            .background(
                Circle().fill(
                    isSelected && cell.isToday
                        ? Color.white.opacity(0.24)
                        : (isRest ? Theme.accent : Theme.red)
                )
            )
    }

    private var accessibilityLabel: String {
        var value = "\(cell.month)月\(cell.day)日"
        if cell.isToday { value += "，今天" }
        if showLunar { value += "，农历\(cell.lunarDayText)" }
        if let label = cell.gridLabel(showLunar: false, showFestivals: showFestivals) {
            value += "，\(label)"
        }
        if showBadge, let badge = cell.badge { value += "，\(badge.rawValue)" }
        return value
    }
}
