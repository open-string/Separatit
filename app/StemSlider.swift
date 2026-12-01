import SwiftUI

/// A system slider drawn as a thin line and a dot. Dragging, the keyboard and VoiceOver stay native.
struct StemSlider: NSViewRepresentable {
    let label: String
    let level: StemLevel
    let setVolume: (Double) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> DotSlider {
        let slider = DotSlider(
            value: Double(level.volume), minValue: 0, maxValue: 150,
            target: context.coordinator, action: #selector(Coordinator.changed)
        )
        slider.isContinuous = true
        return slider
    }

    func updateNSView(_ slider: DotSlider, context: Context) {
        context.coordinator.setVolume = setVolume
        if Int(slider.doubleValue.rounded()) != level.volume { slider.doubleValue = Double(level.volume) }
        // VoiceOver reads the cell, not the view around it.
        slider.cell?.setAccessibilityLabel(label)
        slider.cell?.setAccessibilityValueDescription("\(level.volume)%")
        (slider.cell as? DotSliderCell)?.muted = level.muted
        slider.needsDisplay = true
    }

    @MainActor final class Coordinator: NSObject {
        var setVolume: (Double) -> Void = { _ in }

        @objc func changed(_ slider: NSSlider) {
            // Only a drag snaps to 100%, so the arrow keys can still step past it.
            if NSApp.currentEvent?.type == .leftMouseDragged, abs(slider.doubleValue - 100) < 2 {
                slider.doubleValue = 100
            }
            setVolume(slider.doubleValue)
        }
    }
}

final class DotSlider: NSSlider {
    override class var cellClass: AnyClass? {
        get { DotSliderCell.self }
        set {}
    }

    override func mouseDown(with event: NSEvent) {
        guard event.clickCount == 2 else { return super.mouseDown(with: event) }
        doubleValue = 100
        sendAction(action, to: target)
    }
}

final class DotSliderCell: NSSliderCell {
    private static let dot: CGFloat = 14
    private static let line: CGFloat = 2
    private static let air: CGFloat = 3

    var muted = false

    override func barRect(flipped: Bool) -> NSRect {
        let bounds = controlView?.bounds ?? .zero
        return NSRect(x: 0, y: bounds.midY - Self.line / 2, width: bounds.width, height: Self.line)
    }

    override func knobRect(flipped: Bool) -> NSRect {
        let bounds = controlView?.bounds ?? .zero
        let fraction = (doubleValue - minValue) / (maxValue - minValue)
        return NSRect(
            x: fraction * (bounds.width - Self.dot), y: bounds.midY - Self.dot / 2,
            width: Self.dot, height: Self.dot
        )
    }

    override func drawBar(inside rect: NSRect, flipped: Bool) {
        let bar = barRect(flipped: flipped)
        let knob = knobRect(flipped: flipped).insetBy(dx: -Self.air, dy: 0)
        fill(from: knob.maxX, to: bar.maxX, in: bar, color: Palette.track)
        fill(from: bar.minX, to: knob.minX, in: bar, color: muted ? Palette.track : Palette.ink)
    }

    override func drawKnob(_ knobRect: NSRect) {
        let knob = self.knobRect(flipped: controlView?.isFlipped ?? false)
        if muted {
            let ring = NSBezierPath(ovalIn: knob.insetBy(dx: 0.75, dy: 0.75))
            ring.lineWidth = 1.5
            Palette.secondary.setStroke()
            ring.stroke()
        } else {
            Palette.ink.setFill()
            NSBezierPath(ovalIn: knob).fill()
        }
    }

    override func drawFocusRingMask(withFrame cellFrame: NSRect, in controlView: NSView) {
        NSBezierPath(ovalIn: knobRect(flipped: controlView.isFlipped)).fill()
    }

    override func focusRingMaskBounds(forFrame cellFrame: NSRect, in controlView: NSView) -> NSRect {
        knobRect(flipped: controlView.isFlipped)
    }

    private func fill(from start: CGFloat, to end: CGFloat, in bar: NSRect, color: NSColor) {
        guard end > start else { return }
        color.setFill()
        let segment = NSRect(x: start, y: bar.minY, width: end - start, height: bar.height)
        NSBezierPath(roundedRect: segment, xRadius: bar.height / 2, yRadius: bar.height / 2).fill()
    }
}
