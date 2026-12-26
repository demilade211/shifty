import ShiftyCore
import SwiftUI

/// Every colour in the app. Documented in context/ui-context.md.
enum Theme {
    static let surface = Color(hex: 0x17181C, opacity: 0.96)
    static let raised = Color(hex: 0x24262C)
    static let text = Color(hex: 0xF5F3EF)
    static let muted = Color(hex: 0xA3A6AF)
    static let accent = Color(hex: 0x2F80FF)
    static let faceLight = Color(hex: 0x7CC0FF)
    static let faceDeep = Color(hex: 0x1550D6)
    static let ink = Color(hex: 0x0B1B45)
    static let tongue = Color(hex: 0xFF7E93)
    static let toothShade = Color(hex: 0xD3DFF5)
    static let iris = Color(hex: 0x2F5FC4)
    static let heart = Color(hex: 0xFF5C7A)
    /// Errors written on the screen: lighter than `error`, so they read on dark windows too.
    static let noteError = Color(hex: 0xFF9C9C)
    static let border = Color(hex: 0xFFFFFF, opacity: 0.12)
    static let error = Color(hex: 0xFF6B6B)
    static let success = Color(hex: 0x4CC38A)
    static let outline = Color(hex: 0x000000, opacity: 0.55)
    static let eye = Color(hex: 0xFFFFFF)

    static let smallRadius: CGFloat = 10

    static func color(_ color: DrawingColor) -> Color {
        switch color {
        case .orange: Color(hex: 0xFF7A4D)
        case .blue: Color(hex: 0x4DA3FF)
        case .green: success
        case .yellow: Color(hex: 0xFFD24D)
        case .red: Color(hex: 0xFF4D5E)
        }
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}
