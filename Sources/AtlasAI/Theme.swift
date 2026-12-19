import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum Theme {
    static let ink = Color(hex: 0x0A0B0F)
    static let panel = Color(hex: 0x0F1116)
    static let panelRaised = Color(hex: 0x171A22)
    static let panelHover = Color(hex: 0x1F232D)

    static let stroke = Color.white.opacity(0.07)
    static let strokeStrong = Color.white.opacity(0.14)
    static let textPrimary = Color(hex: 0xECEEF4)
    static let textSecondary = Color(hex: 0x8E94A6)
    static let textTertiary = Color(hex: 0x5D6475)

    static let rex = Color(hex: 0x7AA2FF)
    static let atlas = Color(hex: 0xFFB070)
    static let jarvis = Color(hex: 0xB49BFF)
    static let brand = rex

    static let ok = Color(hex: 0x4ADE80)
    static let warn = Color(hex: 0xFBBF24)
    static let bad = Color(hex: 0xF87171)

    static let bulgeWidth: CGFloat = 16
    static let panelWidth: CGFloat = 420
    static let panelHeight: CGFloat = 700
    static let panelCorner: CGFloat = 20

    static let spring = Animation.interpolatingSpring(stiffness: 320, damping: 28)
}
