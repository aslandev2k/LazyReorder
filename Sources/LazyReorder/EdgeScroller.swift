import AppKit

/// Scrolls the list under the pointer while an item is held near its top or bottom edge.
///
/// It asks the window which view is under the pointer and takes the scroll view around it, as AppKit
/// tells it for any view. Where there is none, nothing scrolls by itself and all else works.
final class EdgeScroller: NSObject {
    /// Covers the container. All points here are counted from its top left corner.
    private weak var stage: NSView?
    private weak var list: NSScrollView? {
        didSet {
            guard list !== oldValue else { return }
            // Another list does not start at the speed of the last one.
            rule = EdgeScroll()
            if let growth { NotificationCenter.default.removeObserver(growth) }
            growth = list?.documentView.map { document in
                NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: document, queue: nil) { [weak self] _ in
                    MainActor.assumeIsolated { self?.listChanged() }
                }
            }
        }
    }
    /// Tells that the list has become longer or shorter.
    private var growth: (any NSObjectProtocol)?
    private var pointer: CGPoint?
    /// Whether the pointer is in the margin of the list, beside the part its rows call visible.
    private var isInMargin = false
    /// Whether the app has turned scrolling off.
    var isLocked = false
    private var rule = EdgeScroll()
    /// Runs only while there is something to scroll.
    private var link: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    /// Steps since there was something left to scroll.
    private var idleSteps = 0
    /// The end of a lazy list can move a little further when its last rows are built.
    private static let mostIdleSteps = 12

    #if DEBUG
    /// How often the window was asked what is under the pointer: a test counts it.
    private(set) var searches = 0
    #endif

    init(_ stage: NSView) { self.stage = stage }

    var isRunning: Bool { link != nil }

    /// An item is held at this point now. Call `listChanged()` after it.
    /// - Parameter areas: where the lists are seen, as their rows say.
    func follow(_ point: CGPoint, areas: () -> [CGRect]) {
        pointer = point
        let isSame = list.map { list in visible(list)?.contains(point) == true || isInMargin && seen(list)?.contains(point) == true }
        if isSame != true { list = find(at: point, areas: areas()) }
        isInMargin = list.flatMap(visible)?.contains(point) == false
    }

    /// The same point, or the nearest one beside the rows when it is in the margin of the list: rows are
    /// seen there too, but do not say so.
    func inList(_ point: CGPoint) -> CGPoint {
        guard let list, let visible = visible(list), !visible.isEmpty, seen(list)?.contains(point) == true else { return point }
        return CGPoint(x: min(max(point.x, visible.minX), visible.maxX - 0.5), y: min(max(point.y, visible.minY), visible.maxY - 0.5))
    }

    /// The pointer stands still, but the list may have more to scroll than before.
    func listChanged() {
        guard link == nil, !isLocked, let stage, let pointer, let list, let visible = visible(list) else { return }
        let pull = EdgeScroll.pull(at: inList(pointer), in: visible)
        guard pull != 0, left(in: list, isUp: pull < 0) > 0 else { return }
        let link = stage.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    /// Nothing is held any more.
    func stop() {
        rest()
        pointer = nil
        list = nil
        isInMargin = false
    }

    private func rest() {
        link?.invalidate()
        link = nil
        lastFrame = nil
        idleSteps = 0
        rule = EdgeScroll()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let frame = link.targetTimestamp
        step(seconds: lastFrame.map { frame - $0 } ?? link.duration)
        lastFrame = frame
    }

    /// One step, for one frame.
    /// - Parameter seconds: since the last one.
    func step(seconds: Double) {
        guard let held = pointer, !isLocked, let list, let visible = visible(list) else { return rest() }
        let pointer = inList(held), pull = EdgeScroll.pull(at: pointer, in: visible), left = left(in: list, isUp: pull < 0)
        guard pull != 0, idleSteps < Self.mostIdleSteps else { return rest() }
        idleSteps = left > 0 ? 0 : idleSteps + 1
        let points = rule.step(at: pointer, in: visible, seconds: seconds, pixel: pixel)
        guard points != 0, left > 0 else { return }
        let clip = list.contentView
        clip.scroll(to: CGPoint(x: clip.bounds.minX, y: clip.bounds.minY + max(-left, min(left, points))))
        list.reflectScrolledClipView(clip)
    }

    private var pixel: CGFloat { 1 / max(1, stage?.window?.backingScaleFactor ?? 1) }

    /// How many points the list can still scroll. 0: less than half a pixel.
    private func left(in list: NSScrollView, isUp: Bool) -> CGFloat {
        let clip = list.contentView, now = clip.bounds, far = list.documentView?.frame.height ?? 0
        let end = clip.constrainBoundsRect(now.offsetBy(dx: 0, dy: isUp ? -far : far)).minY
        let left = isUp ? now.minY - end : end - now.minY
        return left > pixel / 2 ? left : 0
    }

    /// Where the rows of a list say that it is seen: not under a toolbar, and without its margins.
    /// - Returns: `nil` when it is not in the window any more.
    private func visible(_ list: NSScrollView) -> CGRect? { area(of: list, without: list.contentInsets) }

    /// The same with its margins.
    private func seen(_ list: NSScrollView) -> CGRect? {
        stage.flatMap { area(of: list, without: list.safeAreaInsets)?.intersection($0.bounds) }
    }

    private func area(of list: NSScrollView, without covered: NSEdgeInsets) -> CGRect? {
        guard let stage, let window = stage.window, list.window === window else { return nil }
        let all = stage.convert(list.contentView.bounds, from: list.contentView)
        return CGRect(
            x: all.minX + covered.left, y: all.minY + covered.top,
            width: max(0, all.width - covered.left - covered.right), height: max(0, all.height - covered.top - covered.bottom)
        )
    }

    /// The scroll view under a point that shows what the rows say. A row may have one of its own in it, such
    /// as a text of many lines, and the container may lie in one: neither is the list's.
    private func find(at point: CGPoint, areas: [CGRect]) -> NSScrollView? {
        guard let stage, stage.bounds.contains(point), let content = stage.window?.contentView else { return nil }
        #if DEBUG
        searches += 1
        #endif
        let hit = content.hitTest(stage.convert(point, to: content.superview))
        var next = (hit as? NSScrollView) ?? hit?.enclosingScrollView
        while let one = next, !stage.isDescendant(of: one) {
            if let visible = visible(one), areas.contains(where: { Self.isSame($0, visible) }) { return seen(one)?.contains(point) == true ? one : nil }
            next = one.enclosingScrollView
        }
        return nil
    }

    private static func isSame(_ one: CGRect, _ other: CGRect) -> Bool {
        abs(one.minX - other.minX) <= 1 && abs(one.minY - other.minY) <= 1 && abs(one.maxX - other.maxX) <= 1 && abs(one.maxY - other.maxY) <= 1
    }

    // MARK: After a drop

    /// Where a list stood.
    struct Stand {
        fileprivate let list: NSScrollView
        fileprivate let place: CGFloat
    }

    /// The list under the pointer, as it stands now.
    var stand: Stand? { list.map { Stand(list: $0, place: $0.contentView.bounds.minY) } }

    /// Whether the list stands somewhere else by now.
    ///
    /// Its offset says no more than that, not even which way: SwiftUI guesses the heights of what is not built,
    /// and with another guess the offset is another one with the same rows in view.
    func hasLeft(_ stand: Stand) -> Bool {
        abs(stand.place - stand.list.contentView.bounds.minY) > pixel / 2
    }

    /// Scrolls back toward where the list stood, by the least that shows a row.
    /// - Parameter line: where the row would end (down) or start (up) if the list stood as before. Never further than that.
    func show(_ row: CGRect, in stand: Stand, isDown: Bool, line: CGFloat) {
        guard let visible = visible(stand.list) else { return }
        // Whole pixels, so that the rows stay as sharp as they are.
        func whole(_ way: CGFloat) -> CGFloat { max(0, (way / pixel).rounded(.up) * pixel) }
        let way = isDown
            ? min(whole(row.maxY - visible.maxY), max(0, row.maxY - line))
            : -min(whole(visible.minY - row.minY), max(0, line - row.minY))
        guard abs(way) > pixel / 2 else { return }
        let clip = stand.list.contentView
        clip.scroll(to: CGPoint(x: clip.bounds.minX, y: clip.bounds.minY + way))
        stand.list.reflectScrolledClipView(clip)
    }
}
