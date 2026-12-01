import SwiftUI

/// Draws the app icon at every size from 64 px up. macOS 26 puts a grey frame around separate
/// 16 and 32 px drawings, so those are left out and the system scales a larger one down.
@main @MainActor enum MakeIcon {
    private static let sizes = [
        ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256),
        ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024),
    ]

    static func main() throws {
        let iconset = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
        for (name, pixels) in sizes {
            guard let png = render(pixels: pixels) else {
                fatalError("Unable to render the Stem Mixer icon at \(pixels) px")
            }
            try png.write(to: iconset.appendingPathComponent("icon_\(name).png"))
        }
    }

    /// Lays out at full size and scales the drawing. Setting the renderer's own scale would snap
    /// the layout to whole output pixels, which distorts the small icons.
    private static func render(pixels: Int) -> Data? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        let scale = CGFloat(pixels) / StemIcon.canvas
        context.scaleBy(x: scale, y: scale)
        ImageRenderer(content: StemIcon()).render { _, draw in draw(context) }
        return context.makeImage().flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }
}

/// Four faders. Three are black and level; one stem is brought up out of the mix in blue.
private struct StemIcon: View {
    static let canvas: CGFloat = 1024
    private static let raised = 2

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(NSColor(hex: 0xE9E9E9))], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.26), radius: 14, y: 10)
                .frame(width: 824, height: 824)
            HStack(spacing: 32) {
                ForEach(0..<4, id: \.self) { index in
                    fader(raised: index == Self.raised)
                }
            }
        }
        .frame(width: Self.canvas, height: Self.canvas)
    }

    /// The mixer's thin line and dot, stood upright.
    private func fader(raised: Bool) -> some View {
        let level = raised ? 0.82 : 0.42
        let color = Color(NSColor(hex: raised ? 0x2A5CE8 : 0x111111))
        let height: CGFloat = 580
        let dot: CGFloat = 124
        let line: CGFloat = 20
        let center = dot / 2 + (1 - level) * (height - dot)
        let clearance = dot / 2 + line * 1.5
        return ZStack(alignment: .top) {
            Capsule()
                .fill(Color(NSColor(hex: 0xD2D2D2)))
                .frame(width: line, height: max(0, center - clearance))
            Capsule()
                .fill(color)
                .frame(width: line, height: max(0, height - center - clearance))
                .offset(y: center + clearance)
            Circle()
                .fill(color)
                .frame(width: dot, height: dot)
                .offset(y: center - dot / 2)
        }
        .frame(width: dot, height: height, alignment: .top)
    }
}
