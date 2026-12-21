import Foundation
import SwiftUI

struct DayView: View {
    @Environment(CalendarViewModel.self) private var model
    @Environment(EventStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrollOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    if let cell = model.day(for: model.selection) {
                        HeroCard(cell: cell)
                            .frame(height: max(360, min((geometry.size.width - 24) * 1.55, geometry.size.height * 0.71)))
                            .padding(.horizontal, 12)

                        if settings.showFestivals {
                            CountdownCard(
                                items: model.upcomingFestivals(limit: 6),
                                reference: model.selection
                            )
                            .padding(.horizontal, 12)
                        }

                        AgendaList(
                            occurrences: store.occurrences(on: model.selection),
                            onSelect: { router.detailEvent = $0 },
                            onAdd: { router.addEvent(on: model.selection) }
                        )
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.top, 24)
                .padding(.bottom, 112)
                .background {
                    GeometryReader { content in
                        Color.clear.preference(key: DayScrollOffset.self,
                                               value: -content.frame(in: .named("dayScroll")).minY)
                    }
                }
            }
            .coordinateSpace(name: "dayScroll")
            .onPreferenceChange(DayScrollOffset.self) { scrollOffset = min(72, max(0, $0)) }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                    .frame(height: 70)
                    .opacity(reduceMotion ? 0 : min(1, scrollOffset / 48))
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) {
                floatingButtons
                    .padding(.top, 10)
                    .padding(.trailing, 18)
            }
        }
    }

    private var floatingButtons: some View {
        HStack(spacing: 11) {
            Button {
                Haptics.impact(.light, enabled: settings.hapticsEnabled)
                router.addEvent(on: model.selection)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.primary)
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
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
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.primary)
                    .rotationEffect(.degrees(90))
                    .frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("更多")
        }
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }
}

private struct DayScrollOffset: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
