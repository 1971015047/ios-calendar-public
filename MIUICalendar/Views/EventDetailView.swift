import Foundation
import SwiftUI
import UIKit

struct EventDetailView: View {
    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(ReminderScheduler.self) private var scheduler
    @Environment(\.dismiss) private var dismiss

    @State private var event: CalendarEvent
    @State private var showEditor = false
    @State private var showDeleteConfirmation = false
    @State private var showDeleteError = false

    init(event: CalendarEvent) {
        _event = State(initialValue: event)
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 14) {
                    headerCard
                    detailsCard
                    if let warning = scheduler.warning(for: event, visible: category.isVisible) {
                        Label(warning, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(Theme.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !event.notes.isEmpty {
                        notesCard
                    }
                    Color.clear.frame(height: 24)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .background(Theme.background)
            .navigationTitle("日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showEditor = true
                        } label: {
                            Label("编辑", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 18))
                    }
                }
            }
            .sheet(isPresented: $showEditor) {
                EventEditorView(context: EventEditorContext(event: event, date: event.start))
            }
            .onChange(of: showEditor) { _, isShowing in
                guard !isShowing else { return }
                if let updated = store.event(id: event.id) {
                    event = updated
                } else {
                    dismiss()
                }
            }
            .alert("未能删除日程", isPresented: $showDeleteError) {
                Button("好", role: .cancel) {}
            } message: {
                Text(store.lastError ?? "请重试。")
            }
            .confirmationDialog(
                "删除这条日程？",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) { deleteEvent() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后无法恢复。")
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var category: EventCategory {
        store.category(id: event.categoryID)
    }

    private var headerCard: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(Color(hex: category.colorHex))
                .frame(width: 4.5, height: 64)

            VStack(alignment: .leading, spacing: 7) {
                Text(event.trimmedTitle.isEmpty ? "未命名日程" : event.trimmedTitle)
                    .font(.system(size: 23, weight: .bold))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(3)

                Text(timeDescription)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)

                Text(category.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(hex: category.colorHex))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(hex: category.colorHex).opacity(0.11), in: Capsule())
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            detailRow(icon: "arrow.triangle.2.circlepath", title: "重复", value: event.repeatRule.displayName)
            divider
            detailRow(
                icon: "bell",
                title: "提醒",
                value: event.reminderMinutes.map { "\(event.reminderMode.label) · \(AppSettings.reminderLabel(for: $0))" } ?? "无"
            )
            if let next = ReminderScheduler.plan(events: [event], now: Date()).first, category.isVisible {
                divider
                detailRow(icon: "clock", title: "下次提醒",
                          value: "\(CalendarMath.fullDateText(next.trigger)) \(CalendarMath.timeText(next.trigger, use24Hour: settings.use24Hour))")
            }

            if !event.location.isEmpty {
                divider
                Button {
                    openMaps()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.secondary)
                            .frame(width: 22)
                        Text("地点")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.primary)
                        Spacer()
                        Text(event.location)
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.accent)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.tertiary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("备注")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.secondary)
            Text(event.notes)
                .font(.system(size: 15))
                .foregroundStyle(Theme.primary)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    private var divider: some View {
        Divider()
            .overlay(Theme.separator)
            .padding(.leading, 48)
    }

    private func detailRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondary)
                .frame(width: 22)
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(Theme.primary)
            Spacer()
            Text(value)
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private var timeDescription: String {
        if event.isAllDay {
            let start = CalendarMath.fullDateText(event.start)
            let lastMoment = event.end.addingTimeInterval(-1)
            if CalendarMath.isSameDay(event.start, lastMoment) {
                return "\(start) · 全天"
            }
            return "\(start) – \(CalendarMath.fullDateText(lastMoment)) · 全天"
        }

        let day = CalendarMath.fullDateText(event.start)
        let start = CalendarMath.timeText(event.start, use24Hour: settings.use24Hour)
        if CalendarMath.isSameDay(event.start, event.end) {
            let end = CalendarMath.timeText(event.end, use24Hour: settings.use24Hour)
            return "\(day) \(start) – \(end)"
        }
        let endDay = CalendarMath.fullDateText(event.end)
        let end = CalendarMath.timeText(event.end, use24Hour: settings.use24Hour)
        return "\(day) \(start) – \(endDay) \(end)"
    }

    private func openMaps() {
        let query = event.location.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        guard let url = URL(string: "http://maps.apple.com/?q=\(query)") else { return }
        UIApplication.shared.open(url)
    }

    private func deleteEvent() {
        guard store.delete(id: event.id) else {
            showDeleteError = true
            return
        }
        Haptics.impact(.medium, enabled: settings.hapticsEnabled)
        dismiss()
    }
}
