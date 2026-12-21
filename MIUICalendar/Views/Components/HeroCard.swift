import PhotosUI
import Photos
import Foundation
import SwiftUI
import UIKit

struct HeroCard: View {
    let cell: DayCell

    @Environment(HeroImageStore.self) private var heroImages
    @Environment(AppSettings.self) private var settings
    @State private var photoItem: PhotosPickerItem?
    @State private var isLoadingPhoto = false

    var body: some View {
        let customImage = heroImages.image(for: cell.date)

        ZStack {
            GeometryReader { geometry in
                if let customImage {
                    Image(uiImage: customImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                } else if [12, 1, 2].contains(cell.month) {
                    Image("WinterSunrise")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                } else {
                    SceneryArtwork(date: cell.date)
                }
            }
            .clipped()

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.34), location: 0),
                    .init(color: .black.opacity(0.04), location: 0.24),
                    .init(color: .black.opacity(0), location: 0.55),
                    .init(color: .black.opacity(0.42), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 0) {
                topInfo
                Spacer(minLength: 0)
                bottomInfo
            }
            .padding(.horizontal, 24)
            .padding(.top, 38)
            .padding(.bottom, 22)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.hero, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.hero, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 0.8)
        }
        .overlay(alignment: .bottomTrailing) {
            photoControl(hasCustomImage: customImage != nil)
                .padding(.trailing, 18)
                .padding(.bottom, 16)
        }
        .onChange(of: photoItem) { _, item in
            loadPhoto(item)
        }
        .accessibilityElement(children: .contain)
    }

    private var topInfo: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: -8) {
                Text(String(format: "%04d/%02d", cell.year, cell.month))
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(.white.opacity(0.95))

                Text("\(cell.day)")
                    .font(Typography.serifNumber(96))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .shadow(color: .black.opacity(0.22), radius: 8, y: 3)

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 5) {
                Text(CalendarMath.weekdayName(cell.date))
                    .font(.system(size: 15, weight: .medium))
                if settings.showLunar {
                    Text(cell.lunarDayText)
                        .font(.system(size: 15))
                    Text("\(cell.ganzhiMonth)月 \(cell.ganzhiDay)日")
                        .font(.system(size: 14))
                        .opacity(0.9)
                }
            }
            .foregroundStyle(.white)
            .padding(.top, 42)
            .shadow(color: .black.opacity(0.22), radius: 7, y: 2)
        }
    }

    private var bottomInfo: some View {
        HStack(alignment: .bottom) {
            Text(HeroCaption.caption(for: cell.date))
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(2)
                .shadow(color: .black.opacity(0.3), radius: 6, y: 1)
            Spacer(minLength: 78)
        }
    }

    private func photoControl(hasCustomImage: Bool) -> some View {
        HStack(spacing: 7) {
            PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                Image(systemName: isLoadingPhoto ? "hourglass" : "photo")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.black.opacity(0.26), in: Circle())
            }
            .accessibilityLabel("选择每日图片")

            if hasCustomImage {
                Button {
                    heroImages.remove(for: cell.date)
                    Haptics.selection(enabled: settings.hapticsEnabled)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(.black.opacity(0.26), in: Circle())
                }
                .accessibilityLabel("恢复默认意境图")
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        isLoadingPhoto = true
        Task { @MainActor in
            defer { isLoadingPhoto = false }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            heroImages.save(image, for: cell.date)
            Haptics.success(enabled: settings.hapticsEnabled)
        }
    }
}

struct SceneryArtwork: View {
    let date: Date

    var body: some View {
        Canvas { context, size in
            let month = CalendarMath.calendar.component(.month, from: date)
            let palette = SceneryPalette.forMonth(month)
            let seed = CalendarMath.dayKey(date)

            var sky = Path()
            sky.addRect(CGRect(origin: .zero, size: size))
            context.fill(
                sky,
                with: .linearGradient(
                    Gradient(colors: palette.sky),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )

            let glowCenter = CGPoint(x: size.width * 0.68, y: size.height * 0.30)
            let glowRadius = size.width * 0.55
            let glowRect = CGRect(
                x: glowCenter.x - glowRadius,
                y: glowCenter.y - glowRadius,
                width: glowRadius * 2,
                height: glowRadius * 2
            )
            context.fill(
                Path(ellipseIn: glowRect),
                with: .radialGradient(
                    Gradient(colors: [palette.glow.opacity(0.78), palette.glow.opacity(0)]),
                    center: glowCenter,
                    startRadius: 0,
                    endRadius: glowRadius
                )
            )

            var haze = Path()
            haze.addRect(CGRect(x: 0, y: size.height * 0.34, width: size.width, height: size.height * 0.24))
            context.fill(
                haze,
                with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.02), .white.opacity(0.26), .white.opacity(0.02)]),
                    startPoint: CGPoint(x: 0, y: size.height * 0.34),
                    endPoint: CGPoint(x: 0, y: size.height * 0.58)
                )
            )

            for layer in 0..<5 {
                let base = size.height * (0.43 + Double(layer) * 0.085)
                let amplitude = size.height * (0.055 + Double(layer) * 0.018)
                var random = SeededRandom(seed: seed + layer * 977)
                let segments = 9 + layer * 3
                var points: [(x: Double, y: Double)] = []

                for index in 0...segments {
                    let progress = Double(index) / Double(segments)
                    let envelope = sin(progress * .pi)
                    let peak = base - amplitude * envelope * (0.35 + random.unit() * 0.85)
                    points.append((x: Double(size.width) * progress, y: peak))
                }

                var mountain = Path()
                mountain.move(to: CGPoint(x: 0, y: size.height))
                for point in points {
                    mountain.addLine(to: CGPoint(x: point.x, y: point.y))
                }
                mountain.addLine(to: CGPoint(x: size.width, y: size.height))
                mountain.closeSubpath()

                let colors = palette.mountains[min(layer, palette.mountains.count - 1)]
                context.fill(
                    mountain,
                    with: .linearGradient(
                        Gradient(colors: colors),
                        startPoint: CGPoint(x: 0, y: base - amplitude),
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                context.stroke(
                    mountain,
                    with: .color(palette.snow.opacity(0.14 + Double(layer) * 0.05)),
                    lineWidth: 0.9
                )

                if layer >= 2 && points.count > 2 {
                    var snowBand = Path()
                    snowBand.move(to: CGPoint(x: points[0].x, y: points[0].y))
                    for point in points {
                        snowBand.addLine(to: CGPoint(x: point.x, y: point.y))
                    }
                    let depth = 7.0 + Double(layer) * 5
                    for point in points.reversed() {
                        snowBand.addLine(to: CGPoint(x: point.x, y: point.y + depth))
                    }
                    snowBand.closeSubpath()
                    context.fill(snowBand, with: .color(palette.snow.opacity(0.13 + Double(layer) * 0.03)))
                }
            }

            var snowRandom = SeededRandom(seed: seed + 31)
            for _ in 0..<55 {
                let x = snowRandom.range(0, Double(size.width))
                let y = snowRandom.range(Double(size.height) * 0.28, Double(size.height) * 0.96)
                let radius = snowRandom.range(0.5, 1.7)
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: radius, height: radius)),
                    with: .color(.white.opacity(snowRandom.range(0.12, 0.5)))
                )
            }
        }
        .background(Color(hex: 0x27435F))
        .drawingGroup()
    }
}

private struct SceneryPalette {
    let sky: [Color]
    let glow: Color
    let mountains: [[Color]]
    let snow: Color

    static func forMonth(_ month: Int) -> SceneryPalette {
        switch month {
        case 12, 1, 2:
            return SceneryPalette(
                sky: [Color(hex: 0x5E8BB7), Color(hex: 0xC6D5E1), Color(hex: 0xF3D9CE)],
                glow: Color(hex: 0xFFE0BE),
                mountains: [
                    [Color(hex: 0xA7C0D6), Color(hex: 0x8CA9C2)],
                    [Color(hex: 0x6F93B5), Color(hex: 0x53799D)],
                    [Color(hex: 0x406C93), Color(hex: 0x2C5076)],
                    [Color(hex: 0x27496D), Color(hex: 0x18324F)],
                    [Color(hex: 0x152D46), Color(hex: 0x0C1F32)]
                ],
                snow: .white
            )
        case 3, 4, 5:
            return SceneryPalette(
                sky: [Color(hex: 0x8EBFE4), Color(hex: 0xDCE3E9), Color(hex: 0xF4E3D6)],
                glow: Color(hex: 0xFFE6C8),
                mountains: [
                    [Color(hex: 0xAFC6CB), Color(hex: 0x8FAAB2)],
                    [Color(hex: 0x7F9FA5), Color(hex: 0x5D7F87)],
                    [Color(hex: 0x567B7B), Color(hex: 0x385E60)],
                    [Color(hex: 0x3E6258), Color(hex: 0x27443F)],
                    [Color(hex: 0x2B453E), Color(hex: 0x182D2A)]
                ],
                snow: Color(hex: 0xEDF5F2)
            )
        case 6, 7, 8:
            return SceneryPalette(
                sky: [Color(hex: 0x3F92D4), Color(hex: 0xA9D4EE), Color(hex: 0xE3F1F6)],
                glow: Color(hex: 0xFFF4D2),
                mountains: [
                    [Color(hex: 0x9AC6D5), Color(hex: 0x79A6B7)],
                    [Color(hex: 0x6FA2A1), Color(hex: 0x4E8182)],
                    [Color(hex: 0x4F7C6D), Color(hex: 0x35605A)],
                    [Color(hex: 0x3A5F4A), Color(hex: 0x244436)],
                    [Color(hex: 0x294434), Color(hex: 0x172A21)]
                ],
                snow: Color(hex: 0xF3FAF6)
            )
        default:
            return SceneryPalette(
                sky: [Color(hex: 0xB8895F), Color(hex: 0xE9BD98), Color(hex: 0xF6E3C9)],
                glow: Color(hex: 0xFFD9A0),
                mountains: [
                    [Color(hex: 0xD3B49C), Color(hex: 0xB99780)],
                    [Color(hex: 0xAF8265), Color(hex: 0x8E6650)],
                    [Color(hex: 0x8B5E45), Color(hex: 0x6A4534)],
                    [Color(hex: 0x65402F), Color(hex: 0x482C23)],
                    [Color(hex: 0x41281F), Color(hex: 0x281713)]
                ],
                snow: Color(hex: 0xF4E7D8)
            )
        }
    }
}

private struct SeededRandom {
    private var state: UInt64

    init(seed: Int) {
        state = UInt64(bitPattern: Int64(seed)) | 1
    }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state
    }

    mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }

    mutating func range(_ lower: Double, _ upper: Double) -> Double {
        lower + (upper - lower) * unit()
    }
}

enum HeroCaption {
    static func caption(for date: Date) -> String {
        if CalendarMath.dayKey(date) == 20261219 {
            return "金顶凌霄立天地"
        }
        let month = CalendarMath.calendar.component(.month, from: date)
        let pool: [String]
        switch month {
        case 12, 1, 2:
            pool = [
                "千山暮雪，只影向谁去",
                "雪落无声，山高水长",
                "云海浮沉万里天",
                "远山如黛，近水含烟",
                "一念山河一念雪"
            ]
        case 3, 4, 5:
            pool = [
                "山色空蒙雨亦奇",
                "春山如笑，绿水如歌",
                "草木蔓发，春山可望",
                "等闲识得东风面"
            ]
        case 6, 7, 8:
            pool = [
                "长风万里送秋雁",
                "会当凌绝顶，一览众山小",
                "山光悦鸟性，潭影空人心",
                "云无心以出岫"
            ]
        default:
            pool = [
                "万山红遍，层林尽染",
                "空山新雨后，天气晚来秋",
                "落霞与孤鹜齐飞",
                "树树皆秋色，山山唯落晖"
            ]
        }
        let seed = CalendarMath.dayKey(date)
        let index = ChineseCalendar.positiveModulo(seed, pool.count)
        return pool[index]
    }
}
