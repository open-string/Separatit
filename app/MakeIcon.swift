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

/// One line opens into four. Three are black, and one stem is picked out in blue.
private struct StemIcon: View {
    static let canvas: CGFloat = 1024
    private static let lineWidth: CGFloat = 48

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(NSColor(hex: 0xE9E9E9))], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.26), radius: 14, y: 10)
                .frame(width: 824, height: 824)
            ZStack {
                // The blue stem starts at the split, so no blue shows along the edges of the black line.
                SplitMark(lineWidth: Self.lineWidth, stems: 0..<1, showsSource: false)
                    .fill(Color(NSColor(hex: 0x2A5CE8)))
                SplitMark(lineWidth: Self.lineWidth, stems: 1..<4)
                    .fill(Color(NSColor(hex: 0x111111)))
            }
            .frame(width: 560, height: 500)
        }
        .frame(width: Self.canvas, height: Self.canvas)
    }
}
