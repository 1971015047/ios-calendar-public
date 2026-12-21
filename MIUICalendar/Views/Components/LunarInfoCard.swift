import Foundation
import SwiftUI

struct LunarInfoCard: View {
    @Environment(AppSettings.self) private var settings
    let cell: DayCell

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(cell.lunar.monthName + cell.lunar.dayName)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if settings.showFestivals, let term = cell.solarTerm {
                    Text(term)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.accent.opacity(0.1), in: Capsule())
                }

                Spacer(minLength: 0)
            }

            Text("\(cell.ganzhiYear)\(ChineseCalendar.zodiac(for: cell.lunar.year))年 \(cell.ganzhiMonth)月 \(cell.ganzhiDay)日")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
