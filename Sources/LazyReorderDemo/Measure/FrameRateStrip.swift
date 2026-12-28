import AppKit
import SwiftUI

/// A thin strip at the right edge of the lists that changes at every frame of the display.
///
/// On a still picture the display and the recording slow down, and the first frames after it are not
/// seen. The window server draws the strip: the main thread does nothing for it. The recorder leaves it out.
struct FrameRateStrip: NSViewRepresentable {
    private static let stripWidth: CGFloat = 3
    /// Points from the right edge that are not looked at. More than the strip: in a picture made smaller
    /// it runs some points into those beside it.
    nonisolated static let excludedEdgeWidth = 16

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
        animation.values = [CGColor(gray: 0.2, alpha: 1), CGColor(gray: 0.8, alpha: 1)]
        animation.keyTimes = [0, 0.5, 1]
        animation.calculationMode = .discrete
        animation.duration = 2 / Double(rate)
        animation.repeatCount = .infinity
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: Float(rate), maximum: Float(rate), preferred: Float(rate))
        paint.add(animation, forKey: "beat")
    }
}
