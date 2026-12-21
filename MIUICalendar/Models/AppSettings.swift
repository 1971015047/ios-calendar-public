import Foundation
import Observation

@MainActor
@Observable
final class AppSettings {
    @ObservationIgnored private let defaults: UserDefaults

    var showLunar: Bool {
        didSet { defaults.set(showLunar, forKey: Keys.showLunar) }
    }

    var showFestivals: Bool {
        didSet { defaults.set(showFestivals, forKey: Keys.showFestivals) }
    }

    var showHolidayBadges: Bool {
        didSet { defaults.set(showHolidayBadges, forKey: Keys.showHolidayBadges) }
    }

    var use24Hour: Bool {
        didSet { defaults.set(use24Hour, forKey: Keys.use24Hour) }
    }

    var showWeekNumbers: Bool {
        didSet { defaults.set(showWeekNumbers, forKey: Keys.showWeekNumbers) }
    }

    var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Keys.hapticsEnabled) }
    }

    var widgetEvents: Bool {
        didSet { defaults.set(widgetEvents, forKey: Keys.widgetEvents) }
    }

    var updateIcon: Bool {
        didSet { defaults.set(updateIcon, forKey: Keys.updateIcon) }
    }

    /// -1 means no reminder, 0 means at start time, otherwise minutes before.
    var defaultReminderMinutes: Int {
        didSet { defaults.set(defaultReminderMinutes, forKey: Keys.defaultReminderMinutes) }
    }

    var defaultReminderMode: ReminderMode {
        didSet { defaults.set(defaultReminderMode.rawValue, forKey: Keys.defaultReminderMode) }
    }

    private enum Keys {
        static let showLunar = "settings.showLunar"
        static let showFestivals = "settings.showFestivals"
        static let showHolidayBadges = "settings.showHolidayBadges"
        static let use24Hour = "settings.use24Hour"
        static let showWeekNumbers = "settings.showWeekNumbers"
        static let hapticsEnabled = "settings.hapticsEnabled"
        static let widgetEvents = "settings.widgetEvents"
        static let updateIcon = "settings.updateIcon"
        static let defaultReminderMinutes = "settings.defaultReminderMinutes"
        static let defaultReminderMode = "settings.defaultReminderMode"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        showLunar = defaults.object(forKey: Keys.showLunar) as? Bool ?? true
        showFestivals = defaults.object(forKey: Keys.showFestivals) as? Bool ?? true
        showHolidayBadges = defaults.object(forKey: Keys.showHolidayBadges) as? Bool ?? true
        use24Hour = defaults.object(forKey: Keys.use24Hour) as? Bool ?? true
        showWeekNumbers = defaults.object(forKey: Keys.showWeekNumbers) as? Bool ?? true
        hapticsEnabled = defaults.object(forKey: Keys.hapticsEnabled) as? Bool ?? true
        widgetEvents = defaults.bool(forKey: Keys.widgetEvents)
        updateIcon = defaults.bool(forKey: Keys.updateIcon)
        defaultReminderMinutes = defaults.object(forKey: Keys.defaultReminderMinutes) as? Int ?? 10
        if #available(iOS 26.0, *) {
            defaultReminderMode = defaults.string(forKey: Keys.defaultReminderMode)
                .flatMap(ReminderMode.init(rawValue:)) ?? .notification
        } else {
            defaultReminderMode = .notification
        }
    }

    static func reminderLabel(for minutes: Int) -> String {
        switch minutes {
        case -1: return "无"
        case 0: return "准时"
        case 5: return "提前 5 分钟"
        case 10: return "提前 10 分钟"
        case 30: return "提前 30 分钟"
        case 60: return "提前 1 小时"
        case 1_440: return "提前 1 天"
        default: return "提前 \(minutes) 分钟"
        }
    }
}
