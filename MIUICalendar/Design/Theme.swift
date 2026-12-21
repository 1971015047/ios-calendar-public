import SwiftUI
import UIKit

enum Theme {
    static let accent = Color(hex: 0x3482FF)
    static let red = Color(hex: 0xFF4D4F)
    static let orange = Color(hex: 0xFF9500)
    static let green = Color(hex: 0x34C759)

    static let background = Color(uiColor: UIColor { trait in
        if trait.userInterfaceStyle == .dark {
            return UIColor(red: 0.043, green: 0.043, blue: 0.051, alpha: 1)
        }
        return UIColor(red: 0.965, green: 0.965, blue: 0.973, alpha: 1)
    })

    static let card = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
            : UIColor.white
    })

    static let elevatedCard = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.145, green: 0.145, blue: 0.157, alpha: 1)
            : UIColor.white
    })

    static let primary = Color(uiColor: .label)
    static let secondary = Color(uiColor: .secondaryLabel)
    static let tertiary = Color(uiColor: .tertiaryLabel)
    static let separator = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(white: 1, alpha: 0.09)
            : UIColor(white: 0, alpha: 0.07)
    })

    static let tabBarBackground = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 0.98)
            : UIColor(red: 0.985, green: 0.985, blue: 0.99, alpha: 0.98)
    })

    static let tabSelection = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.22, green: 0.22, blue: 0.235, alpha: 1)
            : UIColor(red: 0.925, green: 0.925, blue: 0.94, alpha: 1)
    })

    static let softAccent = accent.opacity(0.13)

    enum Radius {
        static let card: CGFloat = 22
        static let hero: CGFloat = 26
        static let cell: CGFloat = 13
        static let tab: CGFloat = 36
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }

    init(category hex: UInt32) {
        self.init(hex: hex)
    }
}

enum Typography {
    static func number(_ size: CGFloat, style: Int = 70) -> Font {
        .system(size: size, weight: style >= 90 ? .bold : (style >= 70 ? .medium : .regular))
    }

    static func serifNumber(_ size: CGFloat) -> Font {
        .custom("Didot", size: size)
    }

    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold)
    }

    static func medium(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium)
    }

    static func regular(_ size: CGFloat) -> Font {
        .system(size: size)
    }
}
