import Foundation
import SwiftUI
import UIKit

struct CalendarTabBar: View {
    let selection: CalendarMode
    let onSelect: (CalendarMode) -> Void

    @Environment(CalendarViewModel.self) private var model
    @Environment(AppSettings.self) private var settings

    private func choose(_ mode: CalendarMode) {
        guard mode != selection else { return }
        Haptics.selection(enabled: settings.hapticsEnabled)
        onSelect(mode)
    }

    var body: some View {
        let day = CalendarMath.calendar.component(.day, from: model.today)
        if #available(iOS 26.0, *) {
            SystemCalendarBar(selection: selection, today: day, choose: choose)
                .frame(maxWidth: .infinity)
                .frame(height: 64)
        } else {
            LegacyCalendarBar(selection: selection, today: day, choose: choose)
        }
    }
}

// Use UIKit's own floating bar, including its interactive lens, press and scrub
// gestures. Keep one CalendarPages instance so the year/month zoom survives.
@available(iOS 26.0, *)
private struct SystemCalendarBar: UIViewRepresentable {
    let selection: CalendarMode
    let today: Int
    let choose: (CalendarMode) -> Void

    @MainActor
    final class Coordinator: NSObject, UITabBarDelegate {
        var choose: (CalendarMode) -> Void
        var displayedDay: Int?
        var scale: CGFloat = 0

        init(choose: @escaping (CalendarMode) -> Void) {
            self.choose = choose
        }

        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            guard CalendarMode.allCases.indices.contains(item.tag) else { return }
            choose(CalendarMode.allCases[item.tag])
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(choose: choose) }

    func makeUIView(context: Context) -> UITabBar {
        let bar = UITabBar()
        bar.delegate = context.coordinator
        bar.tintColor = UIColor(Theme.accent)
        bar.accessibilityIdentifier = "calendar.tabs"
        let scale = max(1, context.environment.displayScale)
        bar.items = CalendarMode.allCases.enumerated().map { index, mode in
            let glyph = CalendarGlyph.image(mode, today: today, scale: scale)
            let item = UITabBarItem(title: mode.title, image: glyph, tag: index)
            item.accessibilityLabel = mode.title + "视图"
            item.accessibilityIdentifier = "calendar.tab." + mode.rawValue
            return item
        }
        context.coordinator.displayedDay = today
        context.coordinator.scale = scale
        return bar
    }

    func updateUIView(_ bar: UITabBar, context: Context) {
        let state = context.coordinator
        state.choose = choose
        guard let items = bar.items else { return }
        let scale = max(1, context.environment.displayScale)
        // Only the four small template glyphs are rendered. UIKit composites
        // the live backdrop. Never rebuild the items while a finger is down.
        if state.displayedDay != today || state.scale != scale {
            for (item, mode) in zip(items, CalendarMode.allCases) {
                guard state.displayedDay == nil || state.scale != scale || mode == .day else { continue }
                item.image = CalendarGlyph.image(mode, today: today, scale: scale)
            }
            state.displayedDay = today
            state.scale = scale
        }
        if let index = CalendarMode.allCases.firstIndex(of: selection),
           items.indices.contains(index), bar.selectedItem !== items[index] {
            bar.selectedItem = items[index]
        }
    }

}

// Draw the symbols without creating a nested SwiftUI graph in updateUIView.
@MainActor
private enum CalendarGlyph {
    static func image(_ mode: CalendarMode, today: Int, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 26, height: 24), format: format)
        return renderer.image { output in
            let context = output.cgContext
            context.setStrokeColor(UIColor.black.cgColor)
            context.setFillColor(UIColor.black.cgColor)
            let border = UIBezierPath(roundedRect: CGRect(x: 2, y: 2, width: 22, height: 20), cornerRadius: 5.5)
            border.lineWidth = 1.7
            border.stroke()
            switch mode {
            case .year:
                for row in 0..<3 {
                    for column in 0..<4 {
                        let x = 4.6 + CGFloat(column) * 4.8
                        let y = 6.2 + CGFloat(row) * 4.6
                        context.fillEllipse(in: CGRect(x: x, y: y, width: 2.4, height: 2.4))
                    }
                }
            case .month:
                for y in [8, 12, 16] {
                    context.fill(CGRect(x: 5, y: CGFloat(y) - 0.65, width: 16, height: 1.3))
                }
            case .week:
                context.fill(CGRect(x: 5, y: 8, width: 16, height: 1.3))
                UIBezierPath(roundedRect: CGRect(x: 5, y: 13, width: 16, height: 3.5), cornerRadius: 1.75).fill()
            case .day:
                let digits = String(today) as NSString
                let font = UIFont.systemFont(ofSize: 12, weight: .medium)
                let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
                let bounds = digits.size(withAttributes: attributes)
                digits.draw(at: CGPoint(x: 13 - bounds.width / 2, y: 13 - bounds.height / 2),
                            withAttributes: attributes)
            }
        }.withRenderingMode(.alwaysTemplate)
    }
}

private struct LegacyCalendarBar: View {
    let selection: CalendarMode
    let today: Int
    let choose: (CalendarMode) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var finger: CGFloat? = nil

    var body: some View {
        GeometryReader { bar in
            let modes = CalendarMode.allCases
            let width = bar.size.width
            let slot = max(2, width / CGFloat(modes.count))
            let current = modes.firstIndex(of: selection) ?? 0
            let center = (CGFloat(current) + 0.5) * slot
            let clamped = min(width - slot / 2, max(slot / 2, finger ?? center))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.tabSelection)
                    .frame(width: slot - 2, height: 50)
                    .scaleEffect(x: finger != nil && !reduceMotion ? 1.08 : 1)
                    .offset(x: clamped - slot / 2 + 1)
                    .animation(finger == nil && !reduceMotion ? .snappy(duration: 0.31) : nil,
                               value: clamped)
                    .allowsHitTesting(false)
                HStack(spacing: 0) {
                    ForEach(modes) { mode in
                        Button { choose(mode) } label: {
                            VStack(spacing: 4) {
                                TabGlyph(mode: mode, today: today, isSelected: mode == selection)
                                    .frame(width: 26, height: 23)
                                Text(mode.title)
                                    .font(.system(size: 11, weight: mode == selection ? .semibold : .regular))
                                    .foregroundStyle(Theme.primary)
                            }
                            .frame(width: slot, height: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(mode.title + "视图")
                        .accessibilityAddTraits(mode == selection ? [.isSelected] : [])
                    }
                }
            }
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 8)
                .updating($finger) { gesture, position, transaction in
                    guard position != nil || abs(gesture.translation.width) > abs(gesture.translation.height) else { return }
                    transaction.animation = nil
                    position = gesture.location.x
                }
                .onEnded { gesture in
                    guard abs(gesture.translation.width) > abs(gesture.translation.height) else { return }
                    choose(modes[CalendarScrub.index(at: gesture.location.x, width: width)])
                }
            )
        }
        .frame(height: 50)
        .padding(4)
        .background {
            Capsule()
                .fill(Theme.tabBarBackground)
                .overlay {
                    Capsule()
                        .stroke(Theme.separator, lineWidth: 0.6)
                }
                .shadow(color: Color.black.opacity(0.12), radius: 22, y: 10)
        }
        .padding(.horizontal, 23)
        .padding(.bottom, 4)
    }
}

private struct TabGlyph: View {
    let mode: CalendarMode
    let today: Int
    let isSelected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                .stroke(Theme.primary, lineWidth: 1.7)
                .frame(width: 21, height: 19)

            switch mode {
            case .year:
                VStack(spacing: 2.4) {
                    ForEach(0..<3, id: \.self) { _ in
                        HStack(spacing: 2.4) {
                            ForEach(0..<4, id: \.self) { _ in
                                Circle()
                                    .fill(Theme.primary)
                                    .frame(width: 2.4, height: 2.4)
                            }
                        }
                    }
                }
                .offset(y: 1)

            case .month:
                VStack(spacing: 2.2) {
                    Rectangle()
                        .fill(Theme.primary)
                        .frame(width: 18, height: 1.2)
                    ForEach(0..<2, id: \.self) { _ in
                        Rectangle()
                            .fill(Theme.primary.opacity(0.8))
                            .frame(width: 15, height: 1)
                    }
                }
                .offset(y: 1)

            case .week:
                VStack(spacing: 3) {
                    Rectangle()
                        .fill(Theme.primary)
                        .frame(width: 18, height: 1.2)
                    Rectangle()
                        .fill(Theme.primary)
                        .frame(width: 18, height: 3.4)
                        .clipShape(Capsule())
                }
                .offset(y: 1)

            case .day:
                Text("\(today)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.primary)
                    .offset(y: 2)
            }
        }
        .scaleEffect(isSelected ? 1.02 : 1)
    }
}
