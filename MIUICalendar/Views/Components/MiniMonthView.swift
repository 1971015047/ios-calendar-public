import Foundation
import SwiftUI
import UIKit

struct MiniMonthView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarViewModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @State private var tile: RenderedMonth?
    let month: MonthContext
    let year: Int
    let isCurrentMonth: Bool
    let onSelectDate: (Date) -> Void
    let onOpenMonth: () -> Void

    var body: some View {
        let today = CalendarMath.dayKey(model.today)
        let showLunar = settings.showLunar
        let showFestivals = settings.showFestivals
        VStack(alignment: .leading, spacing: 5) {
            Button(action: onOpenMonth) {
                HStack {
                    Text("\(month.month)月")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(isCurrentMonth ? Theme.accent : Theme.primary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // The date labels are static during a zoom. Render once at display
            // resolution on a serial background actor, keeping hit targets live.
            GeometryReader { proxy in
                let key = MonthRenderKey(year: year, month: month.month, today: today,
                                         lunar: showLunar, festivals: showFestivals,
                                         dark: scheme == .dark, size: proxy.size, scale: scale)
                Color.clear
                    .overlay {
                        if let tile, tile.key == key {
                            Image(uiImage: tile.image).resizable().accessibilityHidden(true)
                        }
                    }
                    .task(id: key) {
                        guard tile?.key != key, key.size.width > 0, key.size.height > 0 else { return }
                        let result = await MonthRenderer.shared.draw(month, key: key)
                        guard !Task.isCancelled else { return }
                        tile = result
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { point in
                        if let date = MiniMonthLayout.date(at: point, width: proxy.size.width,
                                                          month: month, year: year) {
                            onSelectDate(date)
                        } else {
                            onOpenMonth()
                        }
                    }
                    .accessibilityRepresentation {
                        MonthDateControl(month: month, year: year, selectedKey: model.selectedDayKey,
                                         onSelectDate: onSelectDate)
                    }
            }
            .frame(height: MiniMonthLayout.firstRow + CGFloat(month.visibleRows) * MiniMonthLayout.stride)
        }
        .padding(.horizontal, 2)
    }
}

// Each month has a title button and one adjustable date. Assistive technologies
// can move by day or week without traversing a year's worth of button views.
private struct MonthDateControl: View {
    @State private var focus: Int?
    let month: MonthContext
    let year: Int
    let selectedKey: Int
    let onSelectDate: (Date) -> Void

    var body: some View {
        let days = MiniMonthLayout.dates(month: month, year: year)
        let initial = selectedKey / 100 == year * 100 + month.month ? selectedKey % 100 - 1 : 0
        let index = MiniMonthLayout.index(focus ?? initial, offset: 0, count: days.count)
        if days.indices.contains(index) {
            Button("\(month.month)月日期") { onSelectDate(days[index]) }
                .accessibilityValue("\(index + 1)日")
                .accessibilityHint("上下轻扫选择日期，轻点两下打开所选日期")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: focus = MiniMonthLayout.index(index, offset: 1, count: days.count)
                    case .decrement: focus = MiniMonthLayout.index(index, offset: -1, count: days.count)
                    @unknown default: break
                    }
                }
                .accessibilityAction(named: "下一周") {
                    focus = MiniMonthLayout.index(index, offset: 7, count: days.count)
                }
                .accessibilityAction(named: "上一周") {
                    focus = MiniMonthLayout.index(index, offset: -7, count: days.count)
                }
                .onChange(of: selectedKey) { _, _ in focus = nil }
        }
    }
}

enum MiniMonthLayout {
    static let firstRow: CGFloat = 17
    static let stride: CGFloat = 16

    static func dates(month: MonthContext, year: Int) -> [Date] {
        month.weeks.prefix(month.visibleRows).joined().compactMap {
            $0.year == year && $0.month == month.month ? $0.date : nil
        }
    }

    static func index(_ current: Int, offset: Int, count: Int) -> Int {
        max(0, min(current + offset, count - 1))
    }

    static func date(at point: CGPoint, width: CGFloat, month: MonthContext, year: Int) -> Date? {
        guard width > 0, point.x >= 0, point.x < width, point.y >= firstRow else { return nil }
        let row = Int((point.y - firstRow) / stride)
        let column = Int(point.x * 7 / width)
        guard row < month.visibleRows, month.weeks.indices.contains(row),
              month.weeks[row].indices.contains(column) else { return nil }
        let cell = month.weeks[row][column]
        return cell.year == year && cell.month == month.month ? cell.date : nil
    }
}

private struct MonthRenderKey: Equatable {
    let year: Int
    let month: Int
    let today: Int
    let lunar: Bool
    let festivals: Bool
    let dark: Bool
    let size: CGSize
    let scale: CGFloat
}

private struct RenderedMonth {
    let key: MonthRenderKey
    let image: UIImage
}

private actor MonthRenderer {
    static let shared = MonthRenderer()

    func draw(_ month: MonthContext, key: MonthRenderKey) -> RenderedMonth? {
        guard !Task.isCancelled else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = key.scale
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: key.size, format: format).image { renderer in
            let context = renderer.cgContext
            let ink = key.dark ? UIColor.white : UIColor.black
            let blue = UIColor(red: 52/255, green: 130/255, blue: 1, alpha: 1)
            let red = UIColor(red: 1, green: 77/255, blue: 79/255, alpha: 1)
            let weekday = UIFont.systemFont(ofSize: 9.5)
            let number = UIFont.systemFont(ofSize: 11.5)
            let width = key.size.width / 7
            func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ font: UIFont, _ color: UIColor) {
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let size = (text as NSString).size(withAttributes: attributes)
                let point = CGPoint(x: x - size.width / 2, y: y - size.height / 2)
                (text as NSString).draw(at: point, withAttributes: attributes)
            }
            func fill(_ rect: CGRect, radius: CGFloat, color: UIColor) {
                context.setFillColor(color.cgColor)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.fillPath()
            }
            for (index, symbol) in CalendarMath.weekdaySymbols.enumerated() {
                label(symbol, (CGFloat(index) + 0.5) * width, 6, weekday, ink.withAlphaComponent(0.78))
            }
            for (row, week) in month.weeks.prefix(month.visibleRows).enumerated() {
                for (column, cell) in week.enumerated() where cell.month == key.month && cell.year == key.year {
                    let x = (CGFloat(column) + 0.5) * width
                    let y = MiniMonthLayout.firstRow + CGFloat(row) * MiniMonthLayout.stride + 7
                    let today = cell.dayKey == key.today
                    if today {
                        fill(CGRect(x: x - width / 2, y: y - 7, width: width, height: 14), radius: 4, color: blue)
                    }
                    let accent = cell.isWeekend || (key.festivals && cell.labelIsSpecial)
                    label(String(cell.day), x, y, number, today ? .white : (accent ? blue : ink))
                    if key.lunar && cell.lunar.day == 1 {
                        let newYear = cell.lunar.month == 1 && !cell.lunar.isLeapMonth
                        fill(CGRect(x: x - 4.5, y: y + 5.5, width: 9, height: 1.4),
                             radius: 0.7, color: today ? .white : (newYear ? red : blue))
                    }
                }
            }
        }
        return RenderedMonth(key: key, image: image)
    }
}
