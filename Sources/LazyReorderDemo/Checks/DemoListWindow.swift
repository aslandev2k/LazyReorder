import AppKit
import SwiftUI

/// A list of the demo in a window of its own, and what is seen in it. All points are counted from its top left corner.
final class DemoListWindow {
    nonisolated static let size = CGSize(width: 400, height: 640)
    let model: DemoModel
    let window: NSWindow
    let view: NSView
    let mouse: SimulatedMouse
    /// How far from the left the colors are read. Not given: right of the text.
    var sampledX = size.width * 3 / 4
    /// How far from the top the colors of a horizontal list are read. Not given: below the text of the first one.
    var sampledY = DemoItem.cardHeight - 8
    /// In a horizontal list all places along it, also what is seen and how far it is scrolled, are counted from its start:
    /// from the left, or from the right.
    private var isHorizontal: Bool { model.look.listAxis == .horizontal }
    /// Where the list stood at the end of the last turns of the main thread, the newest last.
    private(set) var recentScrollOffsets: [CGFloat] = []
    /// What was drawn in the turn in which the app was told of the last move: the first frame after the drop.
    private(set) var firstFrameAfterDrop: WindowSnapshot?
    /// Called at the end of each turn, when all of it is drawn.
    var turnEnded: (() -> Void)?
    private var observer: CFRunLoopObserver?

    /// The line is pure green: no row is.
    static func content(_ model: DemoModel) -> some View {
        DemoListsView(model: model).tint(Color(red: 0, green: 1, blue: 0))
    }

    init(model: DemoModel, window: NSWindow, view: NSView) {
        self.model = model
        self.window = window
        self.view = view
        mouse = SimulatedMouse(route: .queue, view: view, model: model)
        // Until the item lands: SwiftUI may move the list then, to keep still what is seen.
        observer = observe(repeats: true) { [weak self] in
            guard let self else { return }
            turnEnded?()
            guard self.model.movesSinceReset.isEmpty else {
                if firstFrameAfterDrop == nil { firstFrameAfterDrop = takeSnapshot() }
                return
            }
            firstFrameAfterDrop = nil
            guard let scrollOffset else { return }
            recentScrollOffsets = recentScrollOffsets.suffix(1) + [scrollOffset]
        }
    }

    /// Runs after all of a turn is drawn, right before the main thread sleeps: what is read then belongs together.
    @discardableResult private func observe(repeats: Bool, _ act: @escaping () -> Void) -> CFRunLoopObserver? {
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, repeats, .max) { _, _ in
            MainActor.assumeIsolated { act() }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        return observer
    }

    func close() {
        if let observer { CFRunLoopObserverInvalidate(observer) }
        mouse.stopWheel()
        window.orderOut(nil)
        window.contentView = nil
    }

    // MARK: Where the list is

    /// Looked for in the demo's own window. The library never does this.
    var scrollView: NSScrollView? { scrollViews.first }

    /// One for each list, from the left, or from the top where they are one above the other.
    var scrollViews: [NSScrollView] {
        func find(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(find) }
        return find(view).sorted { isHorizontal || model.look.hasTray ? frame(of: $0).minY < frame(of: $1).minY : frame(of: $0).minX < frame(of: $1).minX }
    }

    func frame(of scrollView: NSScrollView) -> CGRect {
        let frame = view.convert(scrollView.bounds, from: scrollView)
        return view.isFlipped ? frame : CGRect(x: frame.minX, y: view.bounds.height - frame.maxY, width: frame.width, height: frame.height)
    }

    /// Points the list is scrolled from its start: down, or to the side.
    var scrollOffset: CGFloat? {
        guard let bounds = scrollView?.contentView.bounds else { return nil }
        guard isHorizontal else { return bounds.minY }
        return model.look.isRightToLeft ? maxScrollOffset - bounds.minX : bounds.minX
    }
    /// The same at its very end.
    var maxScrollOffset: CGFloat {
        guard isHorizontal else { return max(0, (scrollView?.documentView?.frame.height ?? 0) - view.bounds.height) }
        return max(0, (scrollView?.documentView?.frame.width ?? 0) - (scrollView?.contentView.bounds.width ?? 0))
    }
    /// Scrolls the list to so far from its start, all at once.
    func scroll(to offset: CGFloat) {
        guard let scrollView else { return }
        let clip = scrollView.contentView
        let point = if !isHorizontal { CGPoint(x: clip.bounds.minX, y: offset) }
        else { CGPoint(x: model.look.isRightToLeft ? maxScrollOffset - offset : offset, y: clip.bounds.minY) }
        clip.scroll(to: point)
        scrollView.reflectScrolledClipView(clip)
    }

    // MARK: What is seen

    struct WindowSnapshot: Sendable {
        let scrollOffset: CGFloat
        /// The middle of the line. `nil`: there is none.
        let line: CGFloat?
        /// Where the marked item is seen: its row, dimmed or not, and its picture at the pointer. A line over one cuts it in two.
        let marked: [PixelRange]
        /// The ones of them that are dimmed.
        let dimmed: [PixelRange]
        let builtRows: Int
        /// The background of the empty group under the pointer, where the picture does not hide it.
        var emptyGroupBackgrounds: [PixelRange] = []
        /// Where only a part of a pixel is the marked item's, too little to count.
        var faint: [PixelRange] = []
        /// What is drawn in the column that is read, from the top.
        var colors = ColumnColors()
    }

    struct PixelColor: Equatable, Sendable {
        let red: Int, green: Int, blue: Int

        /// Two rows beside each other differ by more.
        nonisolated func isLike(_ other: Self) -> Bool { abs(red - other.red) <= 1 && abs(green - other.green) <= 1 && abs(blue - other.blue) <= 1 }
    }

    /// Says how long it is only, so that a snapshot can be told in a line.
    struct ColumnColors: Sendable, CustomStringConvertible {
        var all: [PixelColor] = []
        var description: String { "\(all.count) colors" }
    }

    /// A snapshot of the window after the next turn.
    func snapshotAfterNextTurn() async throws -> WindowSnapshot {
        let snapshot: WindowSnapshot? = await withCheckedContinuation { done in
            observe(repeats: false) { [self] in done.resume(returning: takeSnapshot()) }
            // Also when nothing else would wake the main thread.
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        guard let snapshot else { throw RunFailure("the window can't be read") }
        return snapshot
    }

    /// Takes snapshots until the picture has come to the pointer. A movement is only put in the queue of the app, so
    /// the first one can come before it is handled. All of one snapshot was drawn together: when the picture is
    /// there, the line has to be right as well.
    /// - Returns: the last one, also when the picture did not come within the limit, and how many it took.
    func snapshot(heldAt pointer: CGPoint, grabOffsetY: CGFloat = 20, limit: Double = 2) async throws -> (snapshot: WindowSnapshot, count: Int) {
        try await snapshot(limit: limit) { Self.isPicture($0, at: pointer, grabOffsetY: grabOffsetY) }
    }

    /// The same for what else has to have come about.
    func snapshot(limit: Double = 2, until isThere: (WindowSnapshot) -> Bool) async throws -> (snapshot: WindowSnapshot, count: Int) {
        let end = CACurrentMediaTime() + limit
        var snapshot = try await snapshotAfterNextTurn(), count = 1
        // Never after one snapshot alone, however long that took.
        while !isThere(snapshot), count < 2 || CACurrentMediaTime() < end {
            try await Task.sleep(for: .milliseconds(5))
            snapshot = try await snapshotAfterNextTurn()
            count += 1
        }
        return (snapshot, count)
    }

    /// The window as it is drawn now, 4 bytes for each point of it.
    private func bitmap() -> NSBitmapImageRep? {
        let width = Int(view.bounds.width), height = Int(view.bounds.height)
        guard let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32
        ) else { return nil }
        picture.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    private static func ranges(of count: Int, _ isIn: (Int) -> Bool) -> [PixelRange] {
        var all: [PixelRange] = [], start: Int?
        for y in 0...count {
            if y < count, isIn(y) { start = start ?? y } else if let top = start { all.append(PixelRange(top: top, bottom: y - 1)); start = nil }
        }
        return all
    }

    /// Where the marked item is seen in one column of the window, from the top: also across horizontal lists.
    func marked(inColumn x: CGFloat) -> [PixelRange] {
        guard let picture = bitmap(), let data = picture.bitmapData else { return [] }
        let width = picture.pixelsWide
        return Self.ranges(of: picture.pixelsHigh) { y in
            let pixel = (y * width + Int(x)) * 4
            return min(Int(data[pixel]), Int(data[pixel + 2])) - Int(data[pixel + 1]) > 60
        }
    }

    /// Reads a column of a vertical list, and a row of a horizontal one.
    /// - Parameter across: how far from the left, or from the top. Not given: `sampledX` or `sampledY`.
    func takeSnapshot(across: CGFloat? = nil) -> WindowSnapshot? {
        guard let scrollOffset, let picture = bitmap(), let data = picture.bitmapData else { return nil }
        let width = picture.pixelsWide
        let length = isHorizontal ? width : picture.pixelsHigh
        let sampled = Int(across ?? (isHorizontal ? sampledY : sampledX))
        /// - Parameter y: how far along the list.
        func color(_ y: Int) -> (red: Int, green: Int, blue: Int) {
            let pixel = (!isHorizontal ? y * width + sampled : sampled * width + (model.look.isRightToLeft ? width - 1 - y : y)) * 4
            return (Int(data[pixel]), Int(data[pixel + 1]), Int(data[pixel + 2]))
        }
        func ranges(_ isIn: (Int) -> Bool) -> [PixelRange] { Self.ranges(of: length, isIn) }
        func mark(_ y: Int) -> Int { let (red, green, blue) = color(y); return min(red, blue) - green }
        // The line may lie between two pixels: then it is a little paler at both ends.
        let green = ranges { let (red, green, blue) = color($0); return green - max(red, blue) > 90 }
        // Its middle is that of the pixels it covers whole. An end that is covered in part is green enough over a dark
        // row and not over the picture, which would move the middle by half a point.
        let whole = ranges { let (red, green, blue) = color($0); return green - max(red, blue) > 200 }
        let line = green.count == 1 ? whole.first ?? green[0] : nil
        return WindowSnapshot(
            scrollOffset: scrollOffset, line: line.map { CGFloat($0.top + $0.bottom + 1) / 2 },
            marked: ranges { mark($0) > 60 }, dimmed: ranges { (61..<180).contains(mark($0)) }.filter { $0.height > 2 }, builtRows: model.built.inList.now,
            // A light green, more so than any row. The ends of the line are too, but not as high.
            emptyGroupBackgrounds: ranges { let (red, green, blue) = color($0); return (29...90).contains(green - max(red, blue)) }.filter { $0.height > 2 },
            // More than any row has of the mark: a row's own hue gives 22 of it at most.
            faint: ranges { (41...60).contains(mark($0)) },
            colors: ColumnColors(all: (0..<length).map { let (red, green, blue) = color($0); return PixelColor(red: red, green: green, blue: blue) })
        )
    }

    // MARK: What should be seen

    /// Whether the picture of a row is held at the pointer: all of it that is in the window.
    ///
    /// Each end is where it belongs, or a point further out. A row can stand on a half point, and the picture with it:
    /// the pixel at an end may then be too pale to count, and only then, as it is seen to be, may the end be a point
    /// further in. Where the line lies over an end, the pixels it covers are not seen either.
    /// - Parameter grabOffsetY: how far below its upper edge it was taken.
    nonisolated static func isPicture(_ snapshot: WindowSnapshot, at pointer: CGPoint, grabOffsetY: CGFloat = 20) -> Bool {
        isPicture(snapshot, from: pointer.y - grabOffsetY, length: DemoHeights.same.height(of: 0), within: size.height)
    }

    /// The same along any list.
    /// - Parameters:
    ///   - top: where the picture begins, from the start of what is seen.
    ///   - length: how high it is, or in a horizontal list how wide.
    ///   - listLength: how much of the list is seen.
    nonisolated static func isPicture(_ snapshot: WindowSnapshot, from top: CGFloat, length: CGFloat, within listLength: CGFloat) -> Bool {
        guard let seen = picture(in: snapshot) else { return false }
        let bottom = top + length - 1
        let first = Int(max(0, top)), last = Int(min(listLength - 1, bottom))
        let covered = snapshot.line.map(pixels(under:))
        /// How far in the picture may start to be seen, from its end at `end` on.
        func furthest(_ end: Int, by step: Int) -> Int {
            var pixel = end
            while covered?.contains(pixel) == true || pixel == end && snapshot.faint.contains(where: { $0.top <= end && end <= $0.bottom }) { pixel += step }
            return pixel
        }
        return seen.top >= first - 1 && seen.top <= furthest(first, by: 1)
            && seen.bottom <= last + 1 && seen.bottom >= furthest(last, by: -1)
    }

    /// The pixels a line with its middle at `line` covers, also in part. It is 2 points high, as the library draws it.
    nonisolated static func pixels(under line: CGFloat) -> Range<Int> { Int((line - 1).rounded(.down))..<Int((line + 1).rounded(.up)) }

    /// Where the picture is seen, also when a line cuts it in two. `nil`: nowhere.
    nonisolated static func picture(in snapshot: WindowSnapshot) -> PixelRange? {
        let parts = snapshot.marked.filter { !snapshot.dimmed.contains($0) }
        return parts.first.flatMap { first in parts.last.map { PixelRange(top: first.top, bottom: $0.bottom) } }
    }

    /// How many rows are above the pointer, or by more than half: an item dropped there would come after them.
    ///
    /// Worked out from the heights alone, for a list of one group with rows that are all alike.
    nonisolated static func rowsAbove(_ y: CGFloat, scrollOffset: CGFloat, count: Int) -> Int {
        let rows = (y + scrollOffset - DemoGroup.headingHeight) / DemoHeights.same.height(of: 0)
        return min(count, max(0, Int((rows + 0.5).rounded(.down))))
    }

    /// Where the line belongs then: between two rows, and all of it in the list.
    nonisolated static func line(below rows: Int, scrollOffset: CGFloat) -> CGFloat {
        let y = DemoGroup.headingHeight + CGFloat(rows) * DemoHeights.same.height(of: 0) - scrollOffset
        return min(max(y, 1), size.height - 1)
    }

    /// Whether the line is where the item would land if the pointer let go here.
    func isLineRight(_ snapshot: WindowSnapshot, pointer: CGPoint) -> Bool {
        let rows = Self.rowsAbove(pointer.y, scrollOffset: snapshot.scrollOffset, count: model.firstList[0].items.count)
        return snapshot.line.map { abs($0 - Self.line(below: rows, scrollOffset: snapshot.scrollOffset)) <= 1.5 } ?? false
    }

    /// The middle of a row while the list is at its start, right at its left edge.
    static func rowGrabPoint(_ index: Int) -> CGPoint {
        CGPoint(x: 40, y: DemoGroup.headingHeight + (CGFloat(index) + 0.5) * DemoHeights.same.height(of: 0))
    }

    /// Waits until the list stands still.
    /// - Returns: whether it did within the limit.
    func isStill(for seconds: Double = 0.3, limit: Double = 3) async throws -> Bool {
        var lastScrollOffset = scrollOffset, since = CACurrentMediaTime()
        let end = since + limit
        while CACurrentMediaTime() - since < seconds {
            guard CACurrentMediaTime() < end else { return false }
            try await Task.sleep(for: .milliseconds(5))
            if scrollOffset != lastScrollOffset { (lastScrollOffset, since) = (scrollOffset, CACurrentMediaTime()) }
        }
        return true
    }
}
