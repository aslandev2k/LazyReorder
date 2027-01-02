import AppKit

/// Scrolls the list under the pointer while an item is held near its top or bottom edge, in a horizontal list its left or
/// right one.
///
/// It asks the window which view is under the pointer and takes the scroll view around it, as AppKit
/// tells it for any view. Where there is none, nothing scrolls by itself and all else works.
final class EdgeScroller: NSObject {
    /// Covers the container. All points and areas here are counted from its top left corner, in list space: see
    /// `ListDirection`. So what is read of the overlay and of a scroll view is turned, and so is a point the window is
    /// asked about.
    private weak var overlay: NSView?
    /// The way the lists go.
    var listDirection = ListDirection.downward
    /// For lists that run from right to left, see ``viewport(told:)``: how wide each scroll view is seen.
    private var toldWidths: [ObjectIdentifier: CGFloat] = [:]
    private weak var listUnderPointer: NSScrollView? {
        didSet {
            guard listUnderPointer !== oldValue else { return }
            // Another list does not start at the speed of the last one.
            speedRule = EdgeScrollSpeed()
            if let sizeObserver { NotificationCenter.default.removeObserver(sizeObserver) }
            sizeObserver = listUnderPointer?.documentView.map { document in
                NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: document, queue: nil) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.listChanged()
                        self?.didChangeSize?()
                    }
                }
            }
        }
    }
    /// Tells that the list has become longer or shorter.
    private var sizeObserver: (any NSObjectProtocol)?
    /// Told after it, for the one who has to look for the place again.
    var didChangeSize: (() -> Void)?
    /// Told when the list has stopped scrolling by itself.
    var didStopScrolling: (() -> Void)?
    /// Where the headings of all lists stand now: what lies under one is not seen after a drop.
    var headings: () -> [HeadingFrame] = { [] }
    /// The list the item was taken from. It is looked for once in each drag, with the first point.
    private weak var firstList: NSScrollView?
    private var hasLookedForFirstList = false
    private var pointer: CGPoint?
    /// Whether the pointer is in the margin of the list, beside the viewport its rows report.
    private var isInMargin = false
    /// Whether the app has turned scrolling off.
    var isScrollingDisabled = false
    private var speedRule = EdgeScrollSpeed()
    /// Runs only while there is something to scroll.
    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    /// Steps since there was something left to scroll.
    private var idleSteps = 0
    /// The end of a lazy list can move a little further when its last rows are built.
    private static let maximumIdleSteps = 12

    #if DEBUG
    /// How often the window was asked what is under the pointer: a test counts it.
    private(set) var searchCount = 0
    #endif

    init(_ overlay: NSView) { self.overlay = overlay }

    var isRunning: Bool { displayLink != nil }

    /// The scroll view of the list under the pointer.
    var currentList: NSScrollView? { listUnderPointer }

    /// The scroll view of the list the item was taken from.
    var listTheItemWasTakenFrom: NSScrollView? { firstList }

    /// An item is taken here. The first point of a drag calls it too, if nobody did.
    func findFirstList(at start: CGPoint, viewports: () -> [CGRect]) {
        guard !hasLookedForFirstList else { return }
        hasLookedForFirstList = true
        listUnderPointer = findList(at: start, viewports: viewports())
        firstList = listUnderPointer
        // A press there is not a list that is lost.
        isInMargin = listUnderPointer.flatMap(viewport)?.contains(start) == false
    }

    /// An item is held at this point now. Call `listChanged()` after it.
    /// - Parameters:
    ///   - start: where it was taken.
    ///   - viewports: where the lists are seen, as their rows say.
    func updateList(under point: CGPoint, from start: CGPoint, viewports: () -> [CGRect]) {
        findFirstList(at: start, viewports: viewports)
        pointer = point
        if isPointerOutsideList { listUnderPointer = findList(at: point, viewports: viewports()) }
        isInMargin = listUnderPointer.flatMap(viewport)?.contains(point) == false
    }

    /// Whether the pointer is not over the list that is known, if there is one: it may have gone, or have moved away.
    var isPointerOutsideList: Bool {
        guard let pointer else { return false }
        guard let listUnderPointer else { return true }
        return viewport(of: listUnderPointer)?.contains(pointer) != true && !(isInMargin && viewportWithMargins(of: listUnderPointer)?.contains(pointer) == true)
    }

    /// The same point, or the nearest one beside the rows when it is in the margin of the list: rows are
    /// seen there too, but do not say so.
    func clampedToRows(_ point: CGPoint) -> CGPoint {
        guard let listUnderPointer, let viewport = viewport(of: listUnderPointer), !viewport.isEmpty, viewportWithMargins(of: listUnderPointer)?.contains(point) == true else { return point }
        return CGPoint(x: min(max(point.x, viewport.minX), viewport.maxX - 0.5), y: min(max(point.y, viewport.minY), viewport.maxY - 0.5))
    }

    /// Whether the list under the pointer is the one the item was taken from.
    var isInFirstList: Bool { listUnderPointer != nil && listUnderPointer === firstList }

    /// The size of everything the list under the pointer holds, its paddings too. `nil`: there is no list. SwiftUI
    /// tells a view in a list how much of the list is seen, but not how much it holds.
    var contentSize: CGSize? { listUnderPointer?.documentView.map { listDirection.toListSpace($0.frame.size) } }

    /// How far a height is below the start of a list, and how high all of that list is. `nil`: there is no list.
    /// - Parameter isInFirstList: in the list the item was taken from, not in the one under the pointer.
    func depth(of y: CGFloat, isInFirstList: Bool) -> (depth: CGFloat, height: CGFloat)? {
        guard let overlay, let list = isInFirstList ? firstList : listUnderPointer else { return nil }
        let height = contentHeight(of: list), clip = list.contentView
        guard height > 0 else { return nil }
        return (y - listDirection.toListSpace(overlay.convert(clip.bounds, from: clip)).minY + listDirection.toListSpace(clip.bounds).minY - start(of: list), height)
    }

    /// Where the list under the pointer is seen, with its margins.
    var viewportWithMargins: CGRect? { listUnderPointer.flatMap(viewportWithMargins) }

    /// How far a list is seen above and below where its rows say: in its margins, as far as nothing lies over them.
    struct Margins {
        var above: CGFloat = 0, below: CGFloat = 0

        /// All that is seen of the rows of a list that says it is seen here.
        func around(_ area: CGRect) -> CGRect { CGRect(x: area.minX, y: area.minY - above, width: area.width, height: area.height + above + below) }
    }

    /// Whether a row that says its list is seen here is in the list under the pointer.
    func isUnderPointer(listAt area: CGRect) -> Bool { listUnderPointer.flatMap(viewport).map { Self.isSameArea($0, area) } == true }

    /// The margins of the list of a drop that the pulse around its item's row reaches into, as far as nothing lies over
    /// them. One it does not reach into counts as none, so that nothing is asked about it.
    /// - Parameters:
    ///   - area: where a row says that its list is seen.
    ///   - list: the list of the drop.
    ///   - row: that row, across which it is looked.
    ///   - viewports: where the lists are seen, as their rows say.
    /// - Returns: `nil` when that list is not the row's.
    func margins(for area: CGRect, in list: ScrolledList, across row: CGRect, viewports: [CGRect]) -> Margins? {
        guard let viewport = viewport(of: list.scrollView), Self.isSameArea(area, viewport), let all = viewportWithMargins(of: list.scrollView) else { return nil }
        let isSeen = topmostCheck(list.scrollView, across: row, in: viewport, viewports: viewports), band = row.insetBy(dx: 0, dy: -DragOverlayView.pulseWidth.last)
        return Margins(
            above: band.minY < viewport.minY ? viewport.minY - Self.reach(from: viewport.minY, to: min(all.minY, viewport.minY), isSeen: isSeen) : 0,
            below: band.maxY > viewport.maxY ? Self.reach(from: viewport.maxY, to: max(all.maxY, viewport.maxY), isSeen: isSeen) - viewport.maxY : 0
        )
    }

    /// The part of a row that is seen around the point where it was pressed: also what lies in a margin of its list, up to
    /// what lies over that. Where the list is not on top all across the row at the point's height, also one between the
    /// margins, it is followed under the point alone, so what floats beside the point may be in the picture, as it can be
    /// for a row between the margins.
    /// - Parameters:
    ///   - area: where the row says that its list is seen.
    ///   - viewports: where the lists are seen, as their rows say.
    /// - Returns: `nil` when the list under the pointer is not the row's, the point is not on what is seen of it, or the
    ///   row reaches into no margin, as one that is only cut off in a list with none: then nothing is asked of the window.
    func visiblePart(of row: CGRect, around point: CGPoint, in area: CGRect, viewports: [CGRect]) -> CGRect? {
        guard let listUnderPointer, let viewport = viewport(of: listUnderPointer), Self.isSameArea(area, viewport), let all = viewportWithMargins(of: listUnderPointer) else { return nil }
        let top = max(row.minY, all.minY), bottom = min(row.maxY, all.maxY)
        guard top <= point.y, point.y <= bottom, top < viewport.minY - 0.5 || bottom > viewport.maxY + 0.5 else { return nil }
        let height = top...bottom, between = viewport.minY...viewport.maxY
        // Decided once, where it was pressed: all across, or under the point alone.
        let across = topmostCheck(listUnderPointer, across: row, in: viewport, viewports: viewports)
        let isSeen = across(point.y) ? across : { self.findList(at: CGPoint(x: point.x, y: $0), viewports: viewports) === listUnderPointer }
        // At the point's own height it is not asked again.
        guard let part = Self.visiblePart(of: height, around: point.y, between: between, isSeen: { $0 == point.y || isSeen($0) }) else { return nil }
        // Across it is as its row says: rows lie between the margins at the sides.
        let left = max(row.minX, viewport.minX), right = min(row.maxX, viewport.maxX)
        return CGRect(x: left, y: part.lowerBound, width: max(0, right - left), height: part.upperBound - part.lowerBound)
    }

    /// Whether a list is on top at a height all across a row. It is asked from a little inside its left to a little inside
    /// its right, in steps of at most 24 points, at no more than 24 places, so in wider steps across a wide row, and no
    /// further than the first where something else is on top. So what is narrower than a step can be missed, and what is
    /// lower than 8 points between the heights that ``reach(from:to:isSeen:)`` looks at, more in a margin over 128 points.
    private func topmostCheck(_ list: NSScrollView, across row: CGRect, in viewport: CGRect, viewports: [CGRect]) -> (CGFloat) -> Bool {
        let left = max(row.minX, viewport.minX), right = min(row.maxX, viewport.maxX), inside = min(16, max(0, right - left) / 4)
        let first = left + inside, length = max(0, right - left - 2 * inside)
        let steps = max(1, min(23, Int((length / 24).rounded(.up))))
        return { y in
            (0...steps).allSatisfy { self.findList(at: CGPoint(x: first + length * CGFloat($0) / CGFloat(steps), y: y), viewports: viewports) === list }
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
    nonisolated static func visiblePart(
        of row: ClosedRange<CGFloat>, around y: CGFloat, between: ClosedRange<CGFloat>, isSeen: (CGFloat) -> Bool
    ) -> ClosedRange<CGFloat>? {
        if y < between.lowerBound || y >= between.upperBound, !isSeen(y) { return nil }
        /// Toward one end of the row: through a margin it starts in, across what is between them, into the other one.
        func end(_ end: CGFloat, direction: CGFloat) -> CGFloat {
            // The edges of the part between the margins, first and last on this way.
            let first = direction < 0 ? between.upperBound : between.lowerBound, last = direction < 0 ? between.lowerBound : between.upperBound
            var from = y
            if (first - from) * direction > 0 {
                let edge = direction < 0 ? max(end, first) : min(end, first)
                let reached = reach(from: from, to: edge, isSeen: isSeen)
                guard reached == edge, (end - first) * direction > 0 else { return reached }
                from = first
            }
            guard (end - last) * direction > 0 else { return end }
            return reach(from: direction < 0 ? min(from, last) : max(from, last), to: end, isSeen: isSeen)
        }
        return end(row.lowerBound, direction: -1)...end(row.upperBound, direction: 1)
    }

    /// How far a list is seen from one height toward another: up to the first thing that lies over it. It is looked at in
    /// steps of at most 8 points, wider ones where there would be more than 16, and the edge of a thing is then halved in
    /// on.
    /// - Parameters:
    ///   - near: it is seen up to here.
    ///   - far: where to stop.
    ///   - isSeen: whether it is on top at a height.
    nonisolated static func reach(from near: CGFloat, to far: CGFloat, isSeen: (CGFloat) -> Bool) -> CGFloat {
        let length = abs(far - near), direction: CGFloat = far > near ? 1 : -1
        // Too little to matter, as where there is no margin.
        guard length > 0.5 else { return far }
        // Asked right inside of what was gone: an edge of the list itself is outside at one side.
        func isFree(_ y: CGFloat) -> Bool { isSeen(y - direction * 0.25) }
        let steps = min(16, Int((length / 8).rounded(.up)))
        var seen = near
        for step in 1...steps {
            let next = step == steps ? far : near + direction * length * CGFloat(step) / CGFloat(steps)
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
        guard displayLink == nil, !isScrollingDisabled, let overlay, let pointer, let listUnderPointer, let viewport = viewport(of: listUnderPointer) else { return }
        let pull = EdgeScrollSpeed.pull(at: clampedToRows(pointer), in: viewport)
        guard pull != 0, remainingScroll(in: listUnderPointer, isUp: pull < 0) > 0 else { return }
        let link = overlay.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    /// Nothing is held any more.
    func stop() {
        stopScrolling()
        pointer = nil
        listUnderPointer = nil
        firstList = nil
        hasLookedForFirstList = false
        isInMargin = false
    }

    private func stopScrolling() {
        let ran = displayLink != nil
        displayLink?.invalidate()
        displayLink = nil
        lastFrame = nil
        idleSteps = 0
        speedRule = EdgeScrollSpeed()
        if ran { didStopScrolling?() }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let frame = link.targetTimestamp
        step(seconds: lastFrame.map { frame - $0 } ?? link.duration)
        lastFrame = frame
    }

    /// One step, for one frame.
    /// - Parameter seconds: since the last one.
    func step(seconds: Double) {
        guard let held = pointer, !isScrollingDisabled, let listUnderPointer, let viewport = viewport(of: listUnderPointer) else { return stopScrolling() }
        let pointer = clampedToRows(held), pull = EdgeScrollSpeed.pull(at: pointer, in: viewport), remaining = remainingScroll(in: listUnderPointer, isUp: pull < 0)
        guard pull != 0, idleSteps < Self.maximumIdleSteps else { return stopScrolling() }
        idleSteps = remaining > 0 ? 0 : idleSteps + 1
        let points = speedRule.step(at: pointer, in: viewport, seconds: seconds, pixel: pixelHeight)
        guard points != 0, remaining > 0 else { return }
        scroll(listUnderPointer, by: max(-remaining, min(remaining, points)))
    }

    private var pixelHeight: CGFloat { 1 / max(1, overlay?.window?.backingScaleFactor ?? 1) }

    /// How many points the list can still scroll. 0: less than half a pixel.
    private func remainingScroll(in list: NSScrollView, isUp: Bool) -> CGFloat {
        let far = contentHeight(of: list)
        // Below 0 where the list stands past that end: nothing is left there.
        let remaining = reachableDistance(isUp ? -far : far, in: list) * (isUp ? -1 : 1)
        return remaining > pixelHeight / 2 ? remaining : 0
    }

    /// How far a list goes when it is to be scrolled by so far: not past its start or end.
    private func reachableDistance(_ distance: CGFloat, in list: NSScrollView) -> CGFloat {
        let clip = list.contentView, now = listDirection.toListSpace(clip.bounds)
        return listDirection.toListSpace(clip.constrainBoundsRect(listDirection.fromListSpace(now.offsetBy(dx: 0, dy: distance)))).minY - now.minY
    }

    /// Where the rows of a list say that it is seen: not under a toolbar, and without its margins.
    /// - Returns: `nil` when it is not in the window any more.
    private func viewport(of list: NSScrollView) -> CGRect? {
        guard var area = area(of: list, excluding: list.contentInsets) else { return nil }
        // From right to left the room a short list leaves is in its inset: how wide it is seen, its rows said.
        if listDirection == .leftward, let width = toldWidths[ObjectIdentifier(list)] { area.size.height = width }
        return area
    }

    /// Where a list that runs from right to left is seen, from where its rows say it is. When all it holds is narrower
    /// than it, SwiftUI (macOS 27) tells them a place further right, by the room that is left, and keeps that room in the
    /// inset of the list at its left: so the end at the right is the scroll view's, and the width the rows'.
    /// - Parameter told: in the points of the container, as drawn.
    /// - Returns: `told` for any other list, and where the scroll view is not found.
    func viewport(told: CGRect) -> CGRect {
        guard listDirection == .leftward else { return told }
        guard let overlay, let content = overlay.window?.contentView else { return told }
        // At the left end of what is told lies what the list holds, also where it is told too far right.
        let hit = content.hitTest(overlay.convert(CGPoint(x: told.minX + 1, y: told.midY), to: content.superview))
        var next = (hit as? NSScrollView) ?? hit?.enclosingScrollView
        while let one = next, !overlay.isDescendant(of: one) {
            let all = overlay.convert(one.contentView.bounds, from: one.contentView), covered = one.contentInsets
            let right = all.maxX - covered.right
            if abs(all.minY + covered.top - told.minY) <= 1, abs(all.height - covered.top - covered.bottom - told.height) <= 1,
               told.minX < right - 1, told.minX > right - told.width - 1 {
                toldWidths[ObjectIdentifier(one)] = told.width
                return CGRect(x: right - told.width, y: told.minY, width: told.width, height: told.height)
            }
            next = one.enclosingScrollView
        }
        return told
    }

    /// The same with its margins.
    private func viewportWithMargins(of list: NSScrollView) -> CGRect? {
        overlay.flatMap { area(of: list, excluding: list.safeAreaInsets)?.intersection(listDirection.toListSpace($0.bounds)) }
    }

    private func area(of list: NSScrollView, excluding covered: NSEdgeInsets) -> CGRect? {
        guard let overlay, let window = overlay.window, list.window === window else { return nil }
        let all = overlay.convert(list.contentView.bounds, from: list.contentView)
        return listDirection.toListSpace(CGRect(
            x: all.minX + covered.left, y: all.minY + covered.top,
            width: max(0, all.width - covered.left - covered.right), height: max(0, all.height - covered.top - covered.bottom)
        ))
    }

    /// The scroll view under a point that shows what the rows say. A row may have one of its own in it, such
    /// as a text of many lines, and the container may lie in one: neither is the list's.
    private func findList(at point: CGPoint, viewports: [CGRect]) -> NSScrollView? {
        let shown = listDirection.fromListSpace(point)
        guard let overlay, overlay.bounds.contains(shown), let content = overlay.window?.contentView else { return nil }
        #if DEBUG
        searchCount += 1
        #endif
        let hit = content.hitTest(overlay.convert(shown, to: content.superview))
        var next = (hit as? NSScrollView) ?? hit?.enclosingScrollView
        while let one = next, !overlay.isDescendant(of: one) {
            if let viewport = viewport(of: one), viewports.contains(where: { Self.isSameArea($0, viewport) }) { return viewportWithMargins(of: one)?.contains(point) == true ? one : nil }
            next = one.enclosingScrollView
        }
        return nil
    }

    private static func isSameArea(_ one: CGRect, _ other: CGRect) -> Bool {
        abs(one.minX - other.minX) <= 1 && abs(one.minY - other.minY) <= 1 && abs(one.maxX - other.maxX) <= 1 && abs(one.maxY - other.maxY) <= 1
    }

    // MARK: After a drop

    /// The list of a drop.
    struct ScrolledList {
        fileprivate let scrollView: NSScrollView
        fileprivate let listDirection: ListDirection
        /// Where it was scrolled to as this was asked.
        let initialOffset: CGFloat
        /// Where it is seen, without its margins.
        let viewport: CGRect
        /// Where it is scrolled to now.
        var currentOffset: CGFloat { EdgeScroller.offset(of: scrollView, listDirection) }
    }

    /// The list under the pointer with where it is scrolled to: what is asked later is told from here.
    var scrolledList: ScrolledList? { listUnderPointer.flatMap(scrolledList(of:)) }

    /// `nil`: it is not in the window any more.
    func scrolledList(of list: NSScrollView) -> ScrolledList? {
        viewport(of: list).map { ScrolledList(scrollView: list, listDirection: listDirection, initialOffset: Self.offset(of: list, listDirection), viewport: $0) }
    }

    /// Scrolls the list of a drop by about so far, to a whole pixel and not past its start or end. No row need be built
    /// there.
    /// - Returns: whether it scrolled.
    @discardableResult func scroll(_ list: ScrolledList, by distance: CGFloat) -> Bool {
        let points = (distance / pixelHeight).rounded() * pixelHeight
        return scroll(list.scrollView, by: reachableDistance(points, in: list.scrollView))
    }

    /// Which end of all it holds the list of a drop stands at: -1 its start, 1 its end. `nil`: neither.
    func end(of list: ScrolledList) -> Int? {
        remainingScroll(in: list.scrollView, isUp: true) <= 1 ? -1 : remainingScroll(in: list.scrollView, isUp: false) <= 1 ? 1 : nil
    }

    /// Where the list of a drop is seen now, without its margins: the app may have put a bar beside it since the release.
    func viewport(of list: ScrolledList) -> CGRect? { viewport(of: list.scrollView) }

    /// Where all a list holds begins, in list space: at 0, but for one that runs from right to left, which begins as far
    /// below 0 as it is wide.
    private func start(of list: NSScrollView) -> CGFloat { Self.start(of: list, listDirection) }

    private static func start(of list: NSScrollView, _ listDirection: ListDirection) -> CGFloat {
        listDirection == .leftward ? -(list.documentView?.frame.width ?? 0) : 0
    }

    /// How far a list is scrolled from its start.
    private static func offset(of list: NSScrollView, _ listDirection: ListDirection) -> CGFloat {
        listDirection.toListSpace(list.contentView.bounds).minY - start(of: list, listDirection)
    }

    /// The height of all the list of a drop holds, as SwiftUI guesses it now.
    func contentHeight(of list: ScrolledList) -> CGFloat { contentHeight(of: list.scrollView) }

    private func contentHeight(of list: NSScrollView) -> CGFloat { list.documentView.map { listDirection.toListSpace($0.frame.size).height } ?? 0 }

    /// Where the list of a drop can be seen, without its margins and below the headings at its upper edge. Asked for
    /// each time: after a scroll another heading may be there.
    private func viewportBelowHeadings(of list: NSScrollView) -> CGRect? { viewport(of: list).map { HeadingCover.areaBelowHeadings($0, of: $0, under: headings()) } }

    /// Scrolls back toward where the list stood, by the least that shows a row.
    /// - Parameters:
    ///   - height: the row's before the drop. The app may show the item taller or lower from then on.
    ///   - line: where a row of that height would end (down), or any row start (up), if the list stood as before. Never
    ///     further than that: a row that is there was not shifted.
    func undoShift(of row: CGRect, height: CGFloat, in list: ScrolledList, isDown: Bool, line: CGFloat) {
        guard let viewport = viewportBelowHeadings(of: list.scrollView) else { return }
        // Whole pixels, so that the rows stay as sharp as they are.
        func whole(_ distance: CGFloat) -> CGFloat { max(0, (distance / pixelHeight).rounded(.up) * pixelHeight) }
        let distance = isDown
            ? min(whole(row.maxY - viewport.maxY), max(0, row.minY + height - line))
            : -min(whole(viewport.minY - row.minY), max(0, line - row.minY))
        scroll(list.scrollView, by: distance)
    }

    /// Scrolls so that the item of a drop is seen, as ``LandingScroll`` says, and not past the start or end of the list.
    /// - Parameter own: what is shown, when it is a heading: it does not lie over itself.
    /// - Returns: whether it scrolled.
    @discardableResult func scrollToDroppedItem(_ item: CGRect, expectedTop: CGFloat?, in list: ScrolledList, excluding own: CGRect? = nil) -> Bool {
        guard let whole = viewport(of: list.scrollView), let all = viewportWithMargins(of: list.scrollView) else { return false }
        let headings = headings().filter { $0.frame != own }
        let viewport = HeadingCover.areaBelowHeadings(whole, of: whole, under: headings), seen = HeadingCover.areaBelowHeadings(all, of: whole, under: headings)
        let distance = LandingScroll.scrollDistance(item: item, viewport: viewport, viewportWithMargins: seen, expectedTop: expectedTop)
        // Nearly every drop: the list is not even asked where it ends.
        guard distance != 0 else { return false }
        // Whole pixels, the further ones.
        let points = (distance / pixelHeight).rounded(.awayFromZero) * pixelHeight
        let end = reachableDistance(points, in: list.scrollView)
        // Never the other way round, when the list stands past its end as it is.
        return scroll(list.scrollView, by: min(max(end, min(points, 0)), max(points, 0)))
    }

    /// Scrolls by the least that shows all of a row, or the start of one that is higher than the list.
    func scrollToShow(_ row: CGRect, in list: ScrolledList) {
        guard let viewport = viewportBelowHeadings(of: list.scrollView) else { return }
        let above = row.minY - viewport.minY, below = row.maxY - viewport.maxY
        if above < 0 { scroll(list.scrollView, by: (above / pixelHeight).rounded(.down) * pixelHeight) }
        else if below > 0 { scroll(list.scrollView, by: (min(above, below) / pixelHeight).rounded(.up) * pixelHeight) }
    }

    @discardableResult private func scroll(_ list: NSScrollView, by distance: CGFloat) -> Bool {
        guard abs(distance) > pixelHeight / 2 else { return false }
        let clip = list.contentView
        clip.scroll(to: listDirection.fromListSpace(listDirection.toListSpace(clip.bounds).offsetBy(dx: 0, dy: distance)).origin)
        list.reflectScrolledClipView(clip)
        return true
    }
}
