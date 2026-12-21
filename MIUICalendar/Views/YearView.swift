import Foundation
import SwiftUI

struct YearView: View {
    let zoomed: Bool
    @State private var scrollOrigin: CGFloat = 0
    @Namespace private var gridSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(CalendarViewModel.self) private var model
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let context = model.context(for: model.displayedYear)

        VStack(spacing: 0) {
            yearHeader(context)
                .background(Theme.card)
                .zIndex(1)

            GeometryReader { geometry in
                let grid = YearGridLayout(size: geometry.size)
                let point = grid.center(month: model.displayedMonthNumber, origin: scrollOrigin)
                let x = point.x
                let y = point.y
                let anchor = UnitPoint(x: x / max(1, geometry.size.width), y: y / max(1, geometry.size.height))
                let current = CalendarMath.calendar.dateComponents([.year, .month], from: model.today)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: grid.rowGap) {
                        ForEach(0..<4, id: \.self) { row in
                            HStack(alignment: .top, spacing: grid.columnGap) {
                                ForEach(context.months.dropFirst(row * 3).prefix(3)) { month in
                                    MiniMonthView(
                                        month: month,
                                        year: model.displayedYear,
                                        isCurrentMonth: current.year == context.year && current.month == month.month,
                                        onSelectDate: { date in
                                            Haptics.impact(.light, enabled: settings.hapticsEnabled)
                                            model.select(date, mode: .month)
                                        },
                                        onOpenMonth: {
                                            Haptics.selection(enabled: settings.hapticsEnabled)
                                            model.showMonth(month.month, year: model.displayedYear)
                                        }
                                    )
                                    .frame(width: grid.cellWidth, height: grid.cellHeight, alignment: .top)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, grid.inset)
                    .padding(.bottom, 104)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.frame(in: .named(gridSpace)).minY
                    } action: { scrollOrigin = $0 }
                }
                .coordinateSpace(name: gridSpace)
                .simultaneousGesture(yearSwipe)
                .scaleEffect(zoomed ? 2.55 : 1, anchor: anchor)
                .offset(x: zoomed ? geometry.size.width * 0.5 - x : 0,
                        y: zoomed ? geometry.size.height * 0.31 - y : 0)
            }
            .clipped()
        }
        .clipped()
        .background(Theme.card.ignoresSafeArea())
    }

    private func yearHeader(_ context: YearContext) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text(String(model.displayedYear))
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(Theme.primary)
                .contentTransition(.numericText())

            VStack(alignment: .leading, spacing: 5) {
                if settings.showLunar { legendRow(color: Theme.red, text: "\(context.ganzhiYear)\(context.zodiac)年") }
                if settings.showLunar { legendRow(color: Theme.accent, text: "农历初一") }
            }
            .padding(.top, 6)

            Spacer(minLength: 8)

            HeaderActionButtons()
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private func legendRow(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Capsule()
                .fill(color)
                .frame(width: 11, height: 2)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondary)
        }
    }

    private var yearSwipe: some Gesture {
        DragGesture(minimumDistance: 28)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > abs(value.translation.height) * 1.4,
                      abs(horizontal) > 46 else { return }
                Haptics.impact(.light, enabled: settings.hapticsEnabled)
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.3, extraBounce: 0.02)) {
                    model.shiftYear(horizontal < 0 ? 1 : -1)
                }
            }
    }
}

struct YearGridLayout {
    let size: CGSize
    let inset: CGFloat = 18
    let columnGap: CGFloat = 12
    let rowGap: CGFloat = 10
    var cellWidth: CGFloat { max(0, (size.width - 2 * (inset + columnGap)) / 3) }
    var cellHeight: CGFloat { max(148, (size.height - 128) / 4) }

    func center(month: Int, origin: CGFloat) -> CGPoint {
        let column = CGFloat((month - 1) % 3)
        let row = CGFloat((month - 1) / 3)
        return CGPoint(x: inset + column * (cellWidth + columnGap) + cellWidth / 2,
                       y: origin + row * (cellHeight + rowGap) + cellHeight / 2)
    }
}
