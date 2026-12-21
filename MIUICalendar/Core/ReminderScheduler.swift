import Foundation
import Observation
import UserNotifications

enum AlarmAccess: String {
    case unavailable = "需 iOS 26"
    case notDetermined = "未设置"
    case denied = "已拒绝"
    case authorized = "已开启"
}

@MainActor
@Observable
final class ReminderScheduler {
    private(set) var status: UNAuthorizationStatus = .notDetermined
    private(set) var alarmAccess: AlarmAccess = .unavailable
    private(set) var notificationWarning: String?
    private(set) var lastError: String?
    private(set) var notifications = Set<String>()
    private(set) var alarms = Set<String>()

    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var needsRefresh = false

    var canNotify: Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    func refreshAuthorization() async {
        let settings = await center.notificationSettings()
        status = settings.authorizationStatus
        if status == .provisional {
            notificationWarning = "通知为静默投递，请在系统设置中允许横幅和声音。"
        } else if canNotify && (settings.alertSetting == .disabled || settings.alertStyle == .none) {
            notificationWarning = "通知横幅已关闭，请在系统设置中开启横幅。"
        } else if canNotify && settings.soundSetting == .disabled {
            notificationWarning = "通知声音已关闭，可在系统设置中开启。"
        } else {
            notificationWarning = nil
        }
        if #available(iOS 26.0, *) { alarmAccess = CalendarAlarms.access }
    }

    // Only call from an explicit user action. Restoring old events must not prompt.
    func requestAccess(for mode: ReminderMode) async {
        await refreshAuthorization()
        if mode.usesNotification && (status == .notDetermined || status == .provisional) {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        if #available(iOS 26.0, *), mode.usesAlarm, alarmAccess == .notDetermined {
            await CalendarAlarms.authorize()
        }
        await refreshAuthorization()
    }

    func testNotification() async throws {
        let content = UNMutableNotificationContent()
        content.title = "日历提醒测试"
        content.body = "通知已送达。"
        content.sound = .default
        try await center.add(UNNotificationRequest(identifier: "calendar.test", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)))
    }

    #if DEBUG && targetEnvironment(simulator)
    func recordSimulatorResult(event: CalendarEvent) async {
        let id = Self.plan(events: [event], now: Date()).first?.identifier ?? ""
        var report = [
            "mode": event.reminderMode.rawValue,
            "notificationsAllowed": String(canNotify),
            "alarmsAllowed": String(alarmAccess == .authorized),
            "notificationPending": String(notifications.contains(id)),
            "alarmPending": String(alarms.contains(id)),
            "error": lastError ?? "",
            "warning": notificationWarning ?? ""
        ]
        if canNotify {
            do { try await testNotification() }
            catch { report["testError"] = error.localizedDescription }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("reminder-probe.json")
        try? JSONEncoder().encode(report).write(to: url, options: .atomic)
    }
    #endif

    // Coalesce overlapping foreground, authorization and store changes.
    func reschedule(store: EventStore, settings: AppSettings) async {
        needsRefresh = true
        if let worker {
            await worker.value
            return
        }
        let task = Task { @MainActor in
            while self.needsRefresh {
                self.needsRefresh = false
                await self.applyReminders(store: store, settings: settings)
            }
            self.worker = nil
        }
        worker = task
        await task.value
    }

    private func applyReminders(store: EventStore, settings: AppSettings) async {
        await refreshAuthorization()
        guard let events = store.reminderEvents else {
            lastError = store.loadFailure
            return
        }
        lastError = nil
        let now = Date()
        let planned = Self.channels(events: events, now: now)
        let notices = canNotify ? planned.notifications : []
        let existing = await center.pendingNotificationRequests()
        guard !needsRefresh else { return }
        let wanted = Set(notices.map(\.identifier))
        let stale = existing.map(\.identifier).filter { $0.hasPrefix("event.") && !wanted.contains($0) }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }
        var errors: [String] = []
        if !canNotify && !planned.notifications.isEmpty { errors.append("通知未授权。") }
        for item in notices {
            guard !needsRefresh else { return }
            let request = Self.notification(for: item, use24Hour: settings.use24Hour)
            if let old = existing.first(where: { $0.identifier == item.identifier }),
               old.content.title == request.content.title, old.content.body == request.content.body,
               old.content.sound != nil { continue }
            do {
                try await center.add(request)
            } catch {
                if errors.isEmpty { errors.append("通知安排失败：\(error.localizedDescription)") }
            }
        }
        let pending = await center.pendingNotificationRequests()
        guard !needsRefresh else { return }
        notifications = Set(pending.map(\.identifier)).intersection(wanted)
        if notifications.count < wanted.count && errors.isEmpty {
            errors.append("部分通知未出现在系统队列中，请重新安排。")
        }

        if #available(iOS 26.0, *), alarmAccess == .authorized {
            do {
                let result = try await CalendarAlarms.reconcile(planned.alarms, interrupted: { self.needsRefresh })
                guard !needsRefresh else { return }
                alarms = result.confirmed
                if let problem = result.problem { errors.append(problem) }
            } catch {
                alarms = []
                errors.append("无法核对闹钟：\(error.localizedDescription)")
            }
        } else {
            alarms = []
            if !planned.alarms.isEmpty {
                errors.append(alarmAccess == .unavailable ? "系统闹钟需要 iOS 26。" : "闹钟未授权。")
            }
        }
        if !needsRefresh { lastError = errors.isEmpty ? nil : errors.joined(separator: "\n") }
    }

    static func notification(for item: PlannedReminder, use24Hour: Bool) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let event = item.occurrence.event
        content.title = item.title
        let time = event.isAllDay ? "全天" : CalendarMath.timeText(item.occurrence.start, use24Hour: use24Hour)
        content.body = event.location.isEmpty ? time : "\(time) · \(event.location)"
        content.sound = .default
        content.userInfo = ["eventID": event.id.uuidString]
        let components = CalendarMath.calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second], from: item.trigger)
        return UNNotificationRequest(identifier: item.identifier, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }

    func warning(for event: CalendarEvent, visible: Bool, now: Date = Date()) -> String? {
        guard event.reminderMinutes != nil else { return nil }
        guard visible else { return "该日历分类已关闭，提醒暂停。请在日历设置中开启分类。" }
        guard let next = Self.plan(events: [event], now: now).first else {
            return "提醒时间已过。请调整开始时间或提前量。"
        }
        var reasons: [String] = []
        if event.reminderMode.usesNotification {
            if !canNotify { reasons.append("通知未授权，请在系统设置中允许通知。") }
            else if !notifications.contains(next.identifier) { reasons.append("下次通知尚未排入系统。") }
            else if let notificationWarning { reasons.append(notificationWarning) }
        }
        if event.reminderMode.usesAlarm {
            if alarmAccess == .unavailable { reasons.append("闹钟需要 iOS 26 或更高版本。") }
            else if alarmAccess != .authorized { reasons.append("闹钟未授权，请在系统设置中允许闹钟。") }
            else if !alarms.contains(next.identifier) { reasons.append("下次闹钟尚未排入系统。") }
        }
        return reasons.isEmpty ? nil : reasons.joined(separator: "\n")
    }

    struct PlannedReminder {
        let trigger: Date
        let occurrence: EventOccurrence

        var identifier: String {
            "event.\(occurrence.event.id.uuidString).\(Int(trigger.timeIntervalSince1970))"
        }

        var title: String {
            let title = occurrence.event.trimmedTitle
            return title.isEmpty ? "日历提醒" : title
        }
    }

    static func channels(events: [CalendarEvent], now: Date) -> (notifications: [PlannedReminder], alarms: [PlannedReminder]) {
        // Independent limits prevent a full notification queue from starving alarms.
        let all = upcoming(events: events, now: now)
        return (Array(all.lazy.filter { $0.occurrence.event.reminderMode.usesNotification }.prefix(60)),
                Array(all.lazy.filter { $0.occurrence.event.reminderMode.usesAlarm }.prefix(60)))
    }

    static func plan(events: [CalendarEvent], now: Date) -> [PlannedReminder] {
        Array(upcoming(events: events, now: now).prefix(60))
    }

    private static func upcoming(events: [CalendarEvent], now: Date) -> [PlannedReminder] {
        var pending: [PlannedReminder] = []
        let horizon = CalendarMath.add(.day, value: 60, to: now)
        for event in events {
            guard let reminder = event.reminderMinutes, reminder >= 0 else { continue }
            let offset = Double(reminder) * 60
            // Include the first future occurrence even for a distant birthday or one-off.
            let search = now.addingTimeInterval(offset)
            let start = CalendarMath.startOfDay(search)
            let first = max(event.start, search)
            let end = max(horizon.addingTimeInterval(offset),
                          CalendarMath.add(event.repeatRule.component, value: 2, to: first))
            for occurrence in event.occurrences(from: start, to: end) {
                let base = event.isAllDay
                    ? CalendarMath.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: occurrence.start) ?? occurrence.start
                    : occurrence.start
                let trigger = base.addingTimeInterval(-offset)
                guard trigger > now else { continue }
                pending.append(PlannedReminder(trigger: trigger, occurrence: occurrence))
                if trigger >= horizon { break }
            }
        }
        return pending.sorted {
            if $0.trigger != $1.trigger { return $0.trigger < $1.trigger }
            return $0.identifier < $1.identifier
        }
    }
}
