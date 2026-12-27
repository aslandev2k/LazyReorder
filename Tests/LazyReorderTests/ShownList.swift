import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

struct Item: Identifiable, Equatable {
    let id: Int
    var height: CGFloat = 40
    /// Wider than the list, if given.
    var width: CGFloat?
    var hasField = false
    var isLocked = false
}

struct Part: Identifiable, Equatable {
    let id: Int
    var items: [Item]
}

@Observable final class Model {
    var parts: [Part]
    @ObservationIgnored var moves: [LazyReorderMove<Int, Int>] = []
    /// What the app does in its move.
    @ObservationIgnored var onMove: (Model, LazyReorderMove<Int, Int>) -> Void = { $1.apply(to: &$0.parts, items: \.items) }
    @ObservationIgnored var rowsEvaluated = 0
    /// The item of each of those rows, in order.
    @ObservationIgnored var evaluated: [Int] = []
    init(_ parts: [Part]) { self.parts = parts }

    static func long(_ height: (Int) -> CGFloat = { _ in 40 }) -> Model {
        Model((0..<20).map { part in Part(id: part, items: (part * 500 ..< part * 500 + 500).map { Item(id: $0, height: height($0)) }) })
    }
}

/// Item 5 is red, the others are white. It counts how often it is evaluated, and keeps a state of its own.
struct TestRow: View {
    let item: Item
    let model: Model
    @State private var born = 0
    private static var births = 0

    var body: some View {
        let _ = model.rowsEvaluated += 1
        let _ = model.evaluated.append(item.id)
        HStack(spacing: 0) {
            // As wide as its own state says: a new identity would show. Never less than 11, so that a part of
            // a row from 10 on has some of it, whatever was built before.
            Color.black.frame(width: CGFloat(born), height: 4)
            if item.hasField { TextField("", text: .constant("text")).frame(width: 60) }
            Spacer(minLength: 0)
        }
        .frame(width: item.width)
        .frame(maxWidth: .infinity, minHeight: item.height, maxHeight: item.height)
        .background(item.id == 5 ? Color(red: 1, green: 0, blue: 0) : Color.white)
        .onAppear { if born == 0 { Self.births = Self.births % 50 + 1; born = Self.births + 10 } }
    }
}

struct TestList<Picture: View>: View {
    let model: Model
    let state: DragState<Int, Int>
    var spacing: CGFloat = 0
    var pulse = false
    var picture: ((Item) -> Picture)?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: spacing) {
                ForEach(model.parts) { part in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(part.items, in: part.id) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, Picture>(groups: model.parts.map(\.id), pulse: pulse, move: { model.moves.append($0); model.onMove(model, $0) }, picture: picture, state: state))
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

/// Whether a scroll view in this one has something in it.
func hasContent(_ view: NSView) -> Bool {
    (view as? NSScrollView).map { ($0.documentView?.frame.height ?? 0) > 0 } ?? view.subviews.contains(where: hasContent)
}

/// What a drag knows and has drawn, to tell whether a list still changes.
struct Seen: Equatable {
    let rows: [AnyHashable: CGRect], dimmed: [AnyHashable: Bool], spaces: [AnyHashable: CGRect]
    let bounds: CGRect?, line: CGRect?, area: CGRect?
    let held: AnyHashable?, isPictured: Bool, isLanding: Bool, pointer: CGPoint, pulses: Int

    init<ItemID, GroupID>(_ state: DragState<ItemID, GroupID>) {
        var rows: [AnyHashable: CGRect] = [:], dimmed: [AnyHashable: Bool] = [:], spaces: [AnyHashable: CGRect] = [:]
        for (id, link) in state.links { (rows[id], dimmed[id]) = (link.row?.frame, link.isDimmed) }
        for (group, link) in state.spaces { spaces[group] = link.space?.frame }
        (self.rows, self.dimmed, self.spaces) = (rows, dimmed, spaces)
        (bounds, line, area) = (state.bounds, state.line, state.area)
        (held, isPictured, isLanding) = (state.held.map { AnyHashable($0) }, state.picture != nil, state.isLanding)
        (pointer, pulses) = (state.pointer, state.stage?.pulses.count ?? 0)
    }
}

// SwiftUI tells nobody that it is done with a change: rows are built and placed over several turns. So no test waits for
// a time of its own choice. It waits until what it needs is so, and until what `seen` tells has then stood still for
// `still` turns. Where nothing is to happen at all, those turns are the time in which it could.

/// How long such a wait may take. One that takes longer fails, and says what was missing.
let waitLimit = Duration.seconds(5)
/// Also this many turns at least, however long a busy machine takes for one.
private let leastTurns = 100

/// Turns of the main thread, made by `turn`. What was put off with a `Task` does not run in them: see `sleepUntil`.
/// - Returns: how many there were.
@discardableResult
func turnUntil<Value: Equatable>(
    _ what: Comment = "the list did not stand still", still: Int = 0, limit: Duration = waitLimit, sourceLocation: SourceLocation = #_sourceLocation,
    seen: () -> Value, isSo: () -> Bool = { true }, turn: () -> Void
) -> Int {
    let end = ContinuousClock.now + limit
    var last = seen(), quiet = 0, turns = 0
    while quiet < still || !isSo() {
        if turns >= still + leastTurns, .now >= end {
            Issue.record("waited in vain: \(isSo() ? "the list did not stand still" : what)", sourceLocation: sourceLocation)
            break
        }
        turn()
        turns += 1
        let now = seen()
        (quiet, last) = (now == last ? quiet + 1 : 0, now)
    }
    return turns
}

/// The same with sleeps in place of turns, so that what was put off runs too.
/// - Parameter turn: what is done after each sleep, to lay out the views.
@discardableResult
func sleepUntil<Value: Equatable>(
    _ what: Comment = "the list did not stand still", still: Int = 0, every: Duration = .milliseconds(8), limit: Duration = waitLimit,
    sourceLocation: SourceLocation = #_sourceLocation, seen: () -> Value, isSo: () -> Bool = { true }, turn: () -> Void = {}
) async throws -> Int {
    let end = ContinuousClock.now + limit
    var last = seen(), quiet = 0, turns = 0
    while quiet < still || !isSo() {
        if turns >= still + leastTurns, .now >= end {
            Issue.record("waited in vain: \(isSo() ? "the list did not stand still" : what)", sourceLocation: sourceLocation)
            break
        }
        try await Task.sleep(for: every)
        turn()
        turns += 1
        let now = seen()
        (quiet, last) = (now == last ? quiet + 1 : 0, now)
    }
    return turns
}

/// A list in a window that is never put on screen, 300 wide and 400 high. The drag is told to its state:
/// a window that is not shown gets no mouse events. So the gesture itself is not tested here.
final class ShownList {
    static let size = CGSize(width: 300, height: 400)
    let model: Model
    let state = DragState<Int, Int>()
    let window: NSWindow
    let view: NSView
    /// A wait, a scroll, a turn or a drop, to do the same to another list.
    enum Step {
        case settle(Int), scroll(CGFloat), move(LazyReorderMove<Int, Int>)
        /// With where the list was after it: the library moves it with no `scroll(to:)`.
        case turn(place: CGFloat)
    }
    /// Since it was first shown: what `settle`, `scroll(to:)`, `turn` and `drop` of this type did, and nothing else. Not
    /// noted: a drag, a change of the parts that is not a drop's, a scroll of the clip view itself.
    private(set) var steps: [Step] = []

    init<Picture: View>(_ model: Model, spacing: CGFloat = 0, direction: LayoutDirection = .leftToRight, pulse: Bool = false, isMotionReduced: Bool = false, scale: CGFloat? = nil, picture: ((Item) -> Picture)?) {
        self.model = model
        window = Self.window()
        let host = NSHostingView(rootView: TestList(model: model, state: state, spacing: spacing, pulse: pulse, picture: picture)
            .environment(\.layoutDirection, direction)
            // Pixels in a point. Not given: as the screen has them.
            .transformEnvironment(\.displayScale) { if let scale { $0 = scale } }
            // Only the system can set the public one.
            .environment(\._accessibilityReduceMotion, isMotionReduced))
        host.sizingOptions = []
        view = host
        window.contentView = view
        waitForTheRows()
    }

    convenience init(_ model: Model, spacing: CGFloat = 0, direction: LayoutDirection = .leftToRight, pulse: Bool = false, isMotionReduced: Bool = false, scale: CGFloat? = nil) {
        self.init(model, spacing: spacing, direction: direction, pulse: pulse, isMotionReduced: isMotionReduced, scale: scale, picture: Optional<(Item) -> EmptyView>.none)
    }

    /// A list of another shape, in the same window.
    init(_ model: Model, @ViewBuilder content: (Model, DragState<Int, Int>) -> some View) {
        self.model = model
        window = Self.window()
        let host = NSHostingView(rootView: content(model, state))
        host.sizingOptions = []
        view = host
        window.contentView = view
        waitForTheRows()
    }

    /// A list without the library, or with a state of its own, tells this one nothing: it has its evaluated rows to tell,
    /// or else only what is in its scroll view.
    private func waitForTheRows() {
        func isThere() -> Bool { !state.links.isEmpty || !state.spaces.isEmpty || model.rowsEvaluated > 0 || state.stage == nil && hasContent(view) }
        turnUntil("the rows of the new list are there", still: 20, seen: seen, isSo: isThere, turn: layOutAndRun)
        steps = []
    }

    private static func window() -> NSWindow {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    func close() {
        #expect(!window.isVisible)
        window.contentView = nil
    }

    /// One turn of the main thread, as after an event: what is shown then is the next frame.
    func turn() {
        view.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0, false)
        view.layoutSubtreeIfNeeded()
        steps.append(.turn(place: scroller?.contentView.bounds.minY ?? 0))
    }

    /// Waits until the list has stood still for so many turns. What a test expects of it, it says after that.
    func settle(_ turns: Int = 6) {
        steps.append(.settle(turns))
        turnUntil(still: turns, seen: seen, turn: layOutAndRun)
    }

    /// Waits until something is so, and the list has stood still after it.
    func wait(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until isSo: () -> Bool) {
        let turns = turnUntil(what, still: 2, sourceLocation: sourceLocation, seen: seen, isSo: isSo, turn: layOutAndRun)
        steps.append(.settle(turns))
    }

    /// Lets what the library put off run: it waits behind a test that never gives way. Only for what nothing tells
    /// of, mostly that nothing came of it. What the library puts off, it puts off by 8 ms at most: this is later, and
    /// runs in the order of its time. What is to come is waited for with `waitForLater`.
    func rest() async throws {
        try await Task.sleep(for: .milliseconds(20))
        settle(2)
    }

    /// Waits for what the library puts off to later.
    func waitForLater(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until isSo: () -> Bool) async throws {
        let turns = try await sleepUntil(what, every: .milliseconds(5), sourceLocation: sourceLocation, seen: seen, isSo: isSo) { view.layoutSubtreeIfNeeded() }
        steps.append(.settle(turns))
    }

    private func layOutAndRun() {
        view.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
    }

    private struct Now: Equatable {
        let drag: Seen, evaluated: Int, moves: Int, place: CGPoint?
    }

    private func seen() -> Now {
        Now(drag: Seen(state), evaluated: model.rowsEvaluated, moves: model.moves.count, place: scroller?.contentView.bounds.origin)
    }

    var scroller: NSScrollView? {
        func find(_ view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first }
        return find(view)
    }

    func scroll(to y: CGFloat) {
        guard scroller != nil else { return }
        steps.append(.scroll(y))
        put(at: y)
        // One turn, as after an event.
        layOutAndRun()
    }

    private func put(at y: CGFloat) {
        guard let scroller else { return }
        scroller.contentView.scroll(to: CGPoint(x: 0, y: y))
        scroller.reflectScrolledClipView(scroller.contentView)
    }

    /// A step of another list, done to this one with no drag.
    func redo(_ step: Step) {
        switch step {
        case .settle(let turns): settle(turns)
        case .scroll(let y): scroll(to: y)
        case .move(let move): model.onMove(model, move)
        case .turn(let place):
            turn()
            put(at: place)
        }
    }

    /// Two movements to the same point: with the second one the row is dimmed and the line there.
    func drag(_ from: CGPoint, _ to: CGPoint, takesPicture: Bool = true) {
        for _ in 0..<2 { state.drag(from: from, to: to, takesPicture: takesPicture) }
    }
    func drop(_ point: CGPoint) {
        state.drop(at: point) { self.steps.append(.move($0)); self.model.moves.append($0); self.model.onMove(self.model, $0) }
    }

    /// What is shown now, one pixel for a point.
    func picture() -> NSBitmapImageRep {
        let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(Self.size.width), pixelsHigh: Int(Self.size.height), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        picture.size = Self.size
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    enum Paint { case red, pale, green, other }

    /// The colors of one column of the picture, from the top.
    func column(_ x: Int, of picture: NSBitmapImageRep? = nil) -> [Paint] {
        let picture = picture ?? self.picture()
        return (0..<picture.pixelsHigh).map { y in
            guard let color = picture.colorAt(x: x, y: y) else { return .other }
            let (r, g, b, a) = (color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
            if g > 0.7, r < 0.6, b < 0.6, a > 0.7 { return .green }
            if r > 0.7, g < 0.4, b < 0.4 { return a > 0.8 ? .red : a > 0.3 ? .pale : .other }
            return .other
        }
    }

    /// First and last row of pixels with a color.
    func rows(_ paint: Paint, x: Int = 290) -> ClosedRange<Int>? {
        let column = column(x)
        guard let first = column.firstIndex(of: paint), let last = column.lastIndex(of: paint) else { return nil }
        return first...last
    }
}
