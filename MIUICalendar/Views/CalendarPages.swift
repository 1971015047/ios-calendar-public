import SwiftUI

#if DEBUG && targetEnvironment(simulator)
import QuartzCore

@MainActor
final class YearFrameProbe: NSObject {
    private var samples: [Double] = []
    private var prefix = ""

    func begin(source: String) {
        prefix = source == "solo" ? "solo-" : ""
        samples = [CACurrentMediaTime()]
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        samples.append(now)
        guard now - samples[0] >= 0.55 else { return }
        link.invalidate()
        let gaps = zip(samples, samples.dropFirst()).map { ($1 - $0) * 1000 }
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)month-to-year-\(UUID().uuidString).json")
        try? JSONEncoder().encode(gaps).write(to: file, options: .atomic)
    }
}
#endif

/// Keep the year grid warm behind the month. The other pages live only through
/// their transition. A hidden grid must neither intercept touches nor VoiceOver.
struct CalendarPages: View {
    @Environment(CalendarViewModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var active: CalendarMode?
    @State private var outgoing: CalendarMode?
    @State private var retainedMonthYear: Int?

    var body: some View {
        let front = active ?? model.mode
        ZStack {
            ForEach(CalendarMode.allCases) { page in
                if page == model.mode || page == front || page == outgoing ||
                    (page == .year && model.mode == .month) ||
                    (page == .month && model.mode == .year && retainedMonthYear == model.displayedYear) {
                    content(page, front: front)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .opacity(page == front ? 1 : 0)
                        .allowsHitTesting(page == model.mode)
                        .accessibilityHidden(page != model.mode)
                        .transition(.identity)
                }
            }
        }
        .clipped()
        .task(id: model.mode) {
            let next = model.mode
            // Reuse the current month's grid on return. Never build another
            // year's agenda just to cache a hidden page when swiping years.
            retainedMonthYear = next == .year && active == .month ? model.displayedYear : nil
            guard let previous = active, previous != next, !reduceMotion else {
                active = next
                outgoing = nil
                return
            }
            outgoing = previous
            // Start with both layers in the hierarchy, so changing direction mid-flight
            // can animate from the currently rendered scale and clipping height.
            let duration = next == .year || previous == .year ? 0.34 : 0.32
            withAnimation(.smooth(duration: duration), completionCriteria: .removed) {
                active = next
            } completion: {
                if active == next, outgoing == previous { outgoing = nil }
            }
        }
    }

    @ViewBuilder
    private func content(_ page: CalendarMode, front: CalendarMode) -> some View {
        switch page {
        case .year:
            YearView(zoomed: !reduceMotion && front == .month)
        case .month:
            MonthView(foldToWeek: !reduceMotion && front == .week,
                      fromYear: !reduceMotion && front == .year)
        case .week:
            WeekView(fromMonth: !reduceMotion && front == .month)
        case .day:
            DayView()
                .offset(y: !reduceMotion && front != .day ? 32 : 0)
        }
    }
}

/// Distances are in points, independent of six-row months and display size.
struct CalendarFold {
    let rows: Int
    let selectedRow: Int
    let rowHeight: CGFloat

    init(month: MonthContext, dayKey: Int) {
        rows = month.visibleRows
        selectedRow = month.weeks.prefix(rows).firstIndex { week in
            week.contains { $0.dayKey == dayKey }
        } ?? 0
        rowHeight = rows == 6 ? 57 : 70
    }

    var travel: CGFloat { CGFloat(rows - 1) * rowHeight }

    func progress(compact: Bool, translation: CGFloat) -> CGFloat {
        let start: CGFloat = compact ? 1 : 0
        return min(1, max(0, start - translation / max(1, travel)))
    }

    func endState(compact: Bool, translation: CGFloat, projected: CGFloat) -> Bool {
        let distance = translation * 0.45 + projected * 0.55
        let threshold = min(64, travel * 0.30)
        return compact ? distance < threshold : distance < -threshold
    }

    func height(_ progress: CGFloat) -> CGFloat { rowHeight + travel * (1 - progress) }
    func offset(_ progress: CGFloat) -> CGFloat { -CGFloat(selectedRow) * rowHeight * progress }
}

enum CalendarScrub {
    static func index(at x: CGFloat, width: CGFloat) -> Int {
        let count = CalendarMode.allCases.count
        return min(count - 1, max(0, Int(x / max(1, width) * CGFloat(count))))
    }
}
