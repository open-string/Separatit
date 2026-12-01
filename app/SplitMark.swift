import SwiftUI

/// One line that opens into four, one for each stem. The start button, app icon and menu bar icon share it.
struct SplitMark: Shape {
    let lineWidth: CGFloat
    /// The stems to draw, numbered from the top.
    var stems = 0..<4
    /// Whether to draw the single line that the stems come from.
    var showsSource = true

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
        let split = CGPoint(x: rect.minX + rect.width * 0.26, y: rect.midY)
        let spread = rect.minX + rect.width * 0.76
        let middle = (split.x + spread) / 2
        var lines = Path()
        if showsSource {
            lines.move(to: CGPoint(x: rect.minX, y: rect.midY))
            lines.addLine(to: split)
        }
        for stem in stems {
            let y = rect.minY + rect.height * CGFloat(stem) / 3
            lines.move(to: split)
            lines.addCurve(
                to: CGPoint(x: spread, y: y),
                control1: CGPoint(x: middle, y: split.y), control2: CGPoint(x: middle, y: y)
            )
            lines.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return lines.strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
    }
}
