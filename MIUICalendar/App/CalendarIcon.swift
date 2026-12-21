import UIKit
import Observation

@MainActor
protocol IconApplication: AnyObject {
    var supportsAlternateIcons: Bool { get }
    var applicationState: UIApplication.State { get }
    var alternateIconName: String? { get }
    func applyIcon(_ name: String?) async throws
}

extension UIApplication: IconApplication {
    func applyIcon(_ name: String?) async throws {
        try await setAlternateIconName(name)
    }
}

@MainActor
@Observable
final class CalendarIcon {
    private(set) var updating = false
    private(set) var failure: String?
    // SwiftUI initializes App state before UIApplicationMain creates the
    // singleton. Never read UIApplication.shared in this object's initializer.
    private let injectedApp: (any IconApplication)?
    @ObservationIgnored private var lastFailedName: String?

    init(app: (any IconApplication)? = nil) {
        self.injectedApp = app
    }

    private var application: any IconApplication {
        if let injectedApp { return injectedApp }
        return UIApplication.shared
    }

    static func name(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let day = calendar.component(.day, from: date)
        let weekday = calendar.component(.weekday, from: date)
        // 1.1 and 1.2 shared TodayDDWw. An upgrade can keep that key even when
        // SpringBoard still has the blue artwork for it. Use distinct asset names.
        return String(format: "CalendarDateV2D%02dW%d", day, weekday)
    }

    var available: Bool { application.supportsAlternateIcons }

    func update(enabled: Bool, manual: Bool = false, now: Date = Date()) {
        let app = application
        guard !updating, app.applicationState == .active else { return }
        let desired = enabled ? Self.name(for: now) : nil
        if manual { lastFailedName = nil }
        guard desired != app.alternateIconName else {
            lastFailedName = nil
            failure = nil
            return
        }
        let key = desired ?? "default"
        guard app.supportsAlternateIcons, lastFailedName != key else { return }
        updating = true
        failure = nil
        Task { @MainActor in
            defer { updating = false }
            do {
                try await app.applyIcon(desired)
                // A repackaged app can lose its alternate icons. Verify what
                // UIKit actually accepted, and never keep prompting in a loop.
                if app.alternateIconName != desired {
                    lastFailedName = key
                    failure = "系统未切换图标，请检查安装包是否保留备用图标，然后重试。"
                } else {
                    lastFailedName = nil
                }
            } catch {
                lastFailedName = key
                failure = "图标更新失败，\(error.localizedDescription)"
            }
        }
    }
}
