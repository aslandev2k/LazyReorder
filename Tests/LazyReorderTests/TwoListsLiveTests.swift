import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What the app says of three lists side by side: 240 wide, 140 and 140, 20 apart. A group from 3 on is in the first list too.
@Observable private final class Columns {
    var parts: [Part]
    var locked: Set<Int> = []
    var isEnabled = true
    var hasHandles = false
    /// Whether the rows are made of `$items.filter { ... }`.
    var isOfBindings = false
    @ObservationIgnored var refusing: Set<Int> = []
    @ObservationIgnored var asked: [String] = []
    @ObservationIgnored var moves: [LazyReorderMove<Int, Int>] = []

    init(_ parts: [[Int]]) { self.parts = parts.enumerated().map { Part(id: $0, items: $1.map { Item(id: $0) }) } }
    var order: [[Int]] { parts.map { $0.items.map(\.id) } }
    /// Sets the field of the item itself, wherever it is.
    func lock(_ id: Int, _ isLocked: Bool) {
        for part in parts.indices { for item in parts[part].items.indices where parts[part].items[item].id == id { parts[part].items[item].isLocked = isLocked } }
    }
}

private struct ColumnsView: View {
    @Bindable var columns: Columns
    let state: DragState<Int, Int>

    var body: some View {
        HStack(spacing: 20) {
            ForEach(columns.parts.prefix(3)) { part in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        rows(part)
                        if part.id == 0 { ForEach(columns.parts.dropFirst(3)) { rows($0) } }
                    }
                }
                .scrollIndicators(.never)
                .frame(width: part.id == 0 ? 240 : 140)
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groups: columns.parts.map(\.id), isEnabled: columns.isEnabled, pulse: false,
            move: { columns.moves.append($0); $0.apply(to: &columns.parts, items: \.items) }, picture: nil, state: state
        ))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func rows(_ part: Part) -> some View {
        if columns.isOfBindings {
            LazyReorderForEach(
                $columns.parts[part.id].items.filter { _ in true }, in: part.id, canDrag: { !$0.wrappedValue.isLocked && !columns.locked.contains($0.id) },
                canDrop: { canDrop($0.wrappedValue, part.id) }
            ) { row($0.wrappedValue) }
        } else {
            LazyReorderForEach(part.items, in: part.id, canDrag: { !$0.isLocked && !columns.locked.contains($0.id) }, canDrop: { canDrop($0, part.id) }) { row($0) }
        }
    }

    private func row(_ item: Item) -> some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            if columns.hasHandles { Color.gray.frame(width: 30, height: 30).lazyReorderHandle() }
        }
        .frame(height: item.height)
        .background(.white)
    }

    private func canDrop(_ item: Item, _ group: Int) -> Bool {
        columns.asked.append("\(item.id) in \(group)")
        return !columns.refusing.contains(group)
    }
}

/// The lists in a window beside every screen, driven by mouse and key events as the app gets them.
private final class LiveColumns {
    let columns: Columns
    let state = DragState<Int, Int>()
    let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 560, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
    let view: NSView

    init(_ columns: Columns) async throws {
        self.columns = columns
        let host = NSHostingView(rootView: ColumnsView(columns: columns, state: state))
        host.sizingOptions = []
        view = host
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        try await wait("the rows are there") { state.links[5]?.row != nil && state.stage?.window != nil }
        #expect(window.screen == nil)
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    func wait(_ what: Comment, until isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(3)
        while !isSo(), .now < end { view.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(4)) }
        #expect(isSo(), what)
    }

    /// An event tells of no end of its work, and after some nothing is to happen: waits until both lists have stood still
    /// for some turns, which are also the time in which something could come.
    func settle() async throws {
        struct Now: Equatable { let drag: Seen, order: [[Int]], moves: Int, asked: [String], places: [CGFloat] }
        try await sleepUntil(still: 5, seen: { Now(drag: Seen(state), order: columns.order, moves: columns.moves.count, asked: columns.asked, places: places) }, turn: view.layoutSubtreeIfNeeded)
    }

    private func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        ))
    }

    func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
        window.sendEvent(try event(type, point))
        try await settle()
    }

    func hold(_ start: CGPoint, to end: CGPoint) async throws {
        try await mouse(.leftMouseDown, start)
        for part in [0.1, 0.5, 0.9, 1, 1] { try await mouse(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)) }
    }

    func drag(_ start: CGPoint, to end: CGPoint) async throws {
        try await hold(start, to: end)
        try await mouse(.leftMouseUp, end)
    }

    /// A click of the right button, as it comes out of the app's queue.
    /// - Returns: whether the window was given any of it.
    func rightClick(at point: CGPoint) throws -> Bool {
        try [NSEvent.EventType.rightMouseDown, .rightMouseDragged, .rightMouseUp].map { type in
            let event = try event(type, point).withItsButton()
            NSApplication.shared.sendEvent(event)
            return window.currentEvent === event
        }.contains(true)
    }

    func esc() throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            NSApplication.shared.sendEvent(try #require(NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
            )))
        }
    }

    /// A point in a row, from the left edge of its list.
    func row(_ id: Int, x: CGFloat = 40) throws -> CGPoint {
        let frame = try #require(state.links[id]?.row, "row \(id)").frame
        return CGPoint(x: frame.minX + x, y: frame.midY)
    }

    var scrollers: [NSScrollView] {
        func find(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(find) }
        return find(view).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }
    var places: [CGFloat] { scrollers.map { $0.contentView.bounds.minY } }

    func scroll(_ list: Int, to y: CGFloat) async throws {
        let scroller = scrollers[list]
        scroller.contentView.scroll(to: CGPoint(x: 0, y: y))
        scroller.reflectScrolledClipView(scroller.contentView)
        try await settle()
    }

    /// The frames of a display, which this window has none of.
    func frames(_ count: Int) {
        guard let edges = state.stage?.edges else { return }
        for _ in 0..<count where edges.isRunning { edges.step(seconds: 1 / 120); view.layoutSubtreeIfNeeded() }
    }

    /// Nothing is held, shown, dimmed, scrolled or listened for.
    var isClean: Bool {
        state.held == nil && state.line == nil && state.area == nil && state.picture == nil && state.stage?.heldLayer == nil
            && state.stage?.isWatching != true && state.stage?.edges.isRunning != true && state.links.values.allSatisfy { $0.isDimmed != true }
    }
}

/// Locks, handles, Esc and the other button while an item goes from list to list. In the suite of the other lists,
/// so that they take turns: there is one mouse.
extension ShownListTests {
    @Suite(.serialized) struct TwoListsLiveTests {
        private func columns() -> Columns { Columns([[1, 5, 2] + (100..<160), [11, 12, 13] + (200..<260), [21, 22]]) }

        enum End: CaseIterable { case esc, keyboard, app }

        /// - Parameter isScrolling: whether the list under the pointer scrolls by then.
        @Test(arguments: End.allCases, [false, true]) func aDragIsCancelledOverTheOtherList(end: End, isScrolling: Bool) async throws {
            let columns = columns(), order = columns.order, list = try await LiveColumns(columns)
            defer { list.close() }
            let point = CGPoint(x: 300, y: isScrolling ? 397 : 100)
            try await list.hold(try list.row(5), to: point)
            #expect(list.state.held == 5 && list.state.line?.minX == 260 && list.state.stage?.isWatching == true)
            list.frames(60)
            #expect(isScrolling ? list.places[1] > 20 : list.places[1] == 0)
            #expect(list.state.stage?.edges.isRunning == isScrolling)
            switch end {
            case .esc: try list.esc()
            case .keyboard: NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window)
            case .app: NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApplication.shared)
            }
            #expect(list.isClean, "in the same turn")
            let places = list.places
            list.frames(10)
            // The rest of this drag holds nothing, back in its own list too.
            try await list.mouse(.leftMouseDragged, CGPoint(x: 300, y: 397))
            try await list.mouse(.leftMouseDragged, CGPoint(x: 100, y: 200))
            try await list.mouse(.leftMouseUp, CGPoint(x: 300, y: 100))
            #expect(list.isClean && list.places == places && columns.moves.isEmpty && columns.order == order)
            // The next one lands.
            try await list.drag(try list.row(5), to: CGPoint(x: 300, y: 100))
            #expect(columns.moves.map(\.group) == [1] && list.isClean)
        }

        /// The app locks the item while it is over the other list, which scrolls. Its own row may be gone by then: nobody asks for its lock.
        @Test(arguments: [false, true], [false, true]) func anItemLockedWhileItIsOverTheOtherListIsLetGo(isGone: Bool, isOfBindings: Bool) async throws {
            let columns = columns(), order = columns.order
            columns.isOfBindings = isOfBindings
            let list = try await LiveColumns(columns)
            defer { list.close() }
            let point = CGPoint(x: 300, y: 397)
            try await list.hold(try list.row(5), to: point)
            if isGone {
                try await list.scroll(0, to: 1_200)
                #expect(list.state.links[5] == nil)
            }
            // The lock of another item changes nothing.
            columns.locked = [12, 101]
            try await list.settle()
            list.frames(60)
            #expect(list.state.held == 5 && list.state.line?.minX == 260 && list.places[1] > 20)
            columns.locked.insert(5)
            try await list.wait("it is let go of") { list.state.held == nil }
            #expect(list.isClean)
            try await list.mouse(.leftMouseUp, point)
            #expect(columns.moves.isEmpty && columns.order == order)
        }

        /// The lock is a field of the item, so it comes with the data of the list, on and off.
        @Test(arguments: [false, true]) func anItemIsLockedByItsOwnFieldOverTheOtherList(isOfBindings: Bool) async throws {
            let columns = columns(), order = columns.order, point = CGPoint(x: 300, y: 50)
            columns.isOfBindings = isOfBindings
            let list = try await LiveColumns(columns)
            defer { list.close() }
            // Twice: the second lock comes after the first one was taken off, and must find nothing of it.
            for _ in 0..<2 {
                try await list.hold(try list.row(5), to: point)
                columns.lock(2, true)
                try await list.settle()
                #expect(list.state.held == 5 && list.state.line?.minX == 260, "the lock of another item")
                columns.lock(5, true)
                try await list.wait("it is let go of") { list.state.held == nil }
                #expect(list.isClean)
                try await list.mouse(.leftMouseUp, point)
                try await list.drag(try list.row(5), to: point)
                #expect(columns.moves.isEmpty && columns.order == order && list.isClean, "locked")
                columns.lock(5, false)
                columns.lock(2, false)
                try await list.settle()
            }
            try await list.drag(try list.row(5), to: point)
            #expect(columns.moves == [LazyReorderMove(item: 5, group: 1, before: 12)] && list.isClean, "no longer locked")
        }

        /// SwiftUI keeps its row there, which must ask the group the item is in now.
        @Test(arguments: [false, true]) func anItemIsLockedByItsOwnFieldInAnotherGroupOfItsList(isOfBindings: Bool) async throws {
            let columns = Columns([[1, 5, 2], [11, 12], [21], [31, 32, 33]])
            columns.isOfBindings = isOfBindings
            let list = try await LiveColumns(columns)
            defer { list.close() }
            try await list.drag(try list.row(5), to: try list.row(32))
            let there = columns.order
            #expect(columns.moves.map(\.group) == [3] && there[0] == [1, 2] && there[3].contains(5))
            columns.lock(5, true)
            try await list.settle()
            try await list.drag(try list.row(5), to: try list.row(1))
            #expect(columns.moves.count == 1 && columns.order == there && list.isClean, "locked")
            columns.lock(5, false)
            try await list.settle()
            // Once more while it is held over its first group.
            try await list.hold(try list.row(5), to: try list.row(1))
            #expect(list.state.held == 5 && list.state.line != nil)
            columns.lock(5, true)
            try await list.wait("it is let go of") { list.state.held == nil }
            try await list.mouse(.leftMouseUp, try list.row(1))
            #expect(columns.moves.count == 1 && columns.order == there && list.isClean)
            columns.lock(5, false)
            try await list.settle()
            try await list.drag(try list.row(5), to: CGPoint(x: 40, y: 4))
            #expect(columns.moves.count == 2 && columns.order[0] == [5, 1, 2] && list.isClean, "no longer locked")
        }

        @Test func aContainerThatIsTurnedOffTurnsOffBothLists() async throws {
            let columns = columns(), order = columns.order, list = try await LiveColumns(columns)
            defer { list.close() }
            columns.isEnabled = false
            try await list.settle()
            for (id, x) in [(5, 300.0), (12, 100)] {
                try await list.hold(try list.row(id), to: CGPoint(x: x, y: 100))
                #expect(list.isClean)
                try await list.mouse(.leftMouseUp, CGPoint(x: x, y: 100))
            }
            #expect(columns.moves.isEmpty && columns.asked.isEmpty)
            // Turned off while one is held over the other list, which scrolls.
            columns.isEnabled = true
            try await list.settle()
            try await list.hold(try list.row(5), to: CGPoint(x: 300, y: 397))
            #expect(list.state.held == 5 && list.state.stage?.edges.isRunning == true)
            columns.isEnabled = false
            try await list.wait("it is let go of") { list.state.held == nil }
            #expect(list.isClean)
            try await list.mouse(.leftMouseUp, CGPoint(x: 300, y: 397))
            #expect(columns.moves.isEmpty && columns.order == order)
            columns.isEnabled = true
            try await list.settle()
            try await list.drag(try list.row(5), to: CGPoint(x: 300, y: 50))
            #expect(columns.parts[1].items.map(\.id).prefix(3) == [11, 5, 12])
        }

        @Test func aRightClickOverTheOtherListIsNotTold() async throws {
            let columns = columns(), list = try await LiveColumns(columns)
            defer { list.close() }
            let point = CGPoint(x: 300, y: 50)
            #expect(try list.rightClick(at: point), "with nothing held it is")
            try await list.settle()
            try await list.hold(try list.row(5), to: point)
            let line = list.state.line
            #expect(try !list.rightClick(at: point))
            try await list.settle()
            #expect(list.state.held == 5 && line != nil && list.state.line == line && columns.moves.isEmpty)
            try await list.mouse(.leftMouseUp, point)
            #expect(columns.moves == [LazyReorderMove(item: 5, group: 1, before: 12)] && list.isClean)
            #expect(try list.rightClick(at: point))
        }

        /// The other list builds a new row for it, narrower than the old one: the handle is where that row has it.
        @Test func theHandleOfAnItemFromTheOtherListIsFound() async throws {
            let columns = columns()
            columns.hasHandles = true
            let list = try await LiveColumns(columns)
            defer { list.close() }
            try await list.drag(try list.row(5, x: 225), to: CGPoint(x: 300, y: 50))
            #expect(columns.order[1].prefix(3) == [11, 5, 12])
            for x in [40.0, 100] {
                try await list.drag(try list.row(5, x: x), to: CGPoint(x: 100, y: 10))
                #expect(columns.moves.count == 1 && list.isClean, "beside its handle, at \(x)")
            }
            try await list.drag(try list.row(5, x: 125), to: CGPoint(x: 100, y: 10))
            #expect(columns.moves.count == 2 && columns.order[0].prefix(3) == [5, 1, 2] && list.isClean)
        }

        @Test(arguments: [false, true]) func aLockedItemOfTheOtherListIsPassedAndStays(isOfBindings: Bool) async throws {
            let columns = columns()
            columns.isOfBindings = isOfBindings
            columns.locked = [11, 12]
            let list = try await LiveColumns(columns)
            defer { list.close() }
            // Before the first one, and between the two.
            try await list.drag(try list.row(5), to: CGPoint(x: 300, y: 5))
            #expect(columns.order[1].prefix(3) == [5, 11, 12])
            try await list.drag(try list.row(2), to: CGPoint(x: 300, y: 85))
            #expect(columns.order[1].prefix(4) == [5, 11, 2, 12])
            try await list.hold(try list.row(11), to: CGPoint(x: 100, y: 50))
            #expect(list.isClean)
            try await list.mouse(.leftMouseUp, CGPoint(x: 100, y: 50))
            #expect(columns.moves.count == 2)
            // One that came is locked by the same word as in its old list.
            columns.locked = [5]
            try await list.settle()
            try await list.drag(try list.row(5), to: CGPoint(x: 100, y: 50))
            #expect(columns.moves.count == 2 && list.isClean)
        }

        /// To the second list, on to the third, and back to the first, which refuses it by then.
        @Test func anItemThatIsMovedOnTwiceIsAskedAboutEachTime() async throws {
            let columns = columns(), list = try await LiveColumns(columns)
            defer { list.close() }
            try await list.drag(try list.row(5), to: CGPoint(x: 300, y: 50))
            #expect(columns.asked == ["5 in 1"] && columns.order[1].prefix(3) == [11, 5, 12])
            columns.asked = []
            try await list.drag(try list.row(5), to: CGPoint(x: 460, y: 50))
            #expect(columns.asked == ["5 in 2"] && columns.order[2] == [21, 5, 22])
            columns.asked = []
            columns.refusing = [0]
            try await list.hold(try list.row(5), to: CGPoint(x: 100, y: 50))
            #expect(columns.asked == ["5 in 1", "5 in 0"] && list.state.held == 5 && list.state.line == nil && list.state.area == nil)
            try await list.mouse(.leftMouseUp, CGPoint(x: 100, y: 50))
            #expect(columns.moves.count == 2 && columns.order[2] == [21, 5, 22] && list.isClean)
        }
    }
}
