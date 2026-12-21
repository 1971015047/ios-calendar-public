import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        Image("CalendarPreview")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 92, height: 92)
                            .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                            .shadow(color: .black.opacity(0.16), radius: 12, y: 6)

                        Text("日历")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Theme.primary)

                        Text("版本 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                    }
                    .padding(.top, 12)

                    card(
                        title: "关于",
                        body: "一款参考 MIUI 日历交互与视觉设计的 iOS 原生日历。支持年、月、周、日四种视图，内置农历、干支、二十四节气与中国法定节假日，并提供日程、提醒、搜索和本地持久化。"
                    )

                    card(
                        title: "数据来源",
                        body: "农历与干支由 Foundation 中国农历及传统历法公式计算；二十四节气使用太阳视黄经算法推算；本地放假与调休数据覆盖 2025 至 2027 年。"
                    )

                    card(
                        title: "字体与素材",
                        body: "数字使用系统字体。冬季雪山背景由 AI 生成，其他季节的山景由应用绘制。"
                    )

                    card(
                        title: "隐私",
                        body: "日程、设置与自定义图片保存在本机。开启小组件日程后，仅在本机共享可见日程的标题、时间、分类和重复规则。通知仅用于本地日程提醒。"
                    )

                    card(
                        title: "说明",
                        body: "本应用不是小米官方产品，与小米公司无关联。界面与交互仅作学习参考；正式节假日安排请以官方发布为准。"
                    )
                    .padding(.bottom, 24)
                }
                .padding(.horizontal, 18)
            }
            .background(Theme.background)
            .navigationTitle("关于")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func card(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.primary)
            Text(body)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
                .lineSpacing(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
