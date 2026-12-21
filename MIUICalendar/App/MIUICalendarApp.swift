import SwiftUI
import UserNotifications

final class CalendarNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = CalendarNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        #if DEBUG && targetEnvironment(simulator)
        if notification.request.identifier == "calendar.test",
           ProcessInfo.processInfo.environment["CALENDAR_REMINDER_PROBE"] == "1" {
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("reminder-foreground.txt")
            try? "calendar.test willPresent".write(to: path, atomically: true, encoding: .utf8)
        }
        #endif
        return [.banner, .list, .sound]
    }
}

@main
struct MIUICalendarApp: App {
    init() {
        // UNUserNotificationCenter holds its delegate weakly.
        UNUserNotificationCenter.current().delegate = CalendarNotificationDelegate.shared
    }

    @State private var settings = AppSettings()
    @State private var store = EventStore()
    @State private var model = CalendarViewModel()
    @State private var router = AppRouter()
    @State private var scheduler = ReminderScheduler()
    @State private var heroImages = HeroImageStore()
    @State private var icon = CalendarIcon()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(store)
                .environment(model)
                .environment(router)
                .environment(scheduler)
                .environment(heroImages)
                .environment(icon)
                .tint(Theme.accent)
        }
    }
}
