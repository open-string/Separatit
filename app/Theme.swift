import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let key = "appearance"

    static var saved: AppAppearance {
        UserDefaults.standard.string(forKey: key).flatMap(AppAppearance.init) ?? .system
    }

    var id: Self { self }

    /// Covers every window and menu. Without an override, the app follows macOS.
    @MainActor func apply() {
        NSApplication.shared.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// Semantic label contrast in light mode, with the mixer's light ink on macOS dark grey.
enum Palette {
    static let ground = NSColor(light: .white, dark: .windowBackgroundColor)
    /// The guide's card. In dark mode it is lighter than the ground it floats over.
    static let card = NSColor(light: .white, dark: NSColor(hex: 0x3A3A3A))
    static let ink = NSColor(light: .labelColor, dark: NSColor(hex: 0xF5F5F5))
    static let secondary = NSColor(light: NSColor(hex: 0x6B6B6B), dark: NSColor(hex: 0xA3A3A3))
    // Translucent in dark mode, because the system's grey differs between macOS versions.
    static let track = NSColor(light: NSColor(hex: 0xD8D8D8), dark: NSColor(white: 1, alpha: 0.2))
    static let meter = NSColor(light: NSColor(hex: 0xECECEC), dark: NSColor(white: 1, alpha: 0.09))
    /// The bright green of the app icon's stem and of pressed piano keys. Text on it is black.
    static let accent = NSColor(hex: 0x12CF52)
    static let record = NSColor(light: NSColor(hex: 0xD92D20), dark: NSColor(hex: 0xFF5A4F))
    /// Marks a button that is on. It sits on ink, so it is darker in dark mode.
    static let active = NSColor(light: .systemGreen, dark: NSColor(hex: 0x087740))
}

extension NSColor {
    convenience init(hex: Int) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1
        )
    }

    convenience init(light: NSColor, dark: NSColor) {
        self.init(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }
    }
}
