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

struct ItemGroup: Identifiable, Equatable {
    let id: Int
    var items: [Item]
}

@Observable final class ListModel {
    var groups: [ItemGroup]
    @ObservationIgnored var moves: [LazyReorderMove<Int, Int>] = []
    /// What the app does in its move.
    @ObservationIgnored var onMove: (ListModel, LazyReorderMove<Int, Int>) -> Void = { $1.apply(to: &$0.groups, items: \.items) }
    @ObservationIgnored var rowEvaluationCount = 0
    /// The item of each of those rows, in order.
    @ObservationIgnored var evaluatedItemIDs: [Int] = []
    /// What the app was told of its drags, by a list that is told, and what it does then.
    @ObservationIgnored var toldDrags: [LazyReorderDrag<Int, Int>] = []
    @ObservationIgnored var onDragChange: (LazyReorderDrag<Int, Int>) -> Void = { _ in }
    func noteDragChange(_ drag: LazyReorderDrag<Int, Int>) {
        toldDrags.append(drag)
        onDragChange(drag)
    }
    /// What was told of each drag but that its target changed.
    var toldBeginsAndEnds: [LazyReorderDragEvent] { toldDrags.map(\.event).filter { $0 != .targetChanged } }
    init(_ groups: [ItemGroup]) { self.groups = groups }

    static func twentyGroupsOf500(height heightOfItem: (Int) -> CGFloat = { _ in 40 }) -> ListModel {
        ListModel((0..<20).map { groupIndex in ItemGroup(id: groupIndex, items: (groupIndex * 500 ..< groupIndex * 500 + 500).map { Item(id: $0, height: heightOfItem($0)) }) })
    }
}

/// Item 5 is red, the others are white. It counts how often it is evaluated, and keeps a state of its own.
struct TestRow: View {
    let item: Item
    let model: ListModel
    @State private var stateIdentity = 0
    private static var issuedIdentityCount = 0

    var body: some View {
        let _ = model.rowEvaluationCount += 1
        let _ = model.evaluatedItemIDs.append(item.id)
        HStack(spacing: 0) {
            // As wide as its own state says: a new identity would show. Never less than 11, so that a part of
            // a row from 10 on has some of it, whatever was built before.
            Color.black.frame(width: CGFloat(stateIdentity), height: 4)
            if item.hasField { TextField("", text: .constant("text")).frame(width: 60) }
            Spacer(minLength: 0)
        }
        .frame(width: item.width)
        .frame(maxWidth: .infinity, minHeight: item.height, maxHeight: item.height)
        .background(item.id == 5 ? Color(red: 1, green: 0, blue: 0) : Color.white)
        .onAppear { if stateIdentity == 0 { Self.issuedIdentityCount = Self.issuedIdentityCount % 50 + 1; stateIdentity = Self.issuedIdentityCount + 10 } }
    }
}

struct TestList<Picture: View>: View {
    let model: ListModel
    let state: DragState<Int, Int>
    var spacing: CGFloat = 0
    var showsDropPulse = false
    var preview: ((Item) -> Picture)?
    var isToldOfDrags = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: spacing) {
                ForEach(model.groups) { group in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, Picture>(groupIDs: model.groups.map(\.id), showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) }, preview: preview, state: state, onDragChange: isToldOfDrags ? { model.noteDragChange($0) } : nil))
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

/// Whether a scroll view in this one has something in it.
func hasContent(_ view: NSView) -> Bool {
    (view as? NSScrollView).map { ($0.documentView?.frame.height ?? 0) > 0 } ?? view.subviews.contains(where: hasContent)
}

/// What a drag knows and has drawn, to tell whether a list still changes.
struct DragSnapshot: Equatable {
    let rows: [AnyHashable: CGRect], dimmed: [AnyHashable: Bool], emptyGroups: [AnyHashable: CGRect]
    let bounds: CGRect?, line: CGRect?, area: CGRect?
    let held: AnyHashable?, isPictured: Bool, isLanding: Bool, pointer: CGPoint, pulses: Int

    init<ItemID, GroupID>(_ state: DragState<ItemID, GroupID>) {
        var rows: [AnyHashable: CGRect] = [:], dimmed: [AnyHashable: Bool] = [:], emptyGroups: [AnyHashable: CGRect] = [:]
        for (id, record) in state.rowRecords { (rows[id], dimmed[id]) = (record.row?.frame, record.isDimmed) }
        for (group, record) in state.emptyGroups { emptyGroups[group] = record.emptyGroup?.frame }
        (self.rows, self.dimmed, self.emptyGroups) = (rows, dimmed, emptyGroups)
        (bounds, line, area) = (state.containerBounds, state.line, state.highlight)
        (held, isPictured, isLanding) = (state.heldItemID.map { AnyHashable($0) }, state.heldPicture != nil, state.areAnimationsDisabled)
        (pointer, pulses) = (state.pointer, state.overlay?.startedPulses.count ?? 0)
    }
}

// SwiftUI tells nobody that it is done with a change: rows are built and placed over several turns. So no test waits for
// a time of its own choice. It waits until what it needs is so, and until what `snapshot` tells has then stood still for
// `stillTurns` turns. Where nothing is to happen at all, those turns are the time in which it could.

/// How long such a wait may take. One that takes longer fails, and says what was missing.
let waitLimit = Duration.seconds(5)
/// Also this many turns at least, however long a busy machine takes for one.
private let leastTurns = 100

/// How a wait that ends in vain fails its test. The tests of the waits themselves read what is said instead.
private nonisolated func failTest(_ message: Comment, at sourceLocation: SourceLocation) {
    Issue.record(message, sourceLocation: sourceLocation)
}

/// Turns of the main thread, made by `turn`. What was put off with a `Task` does not run in them: see `sleepUntil`.
/// - Returns: how many there were.
@discardableResult
func turnUntil<Value: Equatable>(
    _ what: Comment = "the list did not stand still", stillTurns: Int = 0, limit: Duration = waitLimit, sourceLocation: SourceLocation = #_sourceLocation,
    reportFailure: (Comment, SourceLocation) -> Void = failTest(_:at:), snapshot takeSnapshot: () -> Value, condition isMet: () -> Bool = { true }, turn: () -> Void
) -> Int {
    let end = ContinuousClock.now + limit
    var last = takeSnapshot(), quiet = 0, turns = 0
    while quiet < stillTurns || !isMet() {
        if turns >= stillTurns + leastTurns, .now >= end {
            reportFailure("waited in vain: \(isMet() ? "the list did not stand still" : what)", sourceLocation)
            break
        }
        turn()
        turns += 1
        let now = takeSnapshot()
        (quiet, last) = (now == last ? quiet + 1 : 0, now)
    }
    return turns
}

/// The same with sleeps in place of turns, so that what was put off runs too.
/// - Parameter turn: what is done after each sleep, to lay out the views.
@discardableResult
func sleepUntil<Value: Equatable>(
    _ what: Comment = "the list did not stand still", stillTurns: Int = 0, interval: Duration = .milliseconds(8), limit: Duration = waitLimit,
    sourceLocation: SourceLocation = #_sourceLocation, reportFailure: (Comment, SourceLocation) -> Void = failTest(_:at:),
    snapshot: () -> Value, condition: () -> Bool = { true }, turn: () -> Void = {}
) async throws -> Int {
    let end = ContinuousClock.now + limit
    var last = snapshot(), quiet = 0, turns = 0
    while quiet < stillTurns || !condition() {
        if turns >= stillTurns + leastTurns, .now >= end {
            reportFailure("waited in vain: \(condition() ? "the list did not stand still" : what)", sourceLocation)
            break
        }
        try await Task.sleep(for: interval)
        turn()
        turns += 1
        let now = snapshot()
        (quiet, last) = (now == last ? quiet + 1 : 0, now)
    }
    return turns
}

/// A list in a window that is never put on screen, 300 wide and 400 high. The drag is told to its state:
/// a window that is not shown gets no mouse events. So the gesture itself is not tested here.
final class HiddenWindowList {
    static let size = CGSize(width: 300, height: 400)
    let model: ListModel
    let state = DragState<Int, Int>()
    let window: NSWindow
    let view: NSView
    /// A wait, a scroll, a turn or a drop, to do the same to another list.
    enum Step {
        case waitUntilStill(Int), scroll(CGFloat), move(LazyReorderMove<Int, Int>)
        /// With where the list was after it: the library moves it with no `scroll(to:)`.
        case turn(scrollOffset: CGFloat)
    }
    /// Since it was first shown: what `waitUntilStill`, `scroll(to:)`, `turn` and `drop` of this type did, and nothing
    /// else. Not noted: a drag, a change of the groups that is not a drop's, a scroll of the clip view itself.
    private(set) var recordedSteps: [Step] = []

    init<Picture: View>(_ model: ListModel, spacing: CGFloat = 0, direction: LayoutDirection = .leftToRight, showsDropPulse: Bool = false, isMotionReduced: Bool = false, scale: CGFloat? = nil, preview: ((Item) -> Picture)?) {
        self.model = model
        window = Self.window()
        let host = NSHostingView(rootView: TestList(model: model, state: state, spacing: spacing, showsDropPulse: showsDropPulse, preview: preview)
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

    convenience init(_ model: ListModel, spacing: CGFloat = 0, direction: LayoutDirection = .leftToRight, showsDropPulse: Bool = false, isMotionReduced: Bool = false, scale: CGFloat? = nil) {
        self.init(model, spacing: spacing, direction: direction, showsDropPulse: showsDropPulse, isMotionReduced: isMotionReduced, scale: scale, preview: Optional<(Item) -> EmptyView>.none)
    }

    /// A list of another shape, in the same window.
    init(_ model: ListModel, @ViewBuilder content: (ListModel, DragState<Int, Int>) -> some View) {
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
        func isThere() -> Bool { !state.rowRecords.isEmpty || !state.emptyGroups.isEmpty || model.rowEvaluationCount > 0 || state.overlay == nil && hasContent(view) }
        turnUntil("the rows of the new list are there", stillTurns: 20, snapshot: currentSnapshot, condition: isThere, turn: layOutAndRun)
        recordedSteps = []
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
        recordedSteps.append(.turn(scrollOffset: scrollView?.contentView.bounds.minY ?? 0))
    }

    /// Waits until the list has stood still for so many turns. What a test expects of it, it says after that.
    func waitUntilStill(_ turns: Int = 6) {
        recordedSteps.append(.waitUntilStill(turns))
        turnUntil(stillTurns: turns, snapshot: currentSnapshot, turn: layOutAndRun)
    }

    /// Waits until something is so, and the list has stood still after it.
    func wait(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) {
        let turns = turnUntil(what, stillTurns: 2, sourceLocation: sourceLocation, snapshot: currentSnapshot, condition: condition, turn: layOutAndRun)
        recordedSteps.append(.waitUntilStill(turns))
    }

    /// Lets what the library put off run: it waits behind a test that never gives way. Only for what nothing tells
    /// of, mostly that nothing came of it. What the library puts off, it puts off by a frame at most: this is later, and
    /// runs in the order of its time. What is to come is waited for with `waitForDelayedWork`.
    func runDelayedWork() async throws {
        try await Task.sleep(for: .milliseconds(20))
        waitUntilStill(2)
    }

    /// Waits for what the library puts off to later.
    func waitForDelayedWork(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) async throws {
        let turns = try await sleepUntil(what, interval: .milliseconds(5), sourceLocation: sourceLocation, snapshot: currentSnapshot, condition: condition) { view.layoutSubtreeIfNeeded() }
        recordedSteps.append(.waitUntilStill(turns))
    }

    private func layOutAndRun() {
        view.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
    }

    private struct ListSnapshot: Equatable {
        let drag: DragSnapshot, evaluated: Int, moves: Int, scrollOffset: CGPoint?
    }

    private func currentSnapshot() -> ListSnapshot {
        ListSnapshot(drag: DragSnapshot(state), evaluated: model.rowEvaluationCount, moves: model.moves.count, scrollOffset: scrollView?.contentView.bounds.origin)
    }

    var scrollView: NSScrollView? {
        func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
        return firstScrollView(in: view)
    }

    func scroll(to y: CGFloat) {
        guard scrollView != nil else { return }
        recordedSteps.append(.scroll(y))
        setScrollOffset(y)
        // One turn, as after an event.
        layOutAndRun()
    }

    private func setScrollOffset(_ y: CGFloat) {
        guard let scrollView else { return }
        scrollView.contentView.scroll(to: CGPoint(x: 0, y: y))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    /// A step of another list, done to this one with no drag.
    func replay(_ step: Step) {
        switch step {
        case .waitUntilStill(let turns): waitUntilStill(turns)
        case .scroll(let y): scroll(to: y)
        case .move(let move): model.onMove(model, move)
        case .turn(let scrollOffset):
            turn()
            setScrollOffset(scrollOffset)
        }
    }

    /// Two movements to the same point: with the second one the row is dimmed and the line there.
    func hold(from start: CGPoint, at end: CGPoint, takesPicture: Bool = true) {
        for _ in 0..<2 { state.drag(from: start, to: end, takesPicture: takesPicture) }
    }
    func drop(_ point: CGPoint) {
        state.drop(at: point) { self.recordedSteps.append(.move($0)); self.model.moves.append($0); self.model.onMove(self.model, $0) }
    }

    /// What is shown now, one pixel for a point.
    func renderedImage() -> NSBitmapImageRep { Self.renderedImage(of: view) }

    /// Also for a list of this size in another window.
    static func renderedImage(of view: NSView) -> NSBitmapImageRep {
        let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        picture.size = size
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    enum PixelColor { case red, dimmedRed, green, other }

    /// The colors of one column of the picture, from the top.
    func colors(inPixelColumn x: Int, of picture: NSBitmapImageRep? = nil) -> [PixelColor] {
        let picture = picture ?? self.renderedImage()
        return (0..<picture.pixelsHigh).map { Self.color(x: x, y: $0, of: picture) }
    }

    static func color(x: Int, y: Int, of picture: NSBitmapImageRep) -> PixelColor {
        guard let color = picture.colorAt(x: x, y: y) else { return .other }
        let (r, g, b, a) = (color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
        if g > 0.7, r < 0.6, b < 0.6, a > 0.7 { return .green }
        if r > 0.7, g < 0.4, b < 0.4 { return a > 0.8 ? .red : a > 0.3 ? .dimmedRed : .other }
        return .other
    }

    /// First and last row of pixels with a color.
    func pixelRows(of paint: PixelColor, x: Int = 290) -> ClosedRange<Int>? {
        let column = colors(inPixelColumn: x)
        guard let first = column.firstIndex(of: paint), let last = column.lastIndex(of: paint) else { return nil }
        return first...last
    }
}
