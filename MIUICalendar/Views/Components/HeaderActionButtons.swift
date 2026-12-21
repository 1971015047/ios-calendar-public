import SwiftUI

struct HeaderActionButtons: View {
    @Environment(CalendarViewModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.impact(.light, enabled: settings.hapticsEnabled)
                router.addEvent(on: model.selection)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(Theme.primary)
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
            }
            .accessibilityLabel("新建日程")

            Menu {
                Button {
                    router.showSearch = true
                } label: {
                    Label("搜索日程", systemImage: "magnifyingglass")
                }

                Button {
                    model.goToToday()
                    Haptics.selection(enabled: settings.hapticsEnabled)
                } label: {
                    Label("回到今天", systemImage: "calendar.circle")
                }

                Divider()

                Button {
                    router.showSettings = true
                } label: {
                    Label("设置", systemImage: "gearshape")
                }

                Button {
                    router.showAbout = true
                } label: {
                    Label("关于", systemImage: "info.circle")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(Theme.primary)
                    .rotationEffect(.degrees(90))
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
            }
            .accessibilityLabel("更多")
        }
    }
}
