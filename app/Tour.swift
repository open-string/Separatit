import SwiftUI

/// The stops of the first-run guide. They follow the "How it works" story on the website.
enum TourStep: Int, CaseIterable {
    case source, separate, vocals, drums, jam

    /// Set once the guide is finished or skipped. Help > Quick Tour clears it, which shows the guide again.
    static let finishedKey = "finishedTour"

    /// The step that points at this stem's mute button, if there is one.
    init?(muting stem: Stem) {
        switch stem {
        case .vocals: self = .vocals
        case .drums: self = .drums
        case .bass, .other: return nil
        }
    }
}

/// Where each step's control sits in the window.
struct TourTargets: PreferenceKey {
    static let defaultValue: [TourStep: Anchor<CGRect>] = [:]

    static func reduce(value: inout [TourStep: Anchor<CGRect>], nextValue: () -> [TourStep: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks the control that a step of the guide points at.
    func tourTarget(_ step: TourStep?) -> some View {
        anchorPreference(key: TourTargets.self, value: .bounds) { anchor in step.map { [$0: anchor] } ?? [:] }
    }
}

/// Dims the mixer except for one control at a time, with a card beside it that says what the control is for.
/// The control stays live. Using it moves the guide on, and so does Next.
struct Tour: View {
    @ObservedObject var model: MixerModel
    let language: AppLanguage
    let targets: [TourStep: Anchor<CGRect>]
    let finish: () -> Void

    @State private var step = TourStep.source
    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let cardWidth: CGFloat = 284

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let control = targets[step].map { proxy[$0] } ?? CGRect(x: size.width / 2, y: size.height / 3, width: 0, height: 0)
            // A round button gets a circle. A name gets a capsule with room at its ends.
            let gap = control.insetBy(dx: control.width > 40 ? -8 : -6, dy: -6)
            // The card goes on the side of the control that has more room.
            let below = gap.midY < size.height / 2
            let x = min(max(gap.midX - Self.cardWidth / 2, 16), size.width - Self.cardWidth - 16)
            ZStack {
                Spotlight(gap: gap)
                    .fill(.black.opacity(0.45))
                    .allowsHitTesting(false)
                blockers(around: gap, in: size)
                ring(gap)
                card(caret: min(max(gap.midX - x, 24), Self.cardWidth - 24), below: below)
                    .alignmentGuide(.leading) { _ in -x }
                    .alignmentGuide(.top) { below ? -(gap.maxY + 14) : $0.height - (gap.minY - 14) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        // The dimming covers the title bar too.
        .ignoresSafeArea()
        .onChange(of: actions) { old, new in
            if old[step.rawValue] != new[step.rawValue] { advance() }
        }
    }

    /// What each step's control changes, in the order of the steps.
    private var actions: [AnyHashable] {
        [model.sourceID ?? 0, model.enabled, model.levels[Stem.vocals.rawValue].muted,
         model.levels[Stem.drums.rawValue].muted, model.practiceEnabled]
    }

    private func advance() {
        guard let next = TourStep(rawValue: step.rawValue + 1) else { return finish() }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { step = next }
    }

    /// Catch clicks everywhere but the control. SwiftUI on macOS catches clicks in the hole of a content shape too,
    /// so the dimming can't do it: four rectangles around the control do.
    private func blockers(around gap: CGRect, in size: CGSize) -> some View {
        let sides = [
            CGRect(x: 0, y: 0, width: size.width, height: gap.minY),
            CGRect(x: 0, y: gap.maxY, width: size.width, height: size.height - gap.maxY),
            CGRect(x: 0, y: gap.minY, width: gap.minX, height: gap.height),
            CGRect(x: gap.maxX, y: gap.minY, width: size.width - gap.maxX, height: gap.height),
        ]
        return ForEach(sides.indices, id: \.self) { index in
            let side = sides[index]
            Color.clear
                .frame(width: max(side.width, 0), height: max(side.height, 0))
                .contentShape(.rect)
                .position(x: side.midX, y: side.midY)
        }
        .accessibilityHidden(true)
    }

    /// A green outline around the control, and a second one that spreads and fades to catch the eye.
    private func ring(_ gap: CGRect) -> some View {
        ZStack {
            Capsule().strokeBorder(lineWidth: 2)
            if !reduceMotion {
                Capsule().stroke(lineWidth: 2)
                    .padding(pulsing ? -10 : 0)
                    .opacity(pulsing ? 0 : 1)
                    .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false), value: pulsing)
                    .onAppear { pulsing = true }
            }
        }
        .foregroundStyle(Color(Palette.accent))
        .frame(width: gap.width, height: gap.height)
        .position(x: gap.midX, y: gap.midY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func card(caret: CGFloat, below: Bool) -> some View {
        let last = step == TourStep.allCases.last
        return VStack(alignment: .leading, spacing: 6) {
            Text(text("title"))
                .font(.system(size: 15, weight: .semibold))
            Text(text("body"))
                .font(.system(size: 12))
                .foregroundStyle(Color(Palette.secondary))
            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    ForEach(TourStep.allCases, id: \.self) { stop in
                        Circle()
                            .fill(Color(stop.rawValue <= step.rawValue ? Palette.ink : Palette.track))
                            .frame(width: 5, height: 5)
                    }
                }
                .accessibilityHidden(true)
                Spacer()
                if !last {
                    Button(language.practiceText("tour.skip"), action: finish)
                        .buttonStyle(.plain)
                        .foregroundStyle(Color(Palette.secondary))
                        .keyboardShortcut(.cancelAction)
                }
                Button(action: advance) {
                    Text(language.practiceText(last ? "tour.done" : "tour.next"))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(height: 24)
                        .background(Color(Palette.accent), in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.top, 8)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Color(Palette.ink))
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
        .frame(width: Self.cardWidth, alignment: .leading)
        .background {
            // The card and the corner that points at the control cast one shadow.
            ZStack(alignment: below ? .topLeading : .bottomLeading) {
                RoundedRectangle(cornerRadius: 12)
                RoundedRectangle(cornerRadius: 2)
                    .frame(width: 14, height: 14)
                    .rotationEffect(.degrees(45))
                    .offset(x: caret - 7, y: below ? -6 : 6)
            }
            .foregroundStyle(Color(Palette.card))
            .compositingGroup()
            .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
        }
    }

    private func text(_ part: String) -> String {
        // Without process taps there is nothing to choose: the source is always the system output.
        if step == .source && part == "body" && !CaptureSource.supportsProcessTaps {
            return language.practiceText("systemAudioOnly")
        }
        return language.practiceText("tour.\(step).\(part)")
    }
}

/// The whole window but for a capsule around one control.
private struct Spotlight: Shape {
    var gap: CGRect

    var animatableData: CGRect.AnimatableData {
        get { gap.animatableData }
        set { gap.animatableData = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path(rect).subtracting(Capsule().path(in: gap))
    }
}
