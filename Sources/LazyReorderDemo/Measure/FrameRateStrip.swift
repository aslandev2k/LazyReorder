import AppKit
import SwiftUI

/// A thin strip at the right edge of the lists that changes at every frame of the display.
///
/// On a still picture the display and the recording slow down, and the first frames after it are not
/// seen. The window server draws the strip: the main thread does nothing for it. The recorder leaves it out.
///
/// Its grays also number the frames, so that a picture tells for which frame it was drawn, see `DropFrames.repeatedFrameTimes`.
struct FrameRateStrip: NSViewRepresentable {
    private static let stripWidth: CGFloat = 3
    /// Points from the right edge that are not looked at. More than the strip: in a picture made smaller
    /// it runs some points into those beside it.
    nonisolated static let excludedEdgeWidth = 16
    /// One for each frame of the display, then from the start again.
    nonisolated static let grayLevels = [0.2, 0.4, 0.6, 0.8]
    /// The pixel of a recorded picture that is read, inside the strip and not at its border.
    nonisolated static let sampledPixel = (fromRight: 2, fromTop: 3)

    /// Which of the grays this one is. None: it is not of the strip.
    /// - Parameter gray: from 0 to 1.
    nonisolated static func grayLevelIndex(of gray: Double) -> Int? { grayLevels.firstIndex { abs($0 - gray) < 0.08 } }

    func makeNSView(context: Context) -> FrameRateStripView { FrameRateStripView() }
    func updateNSView(_ view: FrameRateStripView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: FrameRateStripView, context: Context) -> CGSize? { CGSize(width: Self.stripWidth, height: 8) }
}

final class FrameRateStripView: NSView {
    private let paint = CALayer()
    /// The one that is shown.
    private static weak var shown: FrameRateStripView?

    static func stop() { shown?.paint.removeAllAnimations() }

    init() {
        super.init(frame: .zero)
        // There at once: the layer AppKit makes comes later, and the animation would be lost.
        layer = paint
        wantsLayer = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not made from a file") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        Self.shown = self
        let rate = max(1, window.screen?.maximumFramesPerSecond ?? 120)
        let animation = CAKeyframeAnimation(keyPath: "backgroundColor")
        let levels = FrameRateStrip.grayLevels
        animation.values = levels.map { CGColor(srgbRed: $0, green: $0, blue: $0, alpha: 1) }
        animation.keyTimes = (0...levels.count).map { NSNumber(value: Double($0) / Double(levels.count)) }
        animation.calculationMode = .discrete
        animation.duration = Double(levels.count) / Double(rate)
        animation.repeatCount = .infinity
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: Float(rate), maximum: Float(rate), preferred: Float(rate))
        paint.add(animation, forKey: "beat")
    }
}
