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
                    MainActor.assumeIsolated {
                        self?.listChanged()
                        self?.sizeChanged?()
                    }
                }
            }
        }
    }
    /// Tells that the list has become longer or shorter.
    private var growth: (any NSObjectProtocol)?
    /// Told after it, for the one who has to look for the place again.
    var sizeChanged: (() -> Void)?
    /// The list the item was taken from. It is looked for once in each drag, with the first point.
    private weak var firstList: NSScrollView?
    private var isStarted = false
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

    /// An item is taken here. The first point of a drag calls it too, if nobody did.
    func start(at start: CGPoint, areas: () -> [CGRect]) {
        guard !isStarted else { return }
        isStarted = true
        list = find(at: start, areas: areas())
        firstList = list
    }

    /// An item is held at this point now. Call `listChanged()` after it.
    /// - Parameters:
    ///   - start: where it was taken.
    ///   - areas: where the lists are seen, as their rows say.
    func follow(_ point: CGPoint, from start: CGPoint, areas: () -> [CGRect]) {
        self.start(at: start, areas: areas)
        pointer = point
        if isLost { list = find(at: point, areas: areas()) }
        isInMargin = list.flatMap(visible)?.contains(point) == false
    }

    /// Whether the pointer is not over the list that is known, if there is one: it may have gone, or have moved away.
    var isLost: Bool {
        guard let pointer else { return false }
        guard let list else { return true }
        return visible(list)?.contains(pointer) != true && !(isInMargin && seen(list)?.contains(pointer) == true)
    }

    /// The same point, or the nearest one beside the rows when it is in the margin of the list: rows are
    /// seen there too, but do not say so.
    func inList(_ point: CGPoint) -> CGPoint {
        guard let list, let visible = visible(list), !visible.isEmpty, seen(list)?.contains(point) == true else { return point }
        return CGPoint(x: min(max(point.x, visible.minX), visible.maxX - 0.5), y: min(max(point.y, visible.minY), visible.maxY - 0.5))
    }

    /// Whether the list under the pointer is the one the item was taken from.
    var isInFirstList: Bool { list != nil && list === firstList }

    /// The size of everything the list under the pointer holds, its paddings too. `nil`: there is no list. SwiftUI
    /// tells a view in a list how much of the list is seen, but not how much it holds.
    var contentSize: CGSize? { list?.documentView?.frame.size }

    /// How far a height is below the start of a list, and how high all of that list is. `nil`: there is no list.
    /// - Parameter isFirst: in the list the item was taken from, not in the one under the pointer.
    func depth(of y: CGFloat, isFirst: Bool) -> (depth: CGFloat, height: CGFloat)? {
        guard let stage, let list = isFirst ? firstList : list, let height = list.documentView?.frame.height, height > 0 else { return nil }
        let clip = list.contentView
        return (y - stage.convert(clip.bounds, from: clip).minY + clip.bounds.minY, height)
    }

    /// Where the list under the pointer is seen, with its margins.
    var seenList: CGRect? { list.flatMap(seen) }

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
        firstList = nil
        isStarted = false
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

    /// The list of a drop.
    struct Stand {
        fileprivate let list: NSScrollView
        /// Where it was scrolled to as this was asked.
        let start: CGFloat
        /// Where it is seen, without its margins.
        let visible: CGRect
        /// Where it is scrolled to now.
        var offset: CGFloat { list.contentView.bounds.minY }
    }

    /// The list under the pointer.
    var stand: Stand? {
        list.flatMap { list in visible(list).map { Stand(list: list, start: list.contentView.bounds.minY, visible: $0) } }
    }

    /// Scrolls back toward where the list stood, by the least that shows a row.
    /// - Parameters:
    ///   - height: the row's before the drop. The app may show the item taller or lower from then on.
    ///   - line: where a row of that height would end (down), or any row start (up), if the list stood as before. Never
    ///     further than that: a row that is there was not shifted.
    func show(_ row: CGRect, height: CGFloat, in stand: Stand, isDown: Bool, line: CGFloat) {
        guard let visible = visible(stand.list) else { return }
        // Whole pixels, so that the rows stay as sharp as they are.
        func whole(_ way: CGFloat) -> CGFloat { max(0, (way / pixel).rounded(.up) * pixel) }
        let way = isDown
            ? min(whole(row.maxY - visible.maxY), max(0, row.minY + height - line))
            : -min(whole(visible.minY - row.minY), max(0, line - row.minY))
        scroll(stand.list, by: way)
    }

    /// Scrolls so that the item of a drop is seen, as ``LandingScroll`` says, and not past the start or end of the list.
    /// - Returns: whether it scrolled.
    @discardableResult func show(_ item: CGRect, place: CGFloat?, in stand: Stand) -> Bool {
        guard let visible = visible(stand.list), let seen = seen(stand.list) else { return false }
        let way = LandingScroll.way(item: item, visible: visible, seen: seen, place: place), clip = stand.list.contentView
        // Nearly every drop: the list is not even asked where it ends.
        guard way != 0 else { return false }
        // Whole pixels, the further ones.
        let points = (way / pixel).rounded(.awayFromZero) * pixel
        let end = clip.constrainBoundsRect(clip.bounds.offsetBy(dx: 0, dy: points)).minY - clip.bounds.minY
        // Never the other way round, when the list stands past its end as it is.
        return scroll(stand.list, by: min(max(end, min(points, 0)), max(points, 0)))
    }

    /// Scrolls by the least that shows all of a row, or the start of one that is higher than the list.
    func show(_ row: CGRect, in stand: Stand) {
        guard let visible = visible(stand.list) else { return }
        let above = row.minY - visible.minY, below = row.maxY - visible.maxY
        if above < 0 { scroll(stand.list, by: (above / pixel).rounded(.down) * pixel) }
        else if below > 0 { scroll(stand.list, by: (min(above, below) / pixel).rounded(.up) * pixel) }
    }

    @discardableResult private func scroll(_ list: NSScrollView, by way: CGFloat) -> Bool {
        guard abs(way) > pixel / 2 else { return false }
        let clip = list.contentView
        clip.scroll(to: CGPoint(x: clip.bounds.minX, y: clip.bounds.minY + way))
        list.reflectScrolledClipView(clip)
        return true
    }
}
