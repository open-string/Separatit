import SwiftUI

/// A segmented peak meter that redraws on the display's clock, outside SwiftUI updates.
struct LevelMeter: NSViewRepresentable {
    let running: Bool
    let takePeak: () -> Float

    func makeNSView(context: Context) -> MeterView { MeterView() }

    func updateNSView(_ view: MeterView, context: Context) {
        view.takePeak = takePeak
        view.running = running
    }
}

final class MeterView: NSView {
    /// The quietest level shown. Full scale, 0 dBFS, fills the meter.
    private static let floor: Double = -48
    private static let releasePerSecond: Double = 40 / -floor
    private static let segment: CGFloat = 2
    private static let pitch: CGFloat = 4

    var takePeak: () -> Float = { 0 }
    var running = false {
        didSet { if running { link?.isPaused = false } }
    }

    private(set) var level: Double = 0
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval?
    private let unlit = CALayer()
    private let lit = CALayer()
    private let segments = CAShapeLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        unlit.mask = segments
        unlit.addSublayer(lit)
        layer?.addSublayer(unlit)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }

    // This meter is display-only.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        lastTick = nil
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        // Common modes keep the meters moving while a slider is being dragged.
        link.add(to: .main, forMode: .common)
        link.isPaused = !running && level == 0
        self.link = link
    }

    override func layout() {
        super.layout()
        let path = CGMutablePath()
        for index in 0..<segmentCount {
            let offset = CGFloat(index) * Self.pitch
            let rect = CGRect(x: offset, y: 0, width: Self.segment, height: bounds.height)
            path.addRoundedRect(in: rect, cornerWidth: Self.segment / 2, cornerHeight: Self.segment / 2)
        }
        withoutAnimation {
            unlit.frame = bounds
            segments.frame = bounds
            segments.path = path
        }
        needsDisplay = true
    }

    override func updateLayer() {
        withoutAnimation {
            unlit.backgroundColor = Palette.meter.cgColor
            lit.backgroundColor = Palette.ink.cgColor
            lit.frame = CGRect(x: 0, y: 0, width: litExtent(at: level), height: bounds.height)
        }
    }

    /// Rises at once and falls at a steady rate in decibels.
    static func next(level: Double, peak: Float, elapsed: Double) -> Double {
        let decibels = peak > 0 ? 20 * log10(Double(peak)) : -.infinity
        let target = min(1, max(0, 1 - decibels / floor))
        return max(target, level - releasePerSecond * elapsed, 0)
    }

    private var segmentCount: Int { Int((bounds.width + Self.pitch - Self.segment) / Self.pitch) }

    private func litExtent(at level: Double) -> CGFloat {
        min(bounds.width, CGFloat((level * Double(segmentCount)).rounded(.up)) * Self.pitch)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let elapsed = lastTick.map { link.timestamp - $0 } ?? 0
        lastTick = link.timestamp
        let next = Self.next(level: level, peak: takePeak(), elapsed: elapsed)
        if next != level {
            if litExtent(at: next) != litExtent(at: level) { needsDisplay = true }
            level = next
        }
        if !running && level == 0 {
            link.isPaused = true
            lastTick = nil
        }
    }

    private func withoutAnimation(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}

/// A green dot that breathes with the source's loudness. It redraws on the display's clock, outside SwiftUI updates.
/// The layout counts only the dot. Give the view `VolumeLightView.extent` and pad it by `-VolumeLightView.bleed`,
/// so the halo can spread past it.
struct VolumeLight: NSViewRepresentable {
    let running: Bool
    let takePeak: () -> Float

    func makeNSView(context: Context) -> VolumeLightView { VolumeLightView() }

    func updateNSView(_ view: VolumeLightView, context: Context) {
        view.takePeak = takePeak
        view.running = running
    }
}

final class VolumeLightView: NSView {
    static let diameter: CGFloat = 6
    /// Room on each side of the dot for the halo at full brightness.
    static let bleed: CGFloat = 10
    static let extent = diameter + 2 * bleed

    /// The quietest level that lights the dot, as on the track meters.
    private static let floor: Double = -48
    /// The light reaches full brightness at a 20% input peak.
    private static let ceiling: Double = 20 * log10(0.2)
    /// Time constants in seconds. The light rises with a beat and fades over about a second.
    private static let attack: Double = 0.05
    private static let release: Double = 0.35
    /// The halo's radius at full strength.
    private static let reach: CGFloat = 12

    var takePeak: () -> Float = { 0 }
    var running = false {
        didSet { if running { link?.isPaused = false } }
    }

    /// The smoothed level, from 0 at the floor to 1 at the ceiling, linear in decibels.
    private(set) var level: Double = 0
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval?
    private let halo = CAGradientLayer()
    private let dot = CALayer()
    private let unlit = CALayer()
    private let lit = CALayer()
    /// A pale center that makes a loud dot read as a lamp rather than paint.
    private let core = CAGradientLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        halo.type = .radial
        halo.startPoint = CGPoint(x: 0.5, y: 0.5)
        halo.endPoint = CGPoint(x: 1, y: 1)
        halo.opacity = 0
        lit.opacity = 0
        core.type = .radial
        core.startPoint = CGPoint(x: 0.5, y: 0.5)
        core.endPoint = CGPoint(x: 1, y: 1)
        core.opacity = 0
        dot.addSublayer(unlit)
        dot.addSublayer(lit)
        dot.addSublayer(core)
        layer?.addSublayer(halo)
        layer?.addSublayer(dot)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }

    // The light is display-only.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        lastTick = nil
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        // Common modes keep it breathing while a slider is being dragged.
        link.add(to: .main, forMode: .common)
        link.isPaused = !running && level == 0
        self.link = link
    }

    override func layout() {
        super.layout()
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let circle = CGRect(x: 0, y: 0, width: Self.diameter, height: Self.diameter)
        withoutAnimation {
            halo.bounds = CGRect(x: 0, y: 0, width: 2 * Self.reach, height: 2 * Self.reach)
            halo.position = center
            dot.bounds = circle
            dot.position = center
            for layer in [unlit, lit, core] {
                layer.frame = circle
                layer.cornerRadius = Self.diameter / 2
            }
        }
        needsDisplay = true
    }

    override func updateLayer() {
        withoutAnimation {
            unlit.backgroundColor = Palette.track.cgColor
            lit.backgroundColor = Palette.accent.cgColor
            // Bright at the dot's edge and fading softly, like light around an LED.
            let edge = Double(Self.diameter / 2 / Self.reach)
            let stops: [(Double, CGFloat)] = [(0, 1), (edge, 1), (0.42, 0.6), (0.62, 0.25), (0.82, 0.07), (1, 0)]
            halo.colors = stops.map { Palette.accent.withAlphaComponent($0.1).cgColor }
            halo.locations = stops.map { NSNumber(value: $0.0) }
            core.colors = [NSColor(white: 1, alpha: 0.75), NSColor(white: 1, alpha: 0)].map(\.cgColor)
            render()
        }
    }

    /// Follows the peak in decibels: a quick attack and a slower release give the light its breath.
    static func next(level: Double, peak: Float, elapsed: Double) -> Double {
        let decibels = peak > 0 ? 20 * log10(Double(peak)) : -.infinity
        let target = min(1, max(0, (decibels - floor) / (ceiling - floor)))
        let time = target > level ? attack : release
        return level + (target - level) * (1 - exp(-elapsed / time))
    }

    /// How strongly the dot is lit. Quiet sound still shows a faint green.
    static func brightness(_ level: Double) -> Double { pow(min(1, max(0, level)), 0.7) }

    /// The halo fades in over the upper part of the light's range.
    static func glow(_ level: Double) -> Double {
        let x = min(1, max(0, (level - 0.55) / 0.45))
        return x * x * (3 - 2 * x)
    }

    private func render() {
        let glow = Self.glow(level)
        lit.opacity = Float(Self.brightness(level))
        halo.opacity = Float(glow)
        core.opacity = Float(glow * glow)
        let spread = 0.55 + 0.45 * glow
        halo.transform = CATransform3DMakeScale(spread, spread, 1)
        let swell = 1 + 0.15 * glow
        dot.transform = CATransform3DMakeScale(swell, swell, 1)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let elapsed = lastTick.map { link.timestamp - $0 } ?? 0
        lastTick = link.timestamp
        var next = Self.next(level: level, peak: takePeak(), elapsed: elapsed)
        if next < 0.002 { next = 0 }
        if next != level {
            level = next
            withoutAnimation(render)
        }
        if !running && level == 0 {
            link.isPaused = true
            lastTick = nil
        }
    }

    private func withoutAnimation(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}
