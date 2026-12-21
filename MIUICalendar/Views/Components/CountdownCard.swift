import Foundation
import SwiftUI

struct CountdownCard: View {
    @Environment(AppSettings.self) private var settings
    let items: [FestivalOccurrence]
    let reference: Date

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                row(items[index])
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private func row(_ item: FestivalOccurrence) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(item.name)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)

                Text("\(dateLabel(item)) | \(CalendarMath.weekdayChineseShort(item.date))")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
            }

            Spacer(minLength: 8)

            Text(dayText(item))
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(Theme.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }

    private func dateLabel(_ item: FestivalOccurrence) -> String {
        if settings.showLunar && (item.kind == .lunar || item.kind == .term) {
            let lunar = ChineseCalendar.lunarDate(for: item.date)
            return lunar.monthName + lunar.dayName
        }
        return CalendarMath.dateText(item.date)
    }

    private func dayText(_ item: FestivalOccurrence) -> String {
        let days = CalendarMath.daysBetween(reference, item.date)
        return days == 0 ? "今天" : "\(days)天"
    }
}
