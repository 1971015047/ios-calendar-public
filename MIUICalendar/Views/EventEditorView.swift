import Foundation
import SwiftUI
import UIKit

struct EventEditorView: View {
    let context: EventEditorContext

    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(ReminderScheduler.self) private var scheduler
    @Environment(\.dismiss) private var dismiss

    @State private var draft: CalendarEvent
    @State private var showDeleteConfirmation = false
    @State private var showSaveError = false
    @State private var didApplyDefaults = false
    @State private var saving = false
    @State private var reminderWarning: String?

    init(context: EventEditorContext) {
        self.context = context
        let initial = context.event ?? CalendarEvent.new(on: context.date)
        _draft = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("标题", text: $draft.title)
                        .font(.system(size: 18, weight: .medium))

                    Toggle("全天", isOn: $draft.isAllDay)
                }

                Section {
                    DatePicker(
                        "开始",
                        selection: $draft.start,
                        displayedComponents: datePickerComponents
                    )

                    DatePicker(
                        "结束",
                        selection: $draft.end,
                        displayedComponents: datePickerComponents
                    )

                    Picker("重复", selection: $draft.repeatRule) {
                        ForEach(RepeatRule.allCases) { rule in
                            Text(rule.displayName).tag(rule)
                        }
                    }
                } footer: {
                    if !isValid {
                        Text("结束时间需晚于开始时间")
                            .foregroundStyle(Theme.red)
                    }
                }

                Section {
                    Picker("日历", selection: $draft.categoryID) {
                        ForEach(store.categories) { category in
                            Text(category.name).tag(category.id)
                        }
                    }

                    Picker("提醒", selection: reminderBinding) {
                        Text("无").tag(-1)
                        Text("准时").tag(0)
                        Text("提前 5 分钟").tag(5)
                        Text("提前 10 分钟").tag(10)
                        Text("提前 30 分钟").tag(30)
                        Text("提前 1 小时").tag(60)
                        Text("提前 1 天").tag(1_440)
                    }
                    if draft.reminderMinutes != nil {
                        if #available(iOS 26.0, *) {
                            ReminderModePicker(title: "提醒方式", mode: $draft.reminderMode)
                        }
                    }
                } footer: {
                    if draft.reminderMinutes != nil {
                        reminderPreview
                    }
                }

                Section {
                    TextField("地点", text: $draft.location)

                    TextField("备注", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...7)
                }

                if context.event != nil {
                    Section {
                        Button("删除日程", role: .destructive) {
                            showDeleteConfirmation = true
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .disabled(saving)
            .navigationTitle(context.event == nil ? "新建日程" : "编辑日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("取消")
                        .disabled(saving)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        guard !saving else { return }
                        saving = true
                        Task { await save() }
                    } label: {
                        if saving { ProgressView() } else { Image(systemName: "checkmark") }
                    }
                    .accessibilityLabel("保存")
                    .fontWeight(.semibold)
                    .disabled(!canSave || saving)
                }
            }
            .interactiveDismissDisabled(saving)
            .onAppear {
                guard context.event == nil, !didApplyDefaults else { return }
                didApplyDefaults = true
                draft.reminderMinutes = settings.defaultReminderMinutes >= 0
                    ? settings.defaultReminderMinutes
                    : nil
                draft.reminderMode = settings.defaultReminderMode
                draft.adjustNewStart(now: Date())
            }
            .onChange(of: draft.start) { old, new in
                if !draft.isAllDay, draft.end <= new {
                    draft.end = new.addingTimeInterval(max(60, draft.end.timeIntervalSince(old)))
                }
            }
            .onChange(of: draft.isAllDay) { _, isAllDay in
                applyAllDay(isAllDay)
            }
            .alert("未能保存更改", isPresented: $showSaveError) {
                Button("好", role: .cancel) {}
            } message: {
                Text(store.lastError ?? "请重试。")
            }
            .alert("日程已保存，请检查提醒", isPresented: Binding(
                get: { reminderWarning != nil }, set: { if !$0 { reminderWarning = nil } }
            )) {
                if (draft.reminderMode.usesNotification && (!scheduler.canNotify || scheduler.notificationWarning != nil))
                    || (draft.reminderMode.usesAlarm && scheduler.alarmAccess == .denied) {
                    Button("前往系统设置") {
                        dismiss()
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
                Button("知道了", role: .cancel) { dismiss() }
            } message: { Text(reminderWarning ?? "") }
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
        .presentationCornerRadius(34)
        .presentationDragIndicator(.hidden)
    }

    private var reminderBinding: Binding<Int> {
        Binding(
            get: { draft.reminderMinutes ?? -1 },
            set: { draft.reminderMinutes = $0 >= 0 ? $0 : nil }
        )
    }

    @ViewBuilder
    private var reminderPreview: some View {
        if !store.category(id: draft.categoryID).isVisible {
            Text("该分类已关闭，提醒暂停。").foregroundStyle(Theme.red)
        } else if let next = ReminderScheduler.plan(events: [draft], now: Date()).first {
            Text("下次提醒  \(CalendarMath.fullDateText(next.trigger)) \(CalendarMath.timeText(next.trigger, use24Hour: settings.use24Hour))")
        } else {
            Text("提醒时间已过，请调整开始时间或提前量。").foregroundStyle(Theme.red)
        }
        if draft.isAllDay { Text("全天日程以当天上午 9 点为准。") }
        if draft.reminderMode.usesAlarm {
            Text("系统闹钟在静音或专注模式下也会响铃。")
        }
    }

    private var datePickerComponents: DatePickerComponents {
        draft.isAllDay ? .date : [.date, .hourAndMinute]
    }

    private var canSave: Bool {
        !draft.trimmedTitle.isEmpty && isValid
    }

    private var isValid: Bool {
        if draft.isAllDay {
            return CalendarMath.startOfDay(draft.end) >= CalendarMath.startOfDay(draft.start)
        }
        return draft.end > draft.start
    }

    private func applyAllDay(_ isAllDay: Bool) {
        if isAllDay {
            let startDay = CalendarMath.startOfDay(draft.start)
            let endDay = CalendarMath.startOfDay(draft.end)
            let days = max(1, CalendarMath.daysBetween(startDay, endDay))
            draft.start = startDay
            draft.end = CalendarMath.add(.day, value: days, to: startDay)
        } else {
            let day = CalendarMath.startOfDay(draft.start)
            let start = CalendarMath.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
                ?? draft.start
            draft.start = start
            draft.end = start.addingTimeInterval(3_600)
        }
    }

    private func save() async {
        var event = draft
        event.title = draft.trimmedTitle

        if event.isAllDay {
            let startDay = CalendarMath.startOfDay(event.start)
            let endDay = CalendarMath.startOfDay(event.end)
            let days = max(1, CalendarMath.daysBetween(startDay, endDay))
            event.start = startDay
            event.end = CalendarMath.add(.day, value: days, to: startDay)
        } else if event.end <= event.start {
            event.end = event.start.addingTimeInterval(3_600)
        }

        let saved = context.event == nil ? store.add(event) : store.update(event)
        guard saved else {
            saving = false
            showSaveError = true
            return
        }
        let visible = store.category(id: event.categoryID).isVisible
        if visible, !ReminderScheduler.plan(events: [event], now: Date()).isEmpty {
            await scheduler.requestAccess(for: event.reminderMode)
        }
        await scheduler.reschedule(store: store, settings: settings)
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.environment["CALENDAR_REMINDER_PROBE"] == "1" {
            await scheduler.recordSimulatorResult(event: event)
        }
        #endif
        if let warning = scheduler.warning(for: event, visible: visible) {
            reminderWarning = warning
            return
        }
        Haptics.success(enabled: settings.hapticsEnabled)
        dismiss()
    }

    private func deleteEvent() {
        guard let event = context.event else { return }
        guard store.delete(id: event.id) else {
            showSaveError = true
            return
        }
        Haptics.impact(.medium, enabled: settings.hapticsEnabled)
        dismiss()
    }
}

struct ReminderModePicker: View {
    let title: String
    @Binding var mode: ReminderMode

    var body: some View {
        Picker(title, selection: $mode) {
            ForEach(ReminderMode.allCases, id: \.self) { choice in
                Text(choice.label).tag(choice)
            }
        }
    }
}
