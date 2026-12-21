import Foundation
import SwiftUI

struct CalendarHeader: View {
    let title: String
    var subtitle: String? = nil
    var titleFont: Font = .system(size: 34, weight: .bold)

    init(
        title: String,
        subtitle: String? = nil,
        titleFont: Font = .system(size: 34, weight: .bold)
    ) {
        self.title = title
        self.subtitle = subtitle
        self.titleFont = titleFont
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(titleFont)
                    .foregroundStyle(Theme.primary)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                }
            }

            Spacer(minLength: 8)

            HeaderActionButtons()
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }
}
