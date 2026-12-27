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
    /// Told when the list has stopped scrolling by itself.
    var rested: (() -> Void)?
    /// Where the headings of all lists stand now: what lies under one is not seen after a drop.
    var headings: () -> [HeadingFrame] = { [] }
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

    /// The list under the pointer.
    var current: NSScrollView? { list }

    /// An item is taken here. The first point of a drag calls it too, if nobody did.
    func start(at start: CGPoint, areas: () -> [CGRect]) {
        guard !isStarted else { return }
        isStarted = true
        list = find(at: start, areas: areas())
        firstList = list
        // A press there is not a list that is lost.
        isInMargin = list.flatMap(visible)?.contains(start) == false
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

    /// How far a list is seen above and below where its rows say: in its margins, as far as nothing lies over them.
    struct Margins {
        var above: CGFloat = 0, below: CGFloat = 0

        /// All that is seen of the rows of a list that says it is seen here.
        func around(_ area: CGRect) -> CGRect { CGRect(x: area.minX, y: area.minY - above, width: area.width, height: area.height + above + below) }
    }

    /// Whether a row that says its list is seen here is in the list under the pointer.
    func isList(of area: CGRect) -> Bool { list.flatMap(visible).map { Self.isSame($0, area) } == true }

    /// The margins of the list of a drop that the pulse around its item's row reaches into, as far as nothing lies over
    /// them. One it does not reach into counts as none, so that nothing is asked about it.
    /// - Parameters:
    ///   - area: where a row says that its list is seen.
    ///   - stand: the list of the drop.
    ///   - row: that row, across which it is looked.
    ///   - areas: where the lists are seen, as their rows say.
    /// - Returns: `nil` when that list is not the row's.
    func margins(for area: CGRect, in stand: Stand, across row: CGRect, areas: [CGRect]) -> Margins? {
        guard let visible = visible(stand.list), Self.isSame(area, visible), let all = seen(stand.list) else { return nil }
        let isSeen = onTop(stand.list, across: row, in: visible, areas: areas), band = row.insetBy(dx: 0, dy: -StageView.pulseWidth.last)
        return Margins(
            above: band.minY < visible.minY ? visible.minY - Self.reach(from: visible.minY, to: min(all.minY, visible.minY), isSeen: isSeen) : 0,
            below: band.maxY > visible.maxY ? Self.reach(from: visible.maxY, to: max(all.maxY, visible.maxY), isSeen: isSeen) - visible.maxY : 0
        )
    }

    /// The part of a row that is seen around the point where it was pressed: also what lies in a margin of its list, up to
    /// what lies over that. Where the list is not on top all across the row at the point's height, also one between the
    /// margins, it is followed under the point alone, so what floats beside the point may be in the picture, as it can be
    /// for a row between the margins.
    /// - Parameters:
    ///   - area: where the row says that its list is seen.
    ///   - areas: where the lists are seen, as their rows say.
    /// - Returns: `nil` when the list under the pointer is not the row's, the point is not on what is seen of it, or the
    ///   row reaches into no margin, as one that is only cut off in a list with none: then nothing is asked of the window.
    func part(of row: CGRect, around point: CGPoint, in area: CGRect, areas: [CGRect]) -> CGRect? {
        guard let list, let visible = visible(list), Self.isSame(area, visible), let all = seen(list) else { return nil }
        let top = max(row.minY, all.minY), bottom = min(row.maxY, all.maxY)
        guard top <= point.y, point.y <= bottom, top < visible.minY - 0.5 || bottom > visible.maxY + 0.5 else { return nil }
        let height = top...bottom, between = visible.minY...visible.maxY
        // Decided once, where it was pressed: all across, or under the point alone.
        let across = onTop(list, across: row, in: visible, areas: areas)
        let isSeen = across(point.y) ? across : { self.find(at: CGPoint(x: point.x, y: $0), areas: areas) === list }
        // At the point's own height it is not asked again.
        guard let part = Self.part(of: height, around: point.y, between: between, isSeen: { $0 == point.y || isSeen($0) }) else { return nil }
        // Across it is as its row says: rows lie between the margins at the sides.
        let left = max(row.minX, visible.minX), right = min(row.maxX, visible.maxX)
        return CGRect(x: left, y: part.lowerBound, width: max(0, right - left), height: part.upperBound - part.lowerBound)
    }

    /// Whether a list is on top at a height all across a row. It is asked from a little inside its left to a little inside
    /// its right, in steps of at most 24 points, at no more than 24 places, so in wider steps across a wide row, and no
    /// further than the first where something else is on top. So what is narrower than a step can be missed, and what is
    /// lower than 8 points between the heights that ``reach(from:to:isSeen:)`` looks at, more in a margin over 128 points.
    private func onTop(_ list: NSScrollView, across row: CGRect, in visible: CGRect, areas: [CGRect]) -> (CGFloat) -> Bool {
        let left = max(row.minX, visible.minX), right = min(row.maxX, visible.maxX), inside = min(16, max(0, right - left) / 4)
        let first = left + inside, length = max(0, right - left - 2 * inside)
        let steps = max(1, min(23, Int((length / 24).rounded(.up))))
        return { y in
            (0...steps).allSatisfy { self.find(at: CGPoint(x: first + length * CGFloat($0) / CGFloat(steps), y: y), areas: areas) === list }
        }
    }

    /// The part of a row that is seen around one height of it. Between the margins of its list all of it is. In a margin it
    /// goes as far as nothing lies over the list.
    /// - Parameters:
    ///   - row: from its upper to its lower edge, as far as the list goes.
    ///   - y: a height of the row, where it was pressed.
    ///   - between: the heights between the margins.
    ///   - isSeen: whether the list is on top at a height. Asked only in a margin.
    /// - Returns: `nil` when `y` is in a margin and something lies over the list there. What is found has `y` in it.
    nonisolated static func part(
        of row: ClosedRange<CGFloat>, around y: CGFloat, between: ClosedRange<CGFloat>, isSeen: (CGFloat) -> Bool
    ) -> ClosedRange<CGFloat>? {
        if y < between.lowerBound || y >= between.upperBound, !isSeen(y) { return nil }
        /// Toward one end of the row: through a margin it starts in, across what is between them, into the other one.
        func end(_ end: CGFloat, way: CGFloat) -> CGFloat {
            // The edges of the part between the margins, first and last on this way.
            let first = way < 0 ? between.upperBound : between.lowerBound, last = way < 0 ? between.lowerBound : between.upperBound
            var from = y
            if (first - from) * way > 0 {
                let edge = way < 0 ? max(end, first) : min(end, first)
                let reached = reach(from: from, to: edge, isSeen: isSeen)
                guard reached == edge, (end - first) * way > 0 else { return reached }
                from = first
            }
            guard (end - last) * way > 0 else { return end }
            return reach(from: way < 0 ? min(from, last) : max(from, last), to: end, isSeen: isSeen)
        }
        return end(row.lowerBound, way: -1)...end(row.upperBound, way: 1)
    }

    /// How far a list is seen from one height toward another: up to the first thing that lies over it. It is looked at in
    /// steps of at most 8 points, wider ones where there would be more than 16, and the edge of a thing is then halved in on.
    /// - Parameters:
    ///   - near: it is seen up to here.
    ///   - far: where to stop.
    ///   - isSeen: whether it is on top at a height.
    nonisolated static func reach(from near: CGFloat, to far: CGFloat, isSeen: (CGFloat) -> Bool) -> CGFloat {
        let length = abs(far - near), way: CGFloat = far > near ? 1 : -1
        // Too little to matter, as where there is no margin.
        guard length > 0.5 else { return far }
        // Asked right inside of what was gone: an edge of the list itself is outside at one side.
        func isFree(_ y: CGFloat) -> Bool { isSeen(y - way * 0.25) }
        let steps = min(16, Int((length / 8).rounded(.up)))
        var seen = near
        for step in 1...steps {
            let next = step == steps ? far : near + way * length * CGFloat(step) / CGFloat(steps)
            if isFree(next) {
                seen = next
                continue
            }
            var covered = next
            while abs(covered - seen) > 0.25 {
                let middle = (seen + covered) / 2
                if isFree(middle) { seen = middle } else { covered = middle }
            }
            return seen
        }
        return far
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
        firstList = nil
        isStarted = false
        isInMargin = false
    }

    private func rest() {
        let ran = link != nil
        link?.invalidate()
        link = nil
        lastFrame = nil
        idleSteps = 0
        rule = EdgeScroll()
        if ran { rested?() }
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
    var stand: Stand? { list.flatMap(stand(of:)) }

    /// `nil`: it is not in the window any more.
    func stand(of list: NSScrollView) -> Stand? {
        visible(list).map { Stand(list: list, start: list.contentView.bounds.minY, visible: $0) }
    }

    /// Scrolls the list of a drop by about so far, to a whole pixel and not past its start or end. No row need be built
    /// there.
    /// - Returns: whether it scrolled.
    @discardableResult func scroll(_ stand: Stand, by way: CGFloat) -> Bool {
        let clip = stand.list.contentView, points = (way / pixel).rounded() * pixel
        return scroll(stand.list, by: clip.constrainBoundsRect(clip.bounds.offsetBy(dx: 0, dy: points)).minY - clip.bounds.minY)
    }

    /// Which end of all it holds the list of a drop stands at: -1 its start, 1 its end. `nil`: neither.
    func end(of stand: Stand) -> Int? {
        left(in: stand.list, isUp: true) <= 1 ? -1 : left(in: stand.list, isUp: false) <= 1 ? 1 : nil
    }

    /// Where the list of a drop is seen now, without its margins: the app may have put a bar beside it since the release.
    func area(of stand: Stand) -> CGRect? { visible(stand.list) }

    /// The height of all the list of a drop holds, as SwiftUI guesses it now.
    func height(of stand: Stand) -> CGFloat { stand.list.documentView?.frame.height ?? 0 }

    /// Where the list of a drop can be seen, without its margins and below the headings at its upper edge. Asked for
    /// each time: after a scroll another heading may be there.
    private func open(_ list: NSScrollView) -> CGRect? { visible(list).map { HeadingCover.cut($0, of: $0, under: headings()) } }

    /// Scrolls back toward where the list stood, by the least that shows a row.
    /// - Parameters:
    ///   - height: the row's before the drop. The app may show the item taller or lower from then on.
    ///   - line: where a row of that height would end (down), or any row start (up), if the list stood as before. Never
    ///     further than that: a row that is there was not shifted.
    func show(_ row: CGRect, height: CGFloat, in stand: Stand, isDown: Bool, line: CGFloat) {
        guard let visible = open(stand.list) else { return }
        // Whole pixels, so that the rows stay as sharp as they are.
        func whole(_ way: CGFloat) -> CGFloat { max(0, (way / pixel).rounded(.up) * pixel) }
        let way = isDown
            ? min(whole(row.maxY - visible.maxY), max(0, row.minY + height - line))
            : -min(whole(visible.minY - row.minY), max(0, line - row.minY))
        scroll(stand.list, by: way)
    }

    /// Scrolls so that the item of a drop is seen, as ``LandingScroll`` says, and not past the start or end of the list.
    /// - Parameter own: what is shown, when it is a heading: it does not lie over itself.
    /// - Returns: whether it scrolled.
    @discardableResult func show(_ item: CGRect, place: CGFloat?, in stand: Stand, without own: CGRect? = nil) -> Bool {
        guard let whole = visible(stand.list), let all = seen(stand.list) else { return false }
        let headings = headings().filter { $0.frame != own }
        let visible = HeadingCover.cut(whole, of: whole, under: headings), seen = HeadingCover.cut(all, of: whole, under: headings)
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
        guard let visible = open(stand.list) else { return }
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
