import Foundation
import SwiftUI
import WidgetKit

struct RootView: View {
    @Environment(CalendarViewModel.self) private var model
    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(CalendarIcon.self) private var icon
    @Environment(AppRouter.self) private var router
    @Environment(ReminderScheduler.self) private var scheduler
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showLoadFailure = false

    var body: some View {
        @Bindable var router = router

        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.background.ignoresSafeArea()
                CalendarPages()

                VStack(spacing: 8) {
                    if model.mode != .year && !CalendarMath.isSameDay(model.today, model.selection) {
                        Button {
                            Haptics.selection(enabled: settings.hapticsEnabled)
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.28)) {
                                model.goToToday()
                            }
                        } label: {
                            Text("今")
                                .font(.system(size: 20, weight: .medium))
                                .frame(width: 76, height: 42)
                                .foregroundStyle(.white)
                                .background(Theme.accent, in: Capsule())
                                .shadow(color: Theme.accent.opacity(0.24), radius: 8, y: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("回到今天")
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.7).combined(with: .opacity))
                    }
                    CalendarTabBar(selection: model.mode) { model.setMode($0) }
                }
                .animation(reduceMotion ? nil : .smooth(duration: 0.26), value: model.mode)
                .zIndex(2)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $router.showSettings) {
                SettingsView()
            }
        }
        .sheet(item: $router.editorContext) { context in
            EventEditorView(context: context)
        }
        .sheet(item: $router.detailEvent) { event in
            EventDetailView(event: event)
        }
        .sheet(isPresented: $router.showSearch) {
            SearchView()
        }
        .sheet(isPresented: $router.showAbout) {
            AboutView()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active {
                model.refreshToday()
                icon.update(enabled: settings.updateIcon)
                refreshReminders()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            icon.update(enabled: settings.updateIcon)
        }
        .onChange(of: settings.updateIcon) { _, value in
            icon.update(enabled: value, manual: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            model.refreshToday()
            icon.update(enabled: settings.updateIcon)
            refreshReminders()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            model.refreshToday()
            icon.update(enabled: settings.updateIcon)
            refreshReminders()
        }
        .onChange(of: store.reminderEvents, initial: true) { _, _ in
            refreshReminders()
        }
        .onChange(of: settings.use24Hour) { _, _ in
            refreshReminders()
        }
        .onChange(of: store.widgetSnapshot(settings: settings), initial: true) { _, snapshot in
            guard let file = WidgetSnapshot.file else { return }
            do {
                if FileManager.default.fileExists(atPath: file.path),
                   WidgetSnapshot.read(from: file) == snapshot,
                   widgetWriteError == nil { return }
                try snapshot.save(to: file)
                widgetWriteError = nil
            } catch {
                // Never keep showing previously shared titles after a failed replacement.
                try? FileManager.default.removeItem(at: file)
                widgetWriteError = "小组件更新失败，请检查设备存储空间和共享权限。"
            }
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onOpenURL { url in
            guard let target = WidgetDestination(url), router.editorContext == nil else { return }
            if target.action == .settings {
                router.showSettings = true
                return
            }
            router.showSettings = false
            router.showSearch = false
            router.detailEvent = nil
            model.select(target.date, mode: target.action == .month ? .month : .day)
            if target.action == .add { router.addEvent(on: target.date) }
        }
        .alert("桌面小组件", isPresented: Binding(get: { widgetWriteError != nil },
                                                set: { if !$0 { widgetWriteError = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(widgetWriteError ?? "") }
        .onAppear { showLoadFailure = store.loadFailure != nil }
        #if DEBUG && targetEnvironment(simulator)
        .task {
            guard ProcessInfo.processInfo.environment["CALENDAR_FRAME_PROBE"] == "solo" else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                for _ in 0..<3 {
                    model.setMode(.year)
                    try await Task.sleep(for: .milliseconds(1100))
                    model.setMode(.month)
                    try await Task.sleep(for: .milliseconds(1000))
                }
            } catch { return }
        }
        .task {
            guard ProcessInfo.processInfo.environment["CALENDAR_RECORD_TABS"] == "1" else { return }
            let flag = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-tabs-ready")
            try? "ready".write(to: flag, atomically: true, encoding: .utf8)
        }
        .task {
            guard ProcessInfo.processInfo.environment["CALENDAR_MOTION_DEMO"] == "1" else { return }
            // Exercise the actual views on the simulator. No writes to calendar data.
            do {
                try await Task.sleep(for: .seconds(2))
                model.showMonth(11)
                try await Task.sleep(for: .seconds(1))
                model.setMode(.year)
                try await Task.sleep(for: .seconds(1))
                model.setMode(.month)
                try await Task.sleep(for: .seconds(1))
                withAnimation(.smooth(duration: 0.28)) { model.goToToday() }
                try await Task.sleep(for: .seconds(1))
                model.agendaExpanded = true
                try await Task.sleep(for: .seconds(1))
                model.agendaExpanded = false
                try await Task.sleep(for: .seconds(1))
                model.setMode(.week)
                try await Task.sleep(for: .seconds(1))
                model.setMode(.day)
                try await Task.sleep(for: .seconds(1))
                model.setMode(.month)
                try await Task.sleep(for: .seconds(1))
                router.showSettings = true
                try await Task.sleep(for: .seconds(1))
                router.showSettings = false
                try await Task.sleep(for: .seconds(1))
                router.addEvent(on: model.selection)
                try await Task.sleep(for: .seconds(1))
                router.editorContext = nil
            } catch { return }
        }
        .task {
            guard ProcessInfo.processInfo.environment["CALENDAR_VERIFY_ICON"] == "1" else { return }
            try? await Task.sleep(for: .seconds(3))
            let expected = CalendarIcon.name(for: Date())
            let actual = UIApplication.shared.alternateIconName ?? "default"
            let summary = "Icon test: enabled=\(settings.updateIcon) available=\(icon.available) expected=\(expected) actual=\(actual) group=\(WidgetSnapshot.file != nil)"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("calendar-icon-result.txt")
            try? summary.write(to: url, atomically: true, encoding: .utf8)
        }
        #endif
        .alert("无法读取日程", isPresented: $showLoadFailure) {
            Button("好", role: .cancel) {}
        } message: {
            Text(store.loadFailure ?? "")
        }
    }

    @State private var widgetWriteError: String?

    private func refreshReminders() {
        Task { @MainActor in
            await scheduler.reschedule(store: store, settings: settings)
        }
    }
}
