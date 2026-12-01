import SwiftUI

/// Black and white, following the system appearance. Blue only marks sound: the meters and a running mix.
enum Palette {
    static let ground = NSColor(light: 0xFFFFFF, dark: 0x0C0C0C)
    static let ink = NSColor(light: 0x111111, dark: 0xF5F5F5)
    static let secondary = NSColor(light: 0x6B6B6B, dark: 0x9C9C9C)
    static let track = NSColor(light: 0xD8D8D8, dark: 0x3C3C3C)
    static let meter = NSColor(light: 0xECECEC, dark: 0x242424)
    static let accent = NSColor(light: 0x2A5CE8, dark: 0x4F82FF)
}

extension NSColor {
    convenience init(hex: Int) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1
        )
    }

    convenience init(light: Int, dark: Int) {
        self.init(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        }
    }
}
