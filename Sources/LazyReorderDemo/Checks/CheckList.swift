import AppKit
import SwiftUI

/// A list of the demo in a window of its own, and what is seen in it. All points are counted from its top left corner.
final class CheckList {
    nonisolated static let size = CGSize(width: 400, height: 640)
    let model: DemoModel
    let window: NSWindow
    let view: NSView
    let hand: MouseHand
    /// How far from the left the colors are read. Not given: right of the text.
    var column = size.width * 3 / 4
    /// Where the list stood at the end of the last turns of the main thread, the newest last.
    private(set) var recentPlaces: [CGFloat] = []
    /// What was drawn in the turn in which the app was told of the last move: the first frame after the drop.
    private(set) var landing: Look?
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
        hand = MouseHand(way: .queue, view: view, model: model)
        // Until the item lands: SwiftUI may move the list then, to keep still what is seen.
        observer = observe(repeats: true) { [weak self] in
            guard let self else { return }
            turnEnded?()
            guard self.model.calls.isEmpty else {
                if landing == nil { landing = read() }
                return
            }
            landing = nil
            guard let place else { return }
            recentPlaces = recentPlaces.suffix(1) + [place]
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
        hand.stopWheel()
        window.orderOut(nil)
        window.contentView = nil
    }

    // MARK: Where the list is

    /// Looked for in the demo's own window. The library never does this.
    var scroller: NSScrollView? { scrollers.first }

    /// One for each list, from the left.
    var scrollers: [NSScrollView] {
        func find(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(find) }
        return find(view).sorted { frame(of: $0).minX < frame(of: $1).minX }
    }

    func frame(of scroller: NSScrollView) -> CGRect {
        let frame = view.convert(scroller.bounds, from: scroller)
        return view.isFlipped ? frame : CGRect(x: frame.minX, y: view.bounds.height - frame.maxY, width: frame.width, height: frame.height)
    }

    /// Points the list is scrolled down.
    var place: CGFloat? { scroller?.contentView.bounds.minY }
    /// The same at its very end.
    var end: CGFloat { max(0, (scroller?.documentView?.frame.height ?? 0) - view.bounds.height) }

    // MARK: What is seen

    struct Look: Sendable {
        let place: CGFloat
        /// The middle of the line. `nil`: there is none.
        let line: CGFloat?
        /// Where the marked item is seen: its row, dimmed or not, and its picture at the pointer. A line over one cuts it in two.
        let marked: [PixelRange]
        /// The ones of them that are dimmed.
        let dimmed: [PixelRange]
        let builtRows: Int
        /// The background of the empty group under the pointer, where the picture does not hide it.
        var areas: [PixelRange] = []
        /// Where only a part of a pixel is the marked item's, too little to count.
        var faint: [PixelRange] = []
        /// What is drawn in the column that is read, from the top.
        var colors = Column()
    }

    struct Paint: Equatable, Sendable {
        let red: Int, green: Int, blue: Int

        /// Two rows beside each other differ by more.
        nonisolated func isLike(_ other: Self) -> Bool { abs(red - other.red) <= 1 && abs(green - other.green) <= 1 && abs(blue - other.blue) <= 1 }
    }

    /// Says how long it is only, so that a look can be told in a line.
    struct Column: Sendable, CustomStringConvertible {
        var all: [Paint] = []
        var description: String { "\(all.count) colors" }
    }

    /// Looks at the window after the next turn.
    func look() async throws -> Look {
        let look: Look? = await withCheckedContinuation { done in
            observe(repeats: false) { [self] in done.resume(returning: read()) }
            // Also when nothing else would wake the main thread.
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        guard let look else { throw RunFailure("the window can't be read") }
        return look
    }

    /// Looks again until the picture has come to the pointer. A movement is only put in the queue of the app, so
    /// the first look can come before it is handled. All of one look was drawn together: when the picture is
    /// there, the line has to be right as well.
    /// - Returns: the last look, also when the picture did not come within the limit, and how many looks it took.
    func look(heldAt pointer: CGPoint, grip: CGFloat = 20, limit: Double = 2) async throws -> (look: Look, count: Int) {
        let end = CACurrentMediaTime() + limit
        var now = try await look(), count = 1
        // Never after one look alone, however long that took.
        while !Self.isPicture(now, at: pointer, grip: grip), count < 2 || CACurrentMediaTime() < end {
            try await Task.sleep(for: .milliseconds(5))
            now = try await look()
            count += 1
        }
        return (now, count)
    }

    func read() -> Look? {
        let width = Int(view.bounds.width), height = Int(view.bounds.height)
        guard let place, let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32
        ) else { return nil }
        picture.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: picture)
        guard let data = picture.bitmapData else { return nil }
        let column = Int(column) * 4
        func color(_ y: Int) -> (red: Int, green: Int, blue: Int) {
            let pixel = y * width * 4 + column
            return (Int(data[pixel]), Int(data[pixel + 1]), Int(data[pixel + 2]))
        }
        func ranges(_ isIn: (Int) -> Bool) -> [PixelRange] {
            var all: [PixelRange] = [], start: Int?
            for y in 0...height {
                if y < height, isIn(y) { start = start ?? y } else if let top = start { all.append(PixelRange(top: top, bottom: y - 1)); start = nil }
            }
            return all
        }
        func mark(_ y: Int) -> Int { let (red, green, blue) = color(y); return min(red, blue) - green }
        // The line may lie between two pixels: then it is a little paler at both ends.
        let green = ranges { let (red, green, blue) = color($0); return green - max(red, blue) > 90 }
        // Its middle is that of the pixels it covers whole. An end that is covered in part is green enough over a dark
        // row and not over the picture, which would move the middle by half a point.
        let whole = ranges { let (red, green, blue) = color($0); return green - max(red, blue) > 200 }
        let line = green.count == 1 ? whole.first ?? green[0] : nil
        return Look(
            place: place, line: line.map { CGFloat($0.top + $0.bottom + 1) / 2 },
            marked: ranges { mark($0) > 60 }, dimmed: ranges { (61..<180).contains(mark($0)) }.filter { $0.height > 2 }, builtRows: model.built.inList.now,
            // A light green, more so than any row. The ends of the line are too, but not as high.
            areas: ranges { let (red, green, blue) = color($0); return (29...90).contains(green - max(red, blue)) }.filter { $0.height > 2 },
            // More than any row has of the mark: a row's own hue gives 22 of it at most.
            faint: ranges { (41...60).contains(mark($0)) },
            colors: Column(all: (0..<height).map { let (red, green, blue) = color($0); return Paint(red: red, green: green, blue: blue) })
        )
    }

    // MARK: What should be seen

    /// Whether the picture of a row is held at the pointer: all of it that is in the window.
    ///
    /// Each end is where it belongs, or a point further out. A row can stand on a half point, and the picture with it:
    /// the pixel at an end may then be too pale to count, and only then, as it is seen to be, may the end be a point
    /// further in. Where the line lies over an end, the pixels it covers are not seen either.
    /// - Parameter grip: how far below its upper edge it was taken.
    nonisolated static func isPicture(_ look: Look, at pointer: CGPoint, grip: CGFloat = 20) -> Bool {
        guard let seen = picture(in: look) else { return false }
        let top = pointer.y - grip, bottom = top + DemoHeights.same.height(of: 0) - 1
        let first = Int(max(0, top)), last = Int(min(size.height - 1, bottom))
        let covered = look.line.map(pixels(under:))
        /// How far in the picture may start to be seen, from its end at `end` on.
        func furthest(_ end: Int, by step: Int) -> Int {
            var pixel = end
            while covered?.contains(pixel) == true || pixel == end && look.faint.contains(where: { $0.top <= end && end <= $0.bottom }) { pixel += step }
            return pixel
        }
        return seen.top >= first - 1 && seen.top <= furthest(first, by: 1)
            && seen.bottom <= last + 1 && seen.bottom >= furthest(last, by: -1)
    }

    /// The pixels a line with its middle at `line` covers, also in part. It is 2 points high, as the library draws it.
    nonisolated static func pixels(under line: CGFloat) -> Range<Int> { Int((line - 1).rounded(.down))..<Int((line + 1).rounded(.up)) }

    /// Where the picture is seen, also when a line cuts it in two. `nil`: nowhere.
    nonisolated static func picture(in look: Look) -> PixelRange? {
        let parts = look.marked.filter { !look.dimmed.contains($0) }
        return parts.first.flatMap { first in parts.last.map { PixelRange(top: first.top, bottom: $0.bottom) } }
    }

    /// How many rows are above the pointer, or by more than half: an item dropped there would come after them.
    ///
    /// Worked out from the heights alone, for a list of one group with rows that are all alike.
    nonisolated static func rowsAbove(_ y: CGFloat, place: CGFloat, count: Int) -> Int {
        let rows = (y + place - DemoGroup.headingHeight) / DemoHeights.same.height(of: 0)
        return min(count, max(0, Int((rows + 0.5).rounded(.down))))
    }

    /// Where the line belongs then: between two rows, and all of it in the list.
    nonisolated static func line(below rows: Int, place: CGFloat) -> CGFloat {
        let y = DemoGroup.headingHeight + CGFloat(rows) * DemoHeights.same.height(of: 0) - place
        return min(max(y, 1), size.height - 1)
    }

    /// Whether the line is where the item would land if the pointer let go here.
    func isLineRight(_ look: Look, pointer: CGPoint) -> Bool {
        let rows = Self.rowsAbove(pointer.y, place: look.place, count: model.long[0].items.count)
        return look.line.map { abs($0 - Self.line(below: rows, place: look.place)) <= 1.5 } ?? false
    }

    /// The middle of a row while the list is at its start, right at its left edge.
    static func row(_ index: Int) -> CGPoint {
        CGPoint(x: 40, y: DemoGroup.headingHeight + (CGFloat(index) + 0.5) * DemoHeights.same.height(of: 0))
    }

    /// Waits until the list stands still.
    /// - Returns: whether it did within the limit.
    func isStill(for seconds: Double = 0.3, limit: Double = 3) async throws -> Bool {
        var last = place, since = CACurrentMediaTime()
        let end = since + limit
        while CACurrentMediaTime() - since < seconds {
            guard CACurrentMediaTime() < end else { return false }
            try await Task.sleep(for: .milliseconds(5))
            if place != last { (last, since) = (place, CACurrentMediaTime()) }
        }
        return true
    }
}
