import SwiftUI

/// A segmented peak meter for one stem. It redraws on the display's clock, outside SwiftUI updates.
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

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        unlit.mask = segments
        unlit.addSublayer(lit)
        layer?.addSublayer(unlit)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { true }

    // Clicks belong to the slider above.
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
            let rect = CGRect(x: CGFloat(index) * Self.pitch, y: 0, width: Self.segment, height: bounds.height)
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
            lit.frame = CGRect(x: 0, y: 0, width: litWidth(at: level), height: bounds.height)
        }
    }

    /// Rises at once and falls at a steady rate in decibels.
    static func next(level: Double, peak: Float, elapsed: Double) -> Double {
        let decibels = peak > 0 ? 20 * log10(Double(peak)) : -.infinity
        let target = min(1, max(0, 1 - decibels / floor))
        return max(target, level - releasePerSecond * elapsed, 0)
    }

    private var segmentCount: Int { Int((bounds.width + Self.pitch - Self.segment) / Self.pitch) }

    private func litWidth(at level: Double) -> CGFloat {
        CGFloat((level * Double(segmentCount)).rounded(.up)) * Self.pitch
    }

    @objc private func tick(_ link: CADisplayLink) {
        let elapsed = lastTick.map { link.timestamp - $0 } ?? 0
        lastTick = link.timestamp
        let next = Self.next(level: level, peak: takePeak(), elapsed: elapsed)
        if next != level {
            if litWidth(at: next) != litWidth(at: level) { needsDisplay = true }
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
