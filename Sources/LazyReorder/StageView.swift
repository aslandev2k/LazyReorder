import AppKit
import SwiftUI

/// Covers the container and takes no clicks. It takes the picture of an item, moves it with the pointer,
/// tells when the drag is cancelled, and shows the ripple.
final class StageView: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not made from a file") }

    let otherButtons = OtherButtons()

    /// Scrolls the list while an item is held near an edge.
    private(set) lazy var edges = EdgeScroller(self)

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        edges.stop()
        guard newWindow !== window else { return }
        // The app may keep the list: then nothing of the drag ends by itself.
        otherButtons.keep(false)
        cancelWatch.leftWindow()
    }

    // MARK: The picture of an item

    /// The same area with its edges on whole pixels, so that a picture of it is as sharp as the row.
    func onPixels(_ area: CGRect) -> CGRect { backingAlignedRect(area, options: .alignAllEdgesNearest) }

    /// What the window shows in a part of the container, without the ripple that may still run there.
    func picture(of area: CGRect) -> CGImage? {
        guard let window, let content = window.contentView, area.width >= 1, area.height >= 1 else { return nil }
        if let root = content.layer {
            let top = content.convertToLayer(content.convert(CGPoint(x: area.minX, y: area.minY), from: self))
            let bottom = content.convertToLayer(content.convert(CGPoint(x: area.maxX, y: area.maxY), from: self))
            let place = CGRect(x: min(top.x, bottom.x), y: min(top.y, bottom.y), width: abs(bottom.x - top.x), height: abs(bottom.y - top.y))
            if let image = LayerPicture.take(
                of: place, in: root, without: layer, isTopLow: top.y < bottom.y, scale: window.backingScaleFactor, space: window.colorSpace?.cgColorSpace
            ) { return image }
        }
        return slowPicture(of: area, in: content)
    }

    /// A window whose content has no layer of its own. AppKit draws all of the window for it.
    private func slowPicture(of area: CGRect, in content: NSView) -> CGImage? {
        let place = content.convert(area, from: self)
        guard let picture = content.bitmapImageRepForCachingDisplay(in: place) else { return nil }
        let wasHidden = isHidden
        isHidden = true
        defer { isHidden = wasHidden }
        content.cacheDisplay(in: place, to: picture)
        return picture.cgImage
    }

    /// A layer that never animates by itself. So it needs no transaction of its own: that could reach the
    /// screen before SwiftUI's changes of the same turn, and the item would be gone for a frame.
    private nonisolated final class StillLayer: CALayer {
        override func action(forKey event: String) -> (any CAAction)? { nil }
    }

    /// The picture that follows the pointer. A layer, so that a pointer move is no work for SwiftUI.
    private let held: CALayer = StillLayer()

    /// - Parameter place: from the top left corner of the container.
    func show(_ image: CGImage, at place: CGRect) {
        held.contents = image
        held.contentsGravity = .resize
        held.frame = place
        // Above the ripple of the last drop.
        held.zPosition = 1
        if held.superlayer == nil { layer?.addSublayer(held) }
    }

    func movePicture(to corner: CGPoint) {
        held.frame.origin = onPixels(CGRect(origin: corner, size: held.frame.size)).origin
    }

    func hidePicture() {
        guard held.superlayer != nil else { return }
        held.removeFromSuperlayer()
        held.contents = nil
    }

    #if DEBUG
    /// For a test: the layer of the picture, while one is shown.
    var heldLayer: CALayer? { held.superlayer == nil ? nil : held }
    /// For a test: the picture that is shown.
    var heldImage: CGImage? { heldLayer?.contents.flatMap { CFGetTypeID($0 as CFTypeRef) == CGImage.typeID ? ($0 as! CGImage) : nil } }
    #endif

    // MARK: What cancels a drag

    let cancelWatch = CancelWatch()

    /// Until `stopWatching()`, or until it was called once. The rest of an Esc that cancelled is still kept from the app.
    func watchForCancel(_ onCancel: @escaping () -> Void) {
        if let window { cancelWatch.start(in: window, onCancel: onCancel) }
    }

    func stopWatching() { cancelWatch.stop() }

    /// An Esc pressed right before the release counts, too.
    func lookForCancel() { cancelWatch.look() }

    #if DEBUG
    /// For a test: whether it listens for what cancels the drag.
    var isWatching: Bool { cancelWatch.isOn }
    /// For a test: whether anything of it is still there, also for the rest of an Esc.
    var isListening: Bool { cancelWatch.isListening }
    #endif

    // MARK: The ripple

    #if DEBUG
    /// For a test: how many were started. A window that is not shown throws its animations away.
    private(set) var ripples = 0
    #endif

    /// How far a ring gets, in points from the pointer.
    static let rippleRadius: CGFloat = 160
    private static let ringTime = 0.46
    private static let ringDelay = 0.08
    private static let ringCount = 3
    /// From the release to the end of the last ring.
    static let rippleTime = ringTime + ringDelay * Double(ringCount - 1)

    /// Rings that spread from a point, drawn by the window server: the main thread only starts them.
    /// - Parameters:
    ///   - area: where the list can be seen. The rings are cut off at its edge.
    ///   - start: when the button went up, in seconds of the media clock.
    func ripple(at point: CGPoint, in area: CGRect?, since start: CFTimeInterval = CACurrentMediaTime()) {
        guard let layer else { return }
        #if DEBUG
        ripples += 1
        #endif
        let area = area ?? bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let water = CALayer()
        water.frame = area
        water.masksToBounds = true
        layer.addSublayer(water)
        // Runs when the last ring is over.
        CATransaction.setCompletionBlock { MainActor.assumeIsolated { water.removeFromSuperlayer() } }
        let now = water.convertTime(start, from: nil)
        for number in 0..<Self.ringCount {
            let ring = Self.ring()
            ring.position = CGPoint(x: point.x - area.minX, y: point.y - area.minY)
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.04
            grow.toValue = 1
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.8 / Double(number + 1)
            fade.toValue = 0
            let both = CAAnimationGroup()
            both.animations = [grow, fade]
            both.duration = Self.ringTime
            both.beginTime = now + Self.ringDelay * Double(number)
            both.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ring.add(both, forKey: "ripple")
            water.addSublayer(ring)
        }
        CATransaction.commit()
    }

    /// A light crest with a dark edge, so that it is seen on light and on dark rows. Not seen by itself:
    /// only its animation shows it.
    private static func ring() -> CALayer {
        let ring = CALayer()
        ring.opacity = 0
        for (inset, width, color) in [(0.0, 5.0, CGColor(gray: 0, alpha: 0.22)), (2.0, 2.5, CGColor(gray: 1, alpha: 0.9))] {
            let radius = rippleRadius - 3 - inset
            let line = CAShapeLayer()
            line.path = CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2), transform: nil)
            line.fillColor = nil
            line.strokeColor = color
            line.lineWidth = width
            ring.addSublayer(line)
        }
        return ring
    }
}

/// Puts the stage into the container and tells who it is.
struct Stage: NSViewRepresentable {
    let found: (StageView) -> Void

    func makeNSView(context: Context) -> StageView {
        let view = StageView()
        found(view)
        return view
    }

    func updateNSView(_ view: StageView, context: Context) {}
}
