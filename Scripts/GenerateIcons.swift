// Run from the project root on macOS before actool compiles the catalog.
import AppKit
import CoreText

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fm = FileManager.default
let info: [String: Any] = ["version": 1, "author": "xcode"]
let labels = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
let digits = NSFont.systemFont(ofSize: 600, weight: .regular)

enum Style: String, CaseIterable {
    case light = "icon", dark, tinted

    var ink: NSColor { self == .light ? NSColor(white: 0.025, alpha: 1) : .white }
    var blue: NSColor {
        switch self {
        case .light: return NSColor(srgbRed: 0.20, green: 0.51, blue: 1, alpha: 1)
        case .dark: return NSColor(srgbRed: 0.40, green: 0.70, blue: 1, alpha: 1)
        case .tinted: return NSColor(white: 0.75, alpha: 1)
        }
    }
}

func makeIcon(day: Int?, weekday: Int, style: Style, preview: Bool) -> Data {
    let alpha = style == .dark && !preview
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
        bitsPerSample: 8, samplesPerPixel: alpha ? 4 : 3, hasAlpha: alpha, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 4096, bitsPerPixel: 32)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
    defer { NSGraphicsContext.restoreGraphicsState() }
    let ctx = NSGraphicsContext.current!.cgContext
    let canvas = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    if alpha {
        // Let the home screen supply its own dark backing.
        ctx.clear(canvas)
    } else {
        let top: CGFloat = style == .light ? 1 : (style == .dark ? 0.22 : 0.12)
        let bottom: CGFloat = style == .light ? 0.87 : (style == .dark ? 0.08 : 0.025)
        NSGradient(starting: NSColor(white: bottom, alpha: 1),
                   ending: NSColor(white: top, alpha: 1))!.draw(in: canvas, angle: 90)
    }

    // Align visible glyph bounds, not line boxes. 1, 11 and 20 share one baseline.
    func draw(_ string: String, font: Any, color: NSColor, y: CGFloat,
              height: CGFloat, maxWidth: CGFloat) {
        let text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let line = CTLineCreateWithAttributedString(text)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        precondition(bounds.width > 0 && bounds.height > 0)
        let scale = min(height / bounds.height, maxWidth / bounds.width)
        ctx.saveGState()
        ctx.translateBy(x: 512, y: y)
        // Match the wider proportions of the launcher numerals in the reference.
        let widthScale = min(maxWidth / bounds.width, scale * (y < 512 ? 1.16 : 1))
        ctx.scaleBy(x: widthScale, y: scale)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
    let heading = NSFont(name: "PingFangSC-Semibold", size: 192) ?? NSFont.systemFont(ofSize: 192, weight: .semibold)
    draw(day == nil ? "日历" : labels[weekday - 1], font: heading, color: style.blue,
         y: 837, height: 174, maxWidth: 385)
    if let day {
        draw(String(day), font: digits, color: style.ink, y: 426, height: 438, maxWidth: 692)
    } else {
        // Do not display a stale date when automatic icon changes are disabled.
        for row in 0..<3 {
            for col in 0..<4 {
                (row == 1 && col == 2 ? style.blue : style.ink).setFill()
                let box = CGRect(x: 221 + 160 * col, y: 218 + 158 * row, width: 102, height: 102)
                NSBezierPath(roundedRect: box, xRadius: 30, yRadius: 30).fill()
            }
        }
    }
    NSGraphicsContext.current?.flushGraphics()
    return bitmap.representation(using: .png, properties: [:])!
}

func write(_ name: String, day: Int? = nil, weekday: Int = 1, preview: Bool = false) throws {
    let dir = root.appendingPathComponent(name + (preview ? ".imageset" : ".appiconset"))
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    var images: [[String: Any]] = []
    for style in Style.allCases where !preview || style != .tinted {
        let filename = style.rawValue + ".png"
        var entry: [String: Any] = ["filename": filename, "idiom": "universal"]
        if preview {
            entry["scale"] = "1x"
        } else {
            entry["platform"] = "ios"
            entry["size"] = "1024x1024"
        }
        if style != .light {
            entry["appearances"] = [["appearance": "luminosity", "value": style.rawValue]]
        }
        let data = makeIcon(day: day, weekday: weekday, style: style, preview: preview)
        try data.write(to: dir.appendingPathComponent(filename), options: .atomic)
        images.append(entry)
    }
    let metadata = try JSONSerialization.data(withJSONObject: ["images":images, "info":info] as [String:Any], options: .sortedKeys)
    try metadata.write(to: dir.appendingPathComponent("Contents.json"), options: .atomic)
}

try write("CalendarGridV2")
try write("CalendarPreview", preview: true)
for day in 1...31 {
    for weekday in 1...7 {
        try autoreleasepool {
            try write(String(format: "CalendarDateV2D%02dW%d", day, weekday), day: day, weekday: weekday)
        }
    }
}
print("Built primary icon and 217 dates in light, dark and tinted appearances")
