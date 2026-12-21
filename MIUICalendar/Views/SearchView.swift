import Foundation
import SwiftUI

struct SearchView: View {
    @Environment(EventStore.self) private var store
    @Environment(CalendarViewModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""

    var body: some View {
        NavigationStack {
            Group {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    emptyPrompt
                } else if results.isEmpty {
                    noResults
                } else {
                    resultList
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "搜索标题、地点或备注"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var results: [CalendarEvent] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return [] }
        return store.events
            .filter {
                $0.title.localizedCaseInsensitiveContains(keyword)
                    || $0.notes.localizedCaseInsensitiveContains(keyword)
                    || $0.location.localizedCaseInsensitiveContains(keyword)
            }
            .sorted { $0.start > $1.start }
    }

    private var emptyPrompt: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text("输入关键词搜索全部日程")
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondary)
        }
    }

    private var noResults: some View {
        VStack(spacing: 10) {
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.tertiary)
            Text("没有找到相关日程")
                .font(.system(size: 14))
                .foregroundStyle(Theme.secondary)
        }
    }

    private var resultList: some View {
        List {
            Section {
                ForEach(results) { event in
                    Button {
                        model.select(event.start, mode: .day)
                        Haptics.selection(enabled: settings.hapticsEnabled)
                        dismiss()
                    } label: {
                        row(event)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("\(results.count) 条结果")
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
    }

    private func row(_ event: CalendarEvent) -> some View {
        let category = store.category(id: event.categoryID)
        return HStack(spacing: 11) {
            Circle()
                .fill(Color(hex: category.colorHex))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 4) {
                Text(event.trimmedTitle.isEmpty ? "未命名日程" : event.trimmedTitle)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)

                Text(subtitle(event))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)

                if !event.location.isEmpty {
                    Text(event.location)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.tertiary)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }

    private func subtitle(_ event: CalendarEvent) -> String {
        if event.isAllDay {
            return "\(CalendarMath.fullDateText(event.start)) · 全天"
        }
        let date = CalendarMath.fullDateText(event.start)
        let time = CalendarMath.timeText(event.start, use24Hour: settings.use24Hour)
        return "\(date) \(time)"
    }
}
