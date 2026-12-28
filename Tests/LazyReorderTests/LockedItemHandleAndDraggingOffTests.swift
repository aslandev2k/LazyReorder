import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// The lock of one item, looked at only by those who ask for this item.
@Observable private final class OwnLock { var isOn = false }

/// Rows of 40 with a button at the left end and up to two handles at the right one.
@Observable private final class LockModel {
    var items: [Item]
    var locked: Set<Int> = []
    /// Locks no view looks at.
    @ObservationIgnored var hiddenLocks: Set<Int> = []
    @ObservationIgnored let ownLocks: [OwnLock]
    var handles = 0
    /// The handles are at the upper edge of a row, not in its middle.
    var handlesAreAtTheTop = false
    /// The handles are 36 by 16 and drawn turned, and mirrored if so.
    var handleRotation: HandleRotation?
    /// Whether the handles are buttons.
    var handlesAreButtons = false
    var isEnabled = true
    /// A row above the list's own ones that is none of the library, with a handle.
    var hasHeading = false
    /// How large the rows are drawn.
    var scale: CGFloat = 1
    @ObservationIgnored var clicks: [Int] = []
    @ObservationIgnored var handleClicks: [Int] = []
    @ObservationIgnored var moves: [LazyReorderMove<Int, LazyReorderSingleGroup>] = []
    @ObservationIgnored var rowEvaluationCount = 0

    init(_ count: Int = 1_000) {
        items = (0..<count).map { Item(id: $0) }
        ownLocks = (0..<count).map { _ in OwnLock() }
    }

    func canDrag(_ item: Item) -> Bool {
        !locked.contains(item.id) && !hiddenLocks.contains(item.id) && !ownLocks[item.id].isOn
    }
}

nonisolated private struct HandleRotation: Equatable, Sendable {
    var degrees = 0.0
    var isMirrored = false
}

private struct LockRow: View {
    let item: Item
    let model: LockModel

    var body: some View {
        let _ = model.rowEvaluationCount += 1
        HStack(spacing: 0) {
            Button { model.clicks.append(item.id) } label: { Color.blue.frame(width: 60, height: 40) }
                .buttonStyle(.plain)
            Spacer(minLength: 0)
            if model.handles > 1 { handle }
            Color.white.frame(width: 40, height: 40)
            if model.handles > 0 { handle }
        }
        .frame(height: item.height, alignment: model.handlesAreAtTheTop ? .top : .center)
        .background(Color.white)
        .contextMenu { Button("Rename") {} }
    }

    @ViewBuilder private var handle: some View {
        if let rotation = model.handleRotation {
            Color.gray.frame(width: 36, height: 16)
                .lazyReorderHandle()
                .rotationEffect(.degrees(rotation.degrees))
                .scaleEffect(x: rotation.isMirrored ? -1 : 1, y: rotation.isMirrored ? -1 : 1)
        } else if model.handlesAreButtons {
            Button { model.handleClicks.append(item.id) } label: { Color.gray.frame(width: 24, height: 24) }
                .buttonStyle(.plain)
                .lazyReorderHandle()
        } else {
            Color.gray.frame(width: 24, height: 24)
                .onTapGesture { model.handleClicks.append(item.id) }
                .lazyReorderHandle()
        }
    }
}

private struct LockList: View {
    let model: LockModel
    let state: DragState<Int, LazyReorderSingleGroup>

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if model.hasHeading { Color.white.frame(height: 40).lazyReorderHandle() }
                LazyReorderForEach(model.items, canDrag: model.canDrag) { LockRow(item: $0, model: model) }
            }
            .scaleEffect(model.scale, anchor: .topLeading)
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, LazyReorderSingleGroup, EmptyView>(
            groupIDs: [LazyReorderSingleGroup()], isEnabled: model.isEnabled, showsDropPulse: false, move: { model.moves.append($0); $0.apply(to: &model.items) }, preview: nil, state: state
        ))
    }
}

/// A list of 300 by 400 that gets mouse events, in a window beside every screen.
private final class MouseDrivenLockList {
    let model: LockModel
    let state = DragState<Int, LazyReorderSingleGroup>()
    let window: NSWindow
    let host: NSView

    init(_ model: LockModel, direction: LayoutDirection = .leftToRight) async throws {
        self.model = model
        let host = NSHostingView(rootView: LockList(model: model, state: state).environment(\.layoutDirection, direction))
        host.sizingOptions = []
        self.host = host
        window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        #expect(window.screen == nil)
        try await wait("the rows are placed") { state.rowRecords.count >= min(model.items.count, 9) && state.rowRecords.values.allSatisfy { $0.row != nil } }
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    /// An event tells of no end of its work, and after some nothing is to happen: waits until the list has stood still
    /// for some turns, which are also the time in which something could come.
    func waitUntilStill() async throws {
        struct LockListSnapshot: Equatable { let drag: DragSnapshot, moves: Int, clicks: [Int], handleClicks: [Int] }
        try await sleepUntil(
            stillTurns: 5, interval: .milliseconds(4), snapshot: { LockListSnapshot(drag: DragSnapshot(state), moves: model.moves.count, clicks: model.clicks, handleClicks: model.handleClicks) },
            turn: host.layoutSubtreeIfNeeded
        )
    }

    func wait(_ what: String, until condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < end else { Issue.record("not in 5 s: \(what)"); return }
            try await Task.sleep(for: .milliseconds(4))
            host.layoutSubtreeIfNeeded()
        }
    }

    func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        ))
    }

    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) async throws {
        window.sendEvent(try event(type, CGPoint(x: x, y: y)))
        try await waitUntilStill()
    }

    /// Presses and moves far enough for a drag, up or down as needed. The button stays down.
    func hold(_ x: CGFloat, _ y: CGFloat, to end: CGFloat) async throws {
        try await mouse(.leftMouseDown, x, y)
        for part in [0.3, 0.6, 1, 1] { try await mouse(.leftMouseDragged, x, y + (end - y) * part) }
    }

    /// The whole of a drag.
    /// - Returns: the item that was held.
    func dragAndDrop(_ x: CGFloat, _ y: CGFloat, to end: CGFloat) async throws -> Int? {
        try await hold(x, y, to: end)
        let held = state.heldItemID
        try await mouse(.leftMouseUp, x, end)
        #expect(isDragCleared)
        return held
    }

    func click(_ x: CGFloat, _ y: CGFloat, shake: CGFloat = 0) async throws {
        try await mouse(.leftMouseDown, x, y)
        if shake > 0 { try await mouse(.leftMouseDragged, x, y + shake) }
        try await mouse(.leftMouseUp, x, y + shake)
    }

    var scrollView: NSScrollView? {
        func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
        return firstScrollView(in: host)
    }

    func scroll(to y: CGFloat) async throws {
        let listScrollView = try #require(scrollView)
        listScrollView.contentView.scroll(to: CGPoint(x: 0, y: y))
        listScrollView.reflectScrolledClipView(listScrollView.contentView)
        try await waitUntilStill()
    }

    /// The menu a right click here would open. To open it would wait for a hand.
    func menu(_ x: CGFloat, _ y: CGFloat) throws -> [String]? {
        host.menu(for: try event(.rightMouseDown, CGPoint(x: x, y: y)))?.items.map(\.title)
    }

    var isDragCleared: Bool {
        state.heldItemID == nil && state.line == nil && state.heldPicture == nil && state.overlay?.shownPictureLayer == nil && state.rowRecords.values.allSatisfy { $0.isDimmed != true }
    }
}

/// Where the last handle is, and the one before it.
private let lastHandleX: CGFloat = 288, firstHandleX: CGFloat = 224
/// Between the button and the handles.
private let xBesideHandles: CGFloat = 140

// In a suite that runs one test at a time: two windows that get mouse events in turns lose some of them.
extension HiddenWindowListTests {
    @Suite(.serialized) struct LockedItemTests {
        @Test func aLockedItemStaysAndIsPassed() async throws {
            let model = LockModel()
            model.locked = [2]
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try await list.dragAndDrop(xBesideHandles, 90, to: 190) == nil)
            #expect(model.moves.isEmpty && model.items.map(\.id) == Array(0..<1_000))
            // Its clicks: a steady and a shaky one.
            try await list.click(30, 100)
            try await list.click(30, 100, shake: 3)
            #expect(model.clicks == [2, 2])
            // Others go past it, and it is a place like any other.
            let before = list.state.rowRecords.compactMapValues(\.row?.frame)
            try await list.hold(xBesideHandles, 50, to: 110)
            #expect(list.state.heldItemID == 1 && list.state.line?.midY == 120)
            #expect(list.state.rowRecords.compactMapValues(\.row?.frame) == before)
            try await list.mouse(.leftMouseUp, xBesideHandles, 110)
            #expect(model.moves == [LazyReorderMove(itemID: 1, groupID: LazyReorderSingleGroup(), nextItemID: 3)])
            // The lock goes with the item, which now stands at 40.
            #expect(try await list.dragAndDrop(xBesideHandles, 50, to: 190) == nil)
            #expect(try await list.dragAndDrop(xBesideHandles, 90, to: 10) == 1)
            #expect(model.items.prefix(4).map(\.id) == [1, 0, 2, 3])
        }

        /// Not even for a moment: no picture of it is taken.
        @Test func aLockedItemIsNeverHeld() async throws {
            let model = LockModel()
            model.locked = [2]
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            for (y, held) in [(90.0, nil), (130.0, 3)] as [(CGFloat, Int?)] {
                list.state.drag(from: CGPoint(x: xBesideHandles, y: y), to: CGPoint(x: xBesideHandles, y: y + 10), takesPicture: true)
                #expect(list.state.heldItemID == held && (list.state.heldPicture != nil) == (held != nil))
                list.state.drop(at: CGPoint(x: xBesideHandles, y: y + 10)) { _ in Issue.record("its own place is no move") }
            }
        }

            @Test func aLockedItemHasItsMenu() async throws {
            let model = LockModel(2)
            model.locked = [1]
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try list.menu(xBesideHandles, 20) == ["Rename"])
            #expect(try list.menu(xBesideHandles, 60) == ["Rename"], "the locked one")
            // Below the rows there is none, so this can tell the difference.
            #expect(try list.menu(xBesideHandles, 300) == nil)
        }

        @Test func withAllItemsLockedOnlyClicksWork() async throws {
            let model = LockModel(20)
            model.locked = Set(0..<20)
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            for y in [10.0, 130, 250] { #expect(try await list.dragAndDrop(xBesideHandles, y, to: y + 60) == nil) }
            try await list.click(30, 20)
            #expect(model.moves.isEmpty && model.clicks == [0])
            model.locked = []
            try await list.waitUntilStill()
            #expect(try await list.dragAndDrop(xBesideHandles, 10, to: 70) == 0)
            #expect(model.moves.count == 1)
        }

        /// - Parameter isScrolledAway: its row is not built any more, so only the group knows of the lock.
        @Test(arguments: [false, true]) func anItemLockedWhileItIsHeldIsLetGo(isScrolledAway: Bool) async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.hold(xBesideHandles, 90, to: 190)
            if isScrolledAway {
                try await list.scroll(to: 4_000)
                #expect(list.state.rowRecords[2] == nil)
                // An app that keeps the lock in its item.
                model.hiddenLocks = [2]
                model.items[2].isLocked = true
            } else {
                model.locked = [2]
            }
            #expect(list.state.heldItemID == 2, "until the list hears of it")
            try await list.wait("it is let go") { list.state.heldItemID == nil }
            try await list.waitUntilStill()
            #expect(list.isDragCleared)
            // What is left of that drag does nothing.
            try await list.mouse(.leftMouseDragged, xBesideHandles, 230)
            #expect(list.state.heldItemID == nil)
            try await list.mouse(.leftMouseUp, xBesideHandles, 230)
            #expect(model.moves.isEmpty)
            #expect(try await list.dragAndDrop(xBesideHandles, 130, to: 230) != nil)
            #expect(model.moves.count == 1)
        }

        /// The lock is kept beside the items, and no row of the held item is there to ask for it.
        /// - Parameter isItsOwn: each item has a lock of its own, which the rows on screen do not look at either.
        @Test(arguments: [false, true]) func aLockBesideTheItemsIsSeenWithItsRowGone(isItsOwn: Bool) async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.hold(xBesideHandles, 90, to: 190)
            // Far, and through many rows: SwiftUI keeps the last ones it took down, and what they looked at.
            for y in stride(from: 400.0, through: 16_000, by: 400) { try await list.scroll(to: y) }
            #expect(list.state.rowRecords[2] == nil && list.state.heldItemID == 2)
            // Changes that do not lock it: it is still listened to after them.
            for other in [900, 901, 102] {
                if isItsOwn { model.ownLocks[other].isOn = true } else { model.locked.insert(other) }
                try await list.waitUntilStill()
                #expect(list.state.heldItemID == 2)
            }
            if isItsOwn {
                model.ownLocks[2].isOn = false
                try await list.waitUntilStill()
                #expect(list.state.heldItemID == 2)
                model.ownLocks[2].isOn = true
            } else {
                model.locked.insert(2)
            }
            try await list.wait("it is let go") { list.state.heldItemID == nil }
            #expect(list.isDragCleared)
            try await list.mouse(.leftMouseUp, xBesideHandles, 190)
            #expect(model.moves.isEmpty)
        }

        @Test func anItemLockedOutOfSightIsLockedWhenItComesBack() async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.scroll(to: 4_000)
            #expect(list.state.rowRecords[2] == nil)
            model.locked = [2]
            try await list.waitUntilStill()
            try await list.scroll(to: 0)
            try await list.wait("its row is back") { list.state.rowRecords[2]?.row != nil }
            for (y, held) in [(90.0, nil), (130.0, 3)] as [(CGFloat, Int?)] {
                list.state.drag(from: CGPoint(x: xBesideHandles, y: y), to: CGPoint(x: xBesideHandles, y: y + 10), takesPicture: true)
                #expect(list.state.heldItemID == held)
                list.state.drop(at: CGPoint(x: xBesideHandles, y: y + 10)) { _ in Issue.record("its own place is no move") }
            }
        }

        /// What was listened to for one drag is still there in the next one, of another item.
        @Test func aLockListenedToInAnEarlierDragChangesNothing() async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.hold(xBesideHandles, 90, to: 190)
            for y in stride(from: 400.0, through: 16_000, by: 400) { try await list.scroll(to: y) }
            #expect(list.state.rowRecords[2] == nil && list.state.heldItemID == 2)
            // Off the list: no move, and the item keeps its place.
            try await list.mouse(.leftMouseUp, -20, 190)
            #expect(list.isDragCleared && model.moves.isEmpty)
            try await list.hold(xBesideHandles, 90, to: 190)
            let held = try #require(list.state.heldItemID)
            #expect(held > 300)
            model.ownLocks[2].isOn = true
            try await list.waitUntilStill()
            #expect(list.state.heldItemID == held && list.state.line != nil && list.state.overlay?.shownPictureLayer != nil)
            model.ownLocks[2].isOn = false
            model.ownLocks[2].isOn = true
            try await list.waitUntilStill()
            #expect(list.state.heldItemID == held)
            // The control: its own lock does let go of it.
            model.ownLocks[held].isOn = true
            try await list.wait("it is let go") { list.state.heldItemID == nil }
            #expect(list.isDragCleared && model.moves.isEmpty)
            try await list.mouse(.leftMouseUp, xBesideHandles, 190)
        }

        enum End: CaseIterable { case itsOwnLock, sharedLocks, turnedOff }

        /// The list scrolls by itself, at first with the row of the item still there, then without. No display
        /// asks for a frame beside the screens, so the steps are made here.
        @Test(arguments: End.allCases, [false, true]) func lettingGoStopsTheScrolling(end: End, isFar: Bool) async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.hold(xBesideHandles, 250, to: 397)
            #expect(list.state.heldItemID == 6)
            let edges = try #require(list.state.overlay).edgeScroller
            func scrollOffset() throws -> CGFloat { try #require(list.scrollView).contentView.bounds.minY }
            for _ in 0..<(isFar ? 400 : 12) {
                edges.step(seconds: 1 / 120)
                list.host.layoutSubtreeIfNeeded()
            }
            try await list.waitUntilStill()
            #expect(try scrollOffset() > (isFar ? 2_000 : 0) && edges.isRunning && list.state.heldItemID == 6)
            #expect((list.state.rowRecords[6] == nil) == isFar)
            switch end {
            case .itsOwnLock: model.ownLocks[6].isOn = true
            case .sharedLocks: model.locked = [6]
            case .turnedOff: model.isEnabled = false
            }
            try await list.wait("it is let go") { list.state.heldItemID == nil }
            #expect(!edges.isRunning && list.isDragCleared)
            let offsetAtLetGo = try scrollOffset()
            // Neither a step that was on its way nor what is left of the drag scrolls on.
            edges.step(seconds: 1 / 120)
            try await list.mouse(.leftMouseDragged, xBesideHandles, 398)
            #expect(try scrollOffset() == offsetAtLetGo && !edges.isRunning && list.state.heldItemID == nil)
            try await list.mouse(.leftMouseUp, xBesideHandles, 398)
            #expect(model.moves.isEmpty)
        }

        /// Another item's lock is no reason to let go.
        @Test func aLockOnAnotherItemChangesNothing() async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.hold(xBesideHandles, 90, to: 190)
            model.locked = [3, 4]
            try await list.waitUntilStill()
            #expect(list.state.heldItemID == 2)
            try await list.mouse(.leftMouseUp, xBesideHandles, 190)
            #expect(model.moves.count == 1)
        }

        /// The app is asked once more at the release: no view told of this lock.
        @Test func aLockNobodyToldOfIsSeenAtTheDrop() async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.hold(xBesideHandles, 90, to: 190)
            model.hiddenLocks = [2]
            try await list.mouse(.leftMouseUp, xBesideHandles, 190)
            #expect(model.moves.isEmpty && list.isDragCleared)
        }

        /// `LazyReorderForEach($items)`: the lock is read from the app's data as it is now, which may be shorter.
        @Test func aBindingIsAskedOnlyForWhatIsThere() {
            var items = (0..<5).map { Item(id: $0) }
            let data = Binding(get: { items }, set: { items = $0 })
            var asked: [Int] = []
            let group = GroupItems<Int>.read(from: data).withCanDrag({ asked.append($0.wrappedValue.id); return $0.wrappedValue.id != 1 }, in: data)
            #expect(group.canDrag(0) && !group.canDrag(1) && asked == [0, 1])
            items.removeFirst()
            // Another item stands there now: not its lock.
            #expect(group.canDrag(0) && group.canDrag(4) && asked == [0, 1])
        }
    }

    @Suite(.serialized) struct HandleTests {
        @Test func onlyTheHandleStartsADrag() async throws {
            let model = LockModel()
            model.handles = 1
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            for x in [xBesideHandles, firstHandleX, lastHandleX - 14] { #expect(try await list.dragAndDrop(x, 60, to: 150) == nil, "at \(x)") }
            // Beside it, above and below, in the same row.
            #expect(try await list.dragAndDrop(lastHandleX, 45, to: 150) == nil)
            #expect(model.moves.isEmpty)
            #expect(try await list.dragAndDrop(lastHandleX, 60, to: 150) == 1)
            #expect(model.moves == [LazyReorderMove(itemID: 1, groupID: LazyReorderSingleGroup(), nextItemID: 4)])
            // The rest of the row works as always.
            try await list.click(30, 20)
            #expect(model.clicks == [0])
        }

        @Test func aShakyClickOnTheHandleIsAClick() async throws {
            let model = LockModel()
            model.handles = 1
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.mouse(.leftMouseDown, lastHandleX, 60)
            try await list.mouse(.leftMouseDragged, lastHandleX, 63)
            #expect(list.state.heldItemID == nil)
            try await list.mouse(.leftMouseUp, lastHandleX, 63)
            #expect(model.handleClicks == [1] && model.moves.isEmpty && list.isDragCleared)
        }

        /// Its place is known from the row, wherever that was scrolled to, also when it was taken down in between.
        @Test func theHandleIsFoundAfterAScroll() async throws {
            let model = LockModel()
            model.handles = 1
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.scroll(to: 20)
            // Row 2 is at 60 to 99 now. Its handle was at 88 to 111 and is at 68 to 91.
            #expect(try await list.dragAndDrop(lastHandleX, 96, to: 200) == nil)
            #expect(try await list.dragAndDrop(lastHandleX, 72, to: 72 + 10) == 2)
            // Twice: the second time the rows at both places were built and taken down before.
            for _ in 0..<2 {
                try await list.scroll(to: 8_000)
                #expect(try await list.dragAndDrop(lastHandleX, 60, to: 70) == 201)
                #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 70) == nil)
                try await list.scroll(to: 0)
                #expect(try await list.dragAndDrop(lastHandleX, 60, to: 70) == 1)
                #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 70) == nil)
            }
        }

        @Test func aLockedItemWithAHandleIsLocked() async throws {
            let model = LockModel()
            model.handles = 1
            model.locked = [1]
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try await list.dragAndDrop(lastHandleX, 60, to: 150) == nil)
            #expect(try await list.dragAndDrop(lastHandleX, 100, to: 190) == 2)
        }

        @Test func bothOfTwoHandlesWork() async throws {
            let model = LockModel()
            model.handles = 2
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try await list.dragAndDrop(lastHandleX, 60, to: 70) == 1)
            #expect(try await list.dragAndDrop(firstHandleX, 60, to: 70) == 1)
            #expect(try await list.dragAndDrop((firstHandleX + lastHandleX) / 2, 60, to: 70) == nil)
        }

        @Test func withoutItsHandleTheWholeRowDragsAgain() async throws {
            let model = LockModel()
            model.handles = 1
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 70) == nil)
            model.handles = 0
            try await list.wait("the handles are gone") { list.state.rowRecords.values.allSatisfy(\.handles.shown.isEmpty) }
            #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 70) == 1)
            model.handles = 1
            try await list.wait("the handles are back") { list.state.rowRecords.values.allSatisfy { !$0.handles.shown.isEmpty } }
            #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 70) == nil)
            #expect(try await list.dragAndDrop(lastHandleX, 60, to: 70) == 1)
        }

        /// A press on a button belongs to the button, so as a handle it drags nothing.
        @Test func aButtonIsNoHandle() async throws {
            let model = LockModel()
            model.handles = 1
            model.handlesAreButtons = true
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            var held: [Int?] = []
            try await list.mouse(.leftMouseDown, lastHandleX, 60)
            for y in [70.0, 100, 150, 150] { try await list.mouse(.leftMouseDragged, lastHandleX, y); held.append(list.state.heldItemID) }
            #expect(held == [nil, nil, nil, nil])
            try await list.mouse(.leftMouseUp, lastHandleX, 150)
            #expect(model.moves.isEmpty)
            // It works as a button, and the same place drags once it is none.
            try await list.click(lastHandleX, 60)
            #expect(model.handleClicks.count == 1 && list.isDragCleared)
            model.handlesAreButtons = false
            try await list.waitUntilStill()
            #expect(try await list.dragAndDrop(lastHandleX, 60, to: 150) != nil)
        }

        /// The rows are drawn at 80 %: the handle of Item 1 is at 221 to 240 and 38 to 57 then.
        @Test func theHandleIsFoundInAScaledList() async throws {
            let model = LockModel()
            model.handles = 1
            model.scale = 0.8
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            let frame = try #require(list.state.rowRecords[1]?.row?.frame)
            #expect(abs(frame.minY - 32) < 0.1 && abs(frame.height - 32) < 0.1 && abs(frame.width - 240) < 0.1)
            #expect(try await list.dragAndDrop(230, 40, to: 55) == 1)
            #expect(try await list.dragAndDrop(223, 55, to: 40) == 1)
            // Beside it, above and below.
            for (x, y) in [(217.0, 48.0), (230, 35), (230, 61), (100, 48)] { #expect(try await list.dragAndDrop(x, y, to: y + 10) == nil, "\(x), \(y)") }
        }

        /// While the app animates a height, a press takes the item where the handle is drawn: in the row that changes and
        /// in one below it.
        @Test(arguments: [true, false], [(40.0, 100.0), (100, 40)])
        func theHandleIsWhereItIsDrawnWhileAHeightIsAnimated(isAtTheTop: Bool, change: (old: Double, new: Double)) async throws {
            let model = LockModel(20)
            model.handles = 1
            model.handlesAreAtTheTop = isAtTheTop
            model.items[1].height = change.old
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            let rows = try [1, 3].map { try #require(list.state.rowRecords[$0]) }
            withAnimation(.linear(duration: 0.4)) { model.items[1].height = change.new }
            let start = ContinuousClock.now
            var between = 0
            // The animation is watched as long as it lasts and more: it tells of no end.
            while ContinuousClock.now < start + .milliseconds(700) {
                list.host.layoutSubtreeIfNeeded()
                for row in rows {
                    let frame = try #require(row.row?.frame), rowMiddleY = isAtTheTop ? frame.minY + 20 : frame.midY
                    if row === rows[0], frame.height > 45, frame.height < 95 { between += 1 }
                    // It is 24 high.
                    for (offsetFromMiddle, isHit) in [(0.0, true), (-10, true), (10, true), (-14, false), (14, false)] {
                        #expect(row.canStartDrag(at: CGPoint(x: lastHandleX, y: rowMiddleY + offsetFromMiddle)) == isHit, "\(offsetFromMiddle) from the middle, in a row at \(frame)")
                    }
                }
                try await Task.sleep(for: .milliseconds(8))
            }
            // A limit on real time: a very busy machine can see fewer than three steps.
            #expect(between >= 3 && abs(Double(rows[0].row?.frame.height ?? 0) - change.new) < 0.01)
        }

        /// The app draws a handle turned or mirrored, from the start or later: a press takes the item where the handle is
        /// drawn, and not beside it. Turned by 45 degrees the box around it counts.
        @Test(arguments: [(0, false), (90, false), (180, false), (-90, false), (45, false), (0, true), (90, true)], [false, true])
        func aTurnedHandleIsWhereItIsDrawn(turned: (degrees: Double, isMirrored: Bool), isLater: Bool) async throws {
            let model = LockModel(20), rotation = HandleRotation(degrees: turned.degrees, isMirrored: turned.isMirrored)
            model.handles = 1
            model.handleRotation = isLater ? HandleRotation() : rotation
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            if isLater { model.handleRotation = rotation; try await list.waitUntilStill() }
            // 36 by 16, turned around its middle, which is the one of the row.
            let angle = turned.degrees * .pi / 180, handleCenter = CGPoint(x: 282, y: 60)
            let half = CGSize(width: 18 * abs(cos(angle)) + 8 * abs(sin(angle)), height: 18 * abs(sin(angle)) + 8 * abs(cos(angle)))
            let row = try #require(list.state.rowRecords[1]), frame = try #require(row.handles.shown.first?.frame)
            #expect(row.row?.frame == CGRect(x: 0, y: 40, width: 300, height: 40))
            #expect(abs(frame.midX - 282) < 0.01 && abs(frame.midY - 20) < 0.01 && abs(frame.width / 2 - half.width) < 0.01 && abs(frame.height / 2 - half.height) < 0.01, "\(frame)")
            // With the mouse: right in it at each side, then right beside it.
            for (x, y) in [(half.width - 1, 0), (1 - half.width, 0), (0, half.height - 1), (0, 1 - half.height)] {
                try await list.hold(handleCenter.x + x, handleCenter.y + y, to: 130)
                #expect(list.state.heldItemID == 1, "\(x), \(y) from the middle")
                try await list.mouse(.leftMouseUp, handleCenter.x + x, 60)
            }
            for (x, y) in [(half.width + 1, 0), (-half.width - 1, 0), (0, half.height + 1), (0, -half.height - 1)] where abs(y) < 20 && handleCenter.x + x < 300 {
                try await list.hold(handleCenter.x + x, handleCenter.y + y, to: 130)
                #expect(list.state.heldItemID == nil, "\(x), \(y) from the middle")
                try await list.mouse(.leftMouseUp, handleCenter.x + x, 60)
            }
        }

        /// The part of the row that is not the handle.
        @Test func theRestOfARowWithAHandleKeepsItsClicksAndItsMenu() async throws {
            let model = LockModel(2)
            model.handles = 1
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.click(30, 60)
            try await list.click(30, 60, shake: 3)
            #expect(model.clicks == [1, 1] && list.isDragCleared)
            #expect(try list.menu(xBesideHandles, 60) == ["Rename"])
            #expect(try list.menu(xBesideHandles, 300) == nil)
        }

        /// Text from right to left: the row is turned round, and its handle is at the left.
        @Test func theHandleIsFoundFromRightToLeft() async throws {
            let model = LockModel()
            model.handles = 1
            let list = try await MouseDrivenLockList(model, direction: .rightToLeft)
            defer { list.close() }
            #expect(try await list.dragAndDrop(300 - lastHandleX, 60, to: 70) == 1)
            #expect(try await list.dragAndDrop(lastHandleX, 60, to: 70) == nil)
        }

        /// In a heading it can't be dragged, and the rows are dragged from anywhere as before.
        @Test func aHandleOutsideARowDoesNothing() async throws {
            let model = LockModel()
            model.hasHeading = true
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try await list.dragAndDrop(xBesideHandles, 20, to: 100) == nil)
            #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 70) == 0)
            // And with no list around it at all.
            let alone = NSHostingView(rootView: Text("Alone").lazyReorderHandle())
            alone.frame = CGRect(x: 0, y: 0, width: 100, height: 20)
            alone.layoutSubtreeIfNeeded()
            #expect(alone.fittingSize.width > 0)
        }

        /// A row that moves on screen tells nothing of its handle, and none is evaluated for a scroll or a pointer move.
        @Test func aScrollTellsNoHandleAndEvaluatesNoRow() async throws {
            let model = LockModel()
            model.handles = 2
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            // The row below is built now, and no other one comes in for a while.
            try await list.scroll(to: 2)
            try await list.wait("the row below is there") { list.state.rowRecords[10] != nil }
            let record = try #require(list.state.rowRecords[5])
            // Two handles with two edges each, told once.
            #expect(record.handles.edgeUpdateCount == 4)
            let evaluated = model.rowEvaluationCount, frame = record.row?.frame
            // By parts of a point too.
            for y in stride(from: 2.0, through: 10, by: 0.3) { try await list.scroll(to: y) }
            #expect(record.row?.frame != frame && record.handles.edgeUpdateCount == 4 && model.rowEvaluationCount == evaluated)
            list.state.rowEvaluationCount = 0
            try await list.hold(lastHandleX, 60, to: 200)
            #expect(list.state.heldItemID == 1 && model.rowEvaluationCount == evaluated && list.state.rowEvaluationCount == 1, "the held row's wrapper, to dim it")
            try await list.mouse(.leftMouseUp, lastHandleX, 200)
            #expect(model.moves.count == 1 && model.rowEvaluationCount <= evaluated + 1 && list.state.rowEvaluationCount == 2)
        }
    }

    @Suite(.serialized) struct DraggingOffTests {
        @Test func turnedOffNothingIsDraggedAndClicksWork() async throws {
            let model = LockModel()
            model.isEnabled = false
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 150) == nil)
            try await list.click(30, 60)
            try await list.click(30, 60, shake: 3)
            #expect(model.moves.isEmpty && model.clicks == [1, 1])
            model.isEnabled = true
            try await list.waitUntilStill()
            #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 150) == 1)
            #expect(model.moves.count == 1)
        }

        @Test func turnedOffTheRowsKeepTheirMenu() async throws {
            let model = LockModel(2)
            model.isEnabled = false
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            #expect(try list.menu(xBesideHandles, 60) == ["Rename"])
            #expect(try list.menu(xBesideHandles, 300) == nil)
        }

        enum Kind: CaseIterable { case plain, locked, besideAHandle, turnedOff }

        /// A press on the button that goes further than a shaky one, and is let go still on it: the button's own, everywhere.
        @Test(arguments: Kind.allCases) func aPressThatMovesOnAButtonIsItsClick(kind: Kind) async throws {
            let model = LockModel()
            switch kind {
            case .plain: break
            case .locked: model.locked = [1]
            case .besideAHandle: model.handles = 1
            case .turnedOff: model.isEnabled = false
            }
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            // Twice: the second click comes after what the first one left, which must be nothing.
            for number in 1...2 {
                try await list.click(30, 55, shake: 6)
                #expect(model.clicks.count == number && model.moves.isEmpty && list.isDragCleared)
            }
            // Let go beside it is no click.
            try await list.click(30, 55, shake: 60)
            #expect(model.clicks == [1, 1] && list.isDragCleared)
            #expect(model.moves.isEmpty)
        }

        /// The list lets go by itself, not only because its gesture was told to end: here there is none.
        @Test func turnedOffTheListLetsGoWithoutItsGesture() async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            for _ in 0..<2 { list.state.drag(from: CGPoint(x: xBesideHandles, y: 60), to: CGPoint(x: xBesideHandles, y: 150), takesPicture: true) }
            #expect(list.state.heldItemID == 1)
            model.isEnabled = false
            try await list.wait("it is let go") { list.state.heldItemID == nil }
            try await list.waitUntilStill()
            #expect(list.isDragCleared && model.moves.isEmpty)
        }

        /// - Parameter isBackAtOnce: turned on again with the button still down.
        @Test(arguments: [false, true]) func turnedOffWhileAnItemIsHeldLetsGo(isBackAtOnce: Bool) async throws {
            let model = LockModel()
            let list = try await MouseDrivenLockList(model)
            defer { list.close() }
            try await list.hold(xBesideHandles, 60, to: 150)
            #expect(list.state.heldItemID == 1)
            model.isEnabled = false
            try await list.wait("it is let go") { list.state.heldItemID == nil }
            try await list.waitUntilStill()
            #expect(list.isDragCleared)
            if isBackAtOnce { model.isEnabled = true; try await list.waitUntilStill() }
            for y in [160.0, 180, 190] { try await list.mouse(.leftMouseDragged, xBesideHandles, y) }
            #expect(list.state.heldItemID == nil && list.isDragCleared)
            try await list.mouse(.leftMouseUp, xBesideHandles, 190)
            #expect(model.moves.isEmpty)
            model.isEnabled = true
            try await list.waitUntilStill()
            // The very next drag holds.
            #expect(try await list.dragAndDrop(xBesideHandles, 60, to: 150) == 1)
            #expect(model.moves.count == 1)
        }
    }
}
