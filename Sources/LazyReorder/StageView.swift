import AppKit
import SwiftUI

/// Covers the container and takes no clicks. It takes the picture of an item, moves it with the pointer,
/// tells when the drag is cancelled, and shows the pulse.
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
    let pressWatch = PressWatch()

    /// Scrolls the list while an item is held near an edge.
    private(set) lazy var edges = EdgeScroller(self)

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        edges.stop()
        guard newWindow !== window else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResizeNotification, object: window)
        // The app may keep the list: then nothing of the drag ends by itself.
        otherButtons.keep(false)
        cancelWatch.leftWindow()
        pressWatch.stop()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Not only while an item is held: the press comes before that.
        guard let window else { return }
        pressWatch.start(in: window)
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidResize), name: NSWindow.didResizeNotification, object: window)
    }

    /// Told when the window has another size: its upper left corner may have moved on the screen.
    var windowResized: (() -> Void)?

    @objc private func windowDidResize() { windowResized?() }

    // MARK: The picture of an item

    /// The same area with its edges on whole pixels, so that a picture of it is as sharp as the row.
    func onPixels(_ area: CGRect) -> CGRect { backingAlignedRect(area, options: .alignAllEdgesNearest) }

    /// What the window shows in a part of the container, without the pulse that may still run there.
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
        // Above the pulse of the last drop.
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

    // MARK: The pulse

    #if DEBUG
    /// For a test: the row, the area and the release of each one that was started. A window that is not shown
    /// throws its animations away.
    private(set) var pulses: [(row: CGRect, area: CGRect, release: CFTimeInterval)] = []
    #endif

    /// How wide the band is at first and at the end, in points from the border of the row.
    static let pulseWidth: (first: CGFloat, last: CGFloat) = (2, 12)
    /// Of the band's inner edge, which is the border of the row.
    static let pulseCorner: CGFloat = 6
    static let pulseTime = 0.55
    /// From the release to the end of the pulse, at most.
    static let pulseLimit = 0.7

    /// The band around one row, from its start until it is over or taken away.
    final class Pulse {
        fileprivate let clip: CALayer = StillLayer()
        fileprivate let band: CALayer = StillLayer()

        /// Puts it where the row stands now. No transaction of its own, as for the held picture: it moves in the same
        /// frame as the row.
        func follow(_ row: CGRect, in area: CGRect) {
            // A row is often as wide as the list: at its sides there is room only past the list.
            let seen = area.insetBy(dx: -pulseWidth.last, dy: 0)
            if clip.frame != seen { clip.frame = seen }
            band.position = CGPoint(x: row.midX - seen.minX, y: row.midY - seen.minY)
        }

        func end() { clip.removeFromSuperlayer() }

        #if DEBUG
        /// For a test: what cuts it off, with the band in it.
        var clipLayer: CALayer { clip }
        #endif
    }

    /// A band around a row that grows outward and fades away. The window server draws it: the main thread only starts it.
    /// - Parameters:
    ///   - row: where it stands, also the part of it that is not seen. Only the band's round corners touch those of the row.
    ///   - area: where the list can be seen. The pulse is cut off at its upper and lower edge.
    ///   - start: when the button went up, in seconds of the media clock.
    ///   - over: called when nothing of it is left.
    @discardableResult
    func pulse(around row: CGRect, in area: CGRect?, since start: CFTimeInterval = CACurrentMediaTime(), over: @escaping (Pulse) -> Void = { _ in }) -> Pulse? {
        guard let layer else { return nil }
        let area = area ?? bounds
        #if DEBUG
        pulses.append((row, area, start))
        #endif
        let width = Self.pulseWidth, shown = Pulse(), clip = shown.clip, band = shown.band
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shown.follow(row, in: area)
        clip.masksToBounds = true
        layer.addSublayer(clip)
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                shown.end()
                over(shown)
            }
        }

        // The border of a plain layer lies inside of its bounds. Both grow by the same, so its inner edge stays at the
        // row, and that is no work for the main thread, as a path would be.
        band.borderColor = color(.controlAccentColor)
        // Not seen by itself: only its animation shows it.
        band.opacity = 0
        func box(_ width: CGFloat) -> CGRect { CGRect(x: 0, y: 0, width: row.width + 2 * width, height: row.height + 2 * width) }
        let corner = min(Self.pulseCorner, row.width / 2, row.height / 2)
        let pulse = CAAnimationGroup()
        pulse.animations = [
            Self.change("bounds", from: box(width.first), to: box(width.last)),
            Self.change("borderWidth", from: width.first, to: width.last),
            Self.change("cornerRadius", from: corner + width.first, to: corner + width.last),
            Self.change("opacity", from: 0.75, to: 0),
        ]
        pulse.duration = Self.pulseTime
        pulse.timingFunction = CAMediaTimingFunction(name: .easeOut)
        // From now, so that it is seen at the border. Late, it is under way already: over in time all the same.
        pulse.beginTime = clip.convertTime(min(CACurrentMediaTime(), start + Self.pulseLimit - Self.pulseTime), from: nil)
        band.add(pulse, forKey: "pulse")
        clip.addSublayer(band)
        CATransaction.commit()
        return shown
    }

    private static func change(_ key: String, from first: Any, to last: Any) -> CABasicAnimation {
        let change = CABasicAnimation(keyPath: key)
        change.fromValue = first
        change.toValue = last
        return change
    }

    /// As it looks in this view now, light or dark. A layer does not follow the appearance by itself.
    func color(_ color: NSColor) -> CGColor {
        var seen = color.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance { seen = color.cgColor }
        return seen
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
