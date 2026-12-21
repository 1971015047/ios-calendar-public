import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarIcon.self) private var icon
    @Environment(ReminderScheduler.self) private var scheduler

    private var notificationStatus: UNAuthorizationStatus { scheduler.status }
    @State private var exportDocument = ICSFileDocument()
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var showDeleteConfirmation = false
    @State private var showAbout = false
    @State private var alertMessage: String?

    private var icsType: UTType {
        UTType(filenameExtension: "ics") ?? .data
    }

    var body: some View {
        @Bindable var settings = settings

        Form {
            if let failure = store.loadFailure {
                Section("日程只读") {
                    Text(failure)
                    Button("重试读取") {
                        store.retryLoad()
                        alertMessage = store.loadFailure ?? "日程已恢复，可以正常编辑。"
                    }
                }
            }
            Section("显示") {
                Toggle("显示农历", isOn: $settings.showLunar)
                Toggle("显示节日与节气", isOn: $settings.showFestivals)
                Toggle("显示休 / 班标记", isOn: $settings.showHolidayBadges)
                Toggle("显示周数", isOn: $settings.showWeekNumbers)
            }

            Section {
                Toggle("在小组件显示个人日程", isOn: $settings.widgetEvents)
                    .disabled(WidgetSnapshot.file == nil || store.loadFailure != nil)
            } header: {
                Text("桌面小组件")
            } footer: {
                if WidgetSnapshot.file == nil {
                    Text("当前签名未启用共享容器。日期、月历、台历和节日倒数可独立使用。个人日程需要为主应用和扩展配置同一个 App Group。")
                } else {
                    Text("长按主屏幕添加“日历”小组件。开启后，可见分类的日程标题与时间会显示在桌面。倒数日优先显示最近的生日或纪念日。备注和地点不共享。")
                }
            }

            Section {
                Toggle("打开时更新日期图标", isOn: $settings.updateIcon)
                    .disabled(!icon.available || icon.updating)
                if let failure = icon.failure {
                    Text(failure).foregroundStyle(Theme.red)
                    Button("重试") { icon.update(enabled: settings.updateIcon, manual: true) }
                }
            } header: {
                Text("App 图标")
            } footer: {
                Text(icon.available
                    ? "进入日历时更新星期和日期，跨天未打开时可能保留昨天的日期。iOS 可能提示更换图标。若升级后仍看到旧图标，请先关闭此开关，等默认图标生效后再开启。图标深浅由主屏幕外观控制。"
                    : "当前设备或安装包不支持切换图标。可在桌面添加“日期”小组件。")
            }

            Section("时间与提醒") {
                Toggle("24 小时制", isOn: $settings.use24Hour)

                Picker("默认提醒", selection: $settings.defaultReminderMinutes) {
                    Text("无").tag(-1)
                    Text("准时").tag(0)
                    Text("提前 5 分钟").tag(5)
                    Text("提前 10 分钟").tag(10)
                    Text("提前 30 分钟").tag(30)
                    Text("提前 1 小时").tag(60)
                    Text("提前 1 天").tag(1_440)
                }

                if #available(iOS 26.0, *) {
                    ReminderModePicker(title: "新日程提醒方式", mode: $settings.defaultReminderMode)
                }
            }

            Section {
                LabeledContent("通知权限", value: notificationStatusText)
                if let warning = scheduler.notificationWarning {
                    Text(warning).font(.footnote).foregroundStyle(Theme.red)
                }
                if notificationStatus == .denied || scheduler.notificationWarning != nil {
                    Button("前往系统设置调整通知") { openSettings() }
                } else if !scheduler.canNotify {
                    Button("开启通知提醒") { enable(.notification) }
                }
                if scheduler.canNotify {
                    Button("10 秒后发送测试通知") {
                        Task {
                            do {
                                try await scheduler.testNotification()
                                alertMessage = "请关闭这条提示，10 秒后检查通知横幅和声音。"
                            } catch { alertMessage = error.localizedDescription }
                        }
                    }
                }
                if #available(iOS 26.0, *) {
                    LabeledContent("闹钟权限", value: scheduler.alarmAccess.rawValue)
                    if scheduler.alarmAccess == .denied {
                        Button("前往系统设置开启闹钟") { openSettings() }
                    } else if scheduler.alarmAccess == .notDetermined {
                        Button("开启闹钟提醒") { enable(.alarm) }
                    }
                }
                LabeledContent("系统待提醒", value: queueSummary)
                Button("重新安排提醒") {
                    Task {
                        await scheduler.reschedule(store: store, settings: settings)
                        alertMessage = scheduler.lastError ?? queueSummary
                    }
                }
                .disabled(store.loadFailure != nil)
                if let warning = scheduler.lastError {
                    Text(warning).font(.footnote).foregroundStyle(Theme.red)
                }
            } header: {
                Text("提醒检查")
            } footer: {
                Text("已有日程沿用原提醒方式。每种方式按时间先后最多安排 60 次，实际以系统接收为准。打开日历时补充后续提醒。全天日程以上午 9 点为准。")
                if #unavailable(iOS 26.0) { Text("系统闹钟需要 iOS 26 或更高版本。") }
            }

            Section {
                ForEach(store.categories) { category in
                    Button {
                        guard store.toggleVisibility(id: category.id) else {
                            alertMessage = store.lastError
                            return
                        }
                        Haptics.selection(enabled: settings.hapticsEnabled)
                    } label: {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color(hex: category.colorHex))
                                .frame(width: 9, height: 9)
                            Text(category.name)
                                .foregroundStyle(Theme.primary)
                            Spacer()
                            Image(systemName: category.isVisible ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(category.isVisible ? Theme.accent : Theme.tertiary)
                        }
                    }
                }
            } header: {
                Text("日历分类")
            } footer: {
                Text("关闭分类会隐藏该分类的日程并暂停提醒，重新开启后恢复。")
            }
            .disabled(store.loadFailure != nil)

            Section {
                Button("导出为 ICS 文件") {
                    exportICS()
                }
                Button("导入 ICS 文件") {
                    showImporter = true
                }
                Button("清空所有日程", role: .destructive) {
                    showDeleteConfirmation = true
                }
            } header: {
                Text("数据")
            } footer: {
                Text("共 \(store.events.count) 条日程。导入会跳过重复的 UID。")
            }
            .disabled(store.loadFailure != nil)

            Section("关于") {
                Button("关于日历") {
                    showAbout = true
                }
                HStack {
                    Text("版本")
                    Spacer()
                    Text(appVersion)
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .task {
            await scheduler.refreshAuthorization()
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: icsType,
            defaultFilename: "MIUICalendar"
        ) { result in
            switch result {
            case .success:
                alertMessage = "ICS 文件已导出。"
            case .failure(let error):
                alertMessage = "导出失败：\(error.localizedDescription)"
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.plainText, icsType]
        ) { result in
            handleImport(result)
        }
        .confirmationDialog(
            "清空所有日程？",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("清空", role: .destructive) {
                alertMessage = store.deleteAll() ? "所有本地日程已清空。" : store.lastError
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作不可撤销，设置与自定义图片不会被删除。")
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
        }
        .alert(
            "提示",
            isPresented: Binding(
                get: { alertMessage != nil },
                set: { value in
                    if !value { alertMessage = nil }
                }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private var notificationStatusText: String {
        switch notificationStatus {
        case .authorized, .provisional, .ephemeral:
            return "已开启"
        case .denied:
            return "已拒绝"
        case .notDetermined:
            return "未设置"
        @unknown default:
            return "未知"
        }
    }

    private var queueSummary: String {
        if #available(iOS 26.0, *) {
            return "通知 \(scheduler.notifications.count) · 闹钟 \(scheduler.alarms.count)"
        }
        return "通知 \(scheduler.notifications.count)"
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    private func enable(_ mode: ReminderMode) {
        Task {
            await scheduler.requestAccess(for: mode)
            await scheduler.reschedule(store: store, settings: settings)
            if mode.usesNotification && !scheduler.canNotify {
                alertMessage = "未获得通知权限，可在系统设置中开启。"
            } else if mode.usesAlarm && scheduler.alarmAccess != .authorized {
                alertMessage = "未获得闹钟权限，可在系统设置中开启。"
            }
        }
    }

    private func exportICS() {
        exportDocument = ICSFileDocument(
            text: ICS.export(events: store.events, categories: store.categories)
        )
        showExporter = true
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let data = try Data(contentsOf: url)
                guard let text = String(data: data, encoding: .utf8) else {
                    alertMessage = "无法读取 ICS 文件编码。"
                    return
                }
                guard let imported = store.importEvents(ICS.parse(text)) else {
                    alertMessage = store.lastError
                    return
                }
                alertMessage = imported == 0
                    ? "没有新的日程可导入。"
                    : "已导入 \(imported) 条日程。"
            } catch {
                alertMessage = "导入失败：\(error.localizedDescription)"
            }

        case .failure(let error):
            alertMessage = "导入失败：\(error.localizedDescription)"
        }
    }
}
