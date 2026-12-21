import AlarmKit
import CryptoKit
import Foundation
import SwiftUI

@available(iOS 26.0, *)
private struct EventAlarmMetadata: AlarmMetadata {}

@available(iOS 26.0, *)
@MainActor
enum CalendarAlarms {
    typealias Item = ReminderScheduler.PlannedReminder

    static var access: AlarmAccess {
        switch AlarmManager.shared.authorizationState {
        case .authorized: return .authorized
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .unavailable
        }
    }

    static func authorize() async {
        _ = try? await AlarmManager.shared.requestAuthorization()
    }

    // Stable across launches. A changed time or title replaces the old alarm.
    static func id(for item: Item) -> UUID {
        let bytes = Array(SHA256.hash(data: Data((item.identifier + "\n" + item.title).utf8)))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5],
                           (bytes[6] & 0x0F) | 0x80, bytes[7], (bytes[8] & 0x3F) | 0x80,
                           bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func configuration(_ item: Item) -> AlarmManager.AlarmConfiguration<EventAlarmMetadata> {
        let title: LocalizedStringResource = "\(item.title)"
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            let stop = AlarmButton(text: "停止", textColor: .white, systemImageName: "stop.circle")
            alert = AlarmPresentation.Alert(title: title, stopButton: stop)
        }
        let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                                         metadata: EventAlarmMetadata(), tintColor: Theme.accent)
        return .alarm(schedule: .fixed(item.trigger), attributes: attributes)
    }

    static func reconcile(_ items: [Item], interrupted: () -> Bool) async throws
        -> (confirmed: Set<String>, problem: String?) {
        let manager = AlarmManager.shared
        let existing = try manager.alarms
        let pending = Set(existing.map(\.id))
        let wanted = Set(items.map { id(for: $0) })
        var problem: String?
        // AlarmKit returns only this app's alarms. Never stop an active ring on foreground.
        for alarm in existing where alarm.state == .scheduled && !wanted.contains(alarm.id) {
            do { try manager.cancel(id: alarm.id) }
            catch { problem = "旧闹钟取消失败：\(error.localizedDescription)" }
        }
        for item in items {
            if interrupted() { return ([], nil) }
            let key = id(for: item)
            guard !pending.contains(key), item.trigger > Date() else { continue }
            do {
                _ = try await manager.schedule(id: key, configuration: configuration(item))
            } catch {
                problem = "部分闹钟未能安排：\(error.localizedDescription)"
                if let failure = error as? AlarmManager.AlarmError, case .maximumLimitReached = failure { break }
            }
        }
        let actual = Set(try manager.alarms.map(\.id))
        let confirmed = Set(items.filter { actual.contains(id(for: $0)) }.map(\.identifier))
        if confirmed.count < items.count && problem == nil {
            problem = "部分闹钟未出现在系统队列中，请重新安排。"
        }
        return (confirmed, problem)
    }
}
