import AppKit

let size = NSSize(width: 1024, height: 1024)
let icon = NSImage(size: size, flipped: false) { _ in
    let panel = NSBezierPath(roundedRect: NSRect(x: 105, y: 105, width: 814, height: 814), xRadius: 184, yRadius: 184)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 38
    shadow.shadowOffset = NSSize(width: 0, height: -16)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
    shadow.set()
    NSColor(srgbRed: 0.14, green: 0.34, blue: 0.77, alpha: 1).setFill()
    panel.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(
        starting: NSColor(srgbRed: 0.12, green: 0.30, blue: 0.76, alpha: 1),
        ending: NSColor(srgbRed: 0.30, green: 0.56, blue: 0.98, alpha: 1)
    )?.draw(in: panel, angle: 75)
    let centers = [308, 444, 580, 716]
    let levels = [596, 452, 552, 386]
    for (x, y) in zip(centers, levels) {
        let rail = NSRect(x: x - 21, y: 300, width: 42, height: 424)
        NSColor.white.withAlphaComponent(0.26).setFill()
        NSBezierPath(roundedRect: rail, xRadius: 21, yRadius: 21).fill()
        let knob = NSRect(x: x - 52, y: y - 25, width: 104, height: 50)
        NSColor.white.setFill()
        NSBezierPath(roundedRect: knob, xRadius: 25, yRadius: 25).fill()
    }
    return true
}

guard let data = icon.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: data),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Unable to render the Stem Mixer icon")
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
