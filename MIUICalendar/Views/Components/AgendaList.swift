import Foundation
import SwiftUI

struct AgendaList: View {
    let occurrences: [EventOccurrence]
    let onSelect: (CalendarEvent) -> Void
    let onAdd: () -> Void

    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("日程")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                Spacer()
                Button(action: onAdd) {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(Theme.accent)
                }
                .accessibilityLabel("新建日程")
            }
            .padding(.horizontal, 4)

            if occurrences.isEmpty {
                Button(action: onAdd) {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar.badge.plus")
                            .font(.system(size: 18))
                            .foregroundStyle(Theme.accent)
                        Text("当天没有安排，添加一条日程")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.secondary)
                        Spacer()
                    }
                    .padding(16)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 0) {
                    ForEach(occurrences.indices, id: \.self) { index in
                        row(occurrences[index])
                        if index < occurrences.count - 1 {
                            Divider()
                                .overlay(Theme.separator)
                                .padding(.leading, 30)
                        }
                    }
                }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            }
        }
    }

    private func row(_ occurrence: EventOccurrence) -> some View {
        let category = store.category(id: occurrence.event.categoryID)
        return Button {
            onSelect(occurrence.event)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color(hex: category.colorHex))
                    .frame(width: 3.5, height: 36)

                VStack(alignment: .leading, spacing: 4) {
                    Text(timeText(occurrence))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                        .monospacedDigit()

                    Text(occurrence.event.trimmedTitle.isEmpty ? "未命名日程" : occurrence.event.trimmedTitle)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.primary)
                        .lineLimit(1)

                    if !occurrence.event.location.isEmpty {
                        Text(occurrence.event.location)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if occurrence.event.reminderMinutes != nil {
                    Image(systemName: occurrence.event.reminderMode.usesAlarm ? "alarm" : "bell")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.tertiary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func timeText(_ occurrence: EventOccurrence) -> String {
        if occurrence.event.isAllDay { return "全天" }
        let start = CalendarMath.timeText(occurrence.start, use24Hour: settings.use24Hour)
        if CalendarMath.isSameDay(occurrence.start, occurrence.end) {
            let end = CalendarMath.timeText(occurrence.end, use24Hour: settings.use24Hour)
            return "\(start) – \(end)"
        }
        let end = CalendarMath.timeText(occurrence.end, use24Hour: settings.use24Hour)
        return "\(CalendarMath.dateText(occurrence.start)) \(start) – \(CalendarMath.dateText(occurrence.end)) \(end)"
    }
}
