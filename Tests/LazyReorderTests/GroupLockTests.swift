import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// The lock of one item, looked at only by those who ask for this item.
@Observable private final class OwnLock { var isOn = false }

@Observable private final class LockBoard {
    var parts: [Part]
    var locked: Set<Int> = []
    let ownLock = OwnLock()
    /// Groups in which no item can be dragged.
    var lockedGroups: Set<Int> = []
    /// Sets the state of the view that shows the board.
    @ObservationIgnored var lockInView: (Bool) -> Void = { _ in }
    var isEnabled = true
    var hasHandles = false
    /// Whether the handles are at the left end of the rows.
    var isHandleFirst = false
    /// Whether each row has a field from 180 to 240 and a button from there on.
    var hasControls = false
    var text = "abc"
    @ObservationIgnored var clicks: [Int] = []
    @ObservationIgnored var moves: [LazyReorderMove<Int, Int>] = []
    init(_ parts: [[Int]]) { self.parts = parts.enumerated().map { Part(id: $0, items: $1.map { Item(id: $0) }) } }

    var order: [[Int]] { parts.map { $0.items.map(\.id) } }
    /// An item is also locked by a field of its own. No row reads that one.
    func canDrag(_ item: Item, in group: Int) -> Bool {
        !item.hasField && !locked.contains(item.id) && !lockedGroups.contains(group) && !(item.id == 5 && ownLock.isOn)
    }
}

/// Rows of 40, with a handle at one end or with controls if the board says so.
private struct HandleRow: View {
    let item: Item
    let board: LockBoard

    var body: some View {
        @Bindable var board = board
        HStack(spacing: 0) {
            if board.hasHandles, board.isHandleFirst { handle }
            Spacer(minLength: 0)
            if board.hasControls {
                TextField("", text: $board.text).frame(width: 60)
                Button("B") { board.clicks.append(item.id) }.frame(width: 60)
            }
            if board.hasHandles, !board.isHandleFirst { handle }
        }
        .frame(height: item.height)
        .background(Color.white)
    }
    private var handle: some View { Color.gray.frame(width: 30, height: 30).lazyReorderHandle() }
}

private struct LockBoardList: View {
    let board: LockBoard
    let state: DragState<Int, Int>
    /// Whether item 5 is locked.
    @State private var isLocked = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(board.parts) { part in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(part.items, in: part.id, canDrag: { !($0.id == 5 && isLocked) && board.canDrag($0, in: part.id) }) { HandleRow(item: $0, board: board) }
                }
            }
        }
        .scrollIndicators(.never)
        .onAppear { board.lockInView = { isLocked = $0 } }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groups: board.parts.map(\.id), isEnabled: board.isEnabled, pulse: false,
            move: { board.moves.append($0); $0.apply(to: &board.parts, items: \.items) }, picture: nil, state: state
        ))
    }
}

/// A list of 300 by 400 in a window beside every screen, driven by mouse and key events as the app gets them.
private final class LiveBoard {
    /// The first in an app that gets a key: it says which ones the drag lets through.
    private nonisolated final class Menu: NSMenu {
        var keys: [UInt16] = []
        override func performKeyEquivalent(with event: NSEvent) -> Bool { keys.append(event.keyCode); return true }
    }
    private let menu = Menu(), menuBefore = NSApplication.shared.mainMenu
    var keys: [UInt16] { menu.keys }

    let board: LockBoard
    let state = DragState<Int, Int>()
    let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
    let view: NSView

    init(_ board: LockBoard) async throws {
        self.board = board
        let host = NSHostingView(rootView: LockBoardList(board: board, state: state))
        host.sizingOptions = []
        view = host
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        NSApplication.shared.mainMenu = menu
        try await wait("the rows are there") { state.links[5]?.row != nil && state.stage?.window != nil }
        #expect(window.screen == nil)
    }

    func close() {
        NSApplication.shared.mainMenu = menuBefore
        window.contentView = nil
        window.orderOut(nil)
    }

    func wait(_ what: Comment, until isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(3)
        while !isSo(), .now < end { view.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(4)) }
        #expect(isSo(), what)
    }

    /// An event tells of no end of its work, and after some nothing is to happen: waits until the list has stood still
    /// for some turns, which are also the time in which something could come.
    func settle() async throws {
        struct Now: Equatable { let drag: Seen, order: [[Int]], moves: Int }
        try await sleepUntil(still: 5, seen: { Now(drag: Seen(state), order: board.order, moves: board.moves.count) }, turn: view.layoutSubtreeIfNeeded)
    }

    func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
        window.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )))
        try await settle()
    }

    /// A click of the right or the middle button, as it comes out of the app's queue.
    /// - Returns: whether the window was given any of it.
    func click(_ types: [NSEvent.EventType], at point: CGPoint) throws -> Bool {
        try types.map { type in
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            )).withItsButton()
            NSApplication.shared.sendEvent(event)
            return window.currentEvent === event
        }.contains(true)
    }

    /// The button goes down and the pointer moves, and stays down.
    func hold(_ start: CGPoint, to end: CGPoint) async throws {
        try await mouse(.leftMouseDown, start)
        for part in [0.3, 0.7, 1] { try await mouse(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part)) }
    }
    func drag(_ start: CGPoint, to end: CGPoint) async throws {
        try await hold(start, to: end)
        try await mouse(.leftMouseUp, end)
    }

    func esc() throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            NSApplication.shared.sendEvent(try #require(NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53
            )))
        }
    }

    /// The middle of the height of a row.
    func row(_ id: Int, x: CGFloat = 100) throws -> CGPoint { CGPoint(x: x, y: try #require(state.links[id]?.row, "row \(id)").frame.midY) }
    func space(_ group: Int) throws -> CGPoint { CGPoint(x: 100, y: try #require(state.spaces[group]?.space, "group \(group)").frame.midY) }

    var isClean: Bool {
        state.held == nil && state.line == nil && state.area == nil && state.picture == nil && state.stage?.heldLayer == nil
            && state.stage?.isWatching != true && state.links.values.allSatisfy { $0.isDimmed != true }
    }
}

/// Locks, handles, the switch for the whole list and Esc, all in a list with groups.
extension ShownListTests {
    @Suite(.serialized) struct GroupLockTests {
        private func board() -> LockBoard { LockBoard([[1, 5, 2], [11, 12, 13], [], [31]]) }

        /// Item 5 goes from the first group between 11 and 12. SwiftUI keeps its row.
        private func moveOver(_ list: LiveBoard, x: CGFloat = 100) async throws {
            let link = try #require(list.state.links[5]), target = try list.row(12)
            try await list.drag(try list.row(5, x: x), to: CGPoint(x: x, y: target.y - 10))
            #expect(list.board.order == [[1, 2], [11, 5, 12, 13], [], [31]])
            #expect(list.state.links[5] === link, "the row was kept")
        }

        enum Lock: CaseIterable { case ofTheList, ofTheItem, inTheData, inTheView }
        private func set(_ lock: Lock, _ isOn: Bool, on board: LockBoard) {
            switch lock {
            case .ofTheList: if isOn { board.locked.insert(5) } else { board.locked.remove(5) }
            case .ofTheItem: board.ownLock.isOn = isOn
            case .inTheData:
                for part in board.parts.indices { for item in board.parts[part].items.indices where board.parts[part].items[item].id == 5 { board.parts[part].items[item].hasField = isOn } }
            case .inTheView: board.lockInView(isOn)
            }
        }

        @Test(arguments: Lock.allCases) func anItemThatWentToAnotherGroupCanBeLockedAndUnlocked(lock: Lock) async throws {
            let list = try await LiveBoard(board())
            defer { list.close() }
            try await moveOver(list)
            let order = list.board.order
            // Twice: the second lock comes after an unlock, and must find nothing left of the first one.
            for _ in 0..<2 {
                set(lock, true, on: list.board)
                try await list.settle()
                try await list.hold(try list.row(5), to: try list.row(1))
                #expect(list.isClean, "it is locked")
                try await list.mouse(.leftMouseUp, try list.row(1))
                #expect(list.board.order == order && list.board.moves.count == 1)
                set(lock, false, on: list.board)
                try await list.settle()
                try await list.hold(try list.row(5), to: try list.row(1))
                #expect(list.state.held == 5, "it is free again")
                try list.esc()
                try await list.mouse(.leftMouseUp, try list.row(1))
                #expect(list.board.order == order)
            }
            // The one that has its old place is not the one that is locked.
            set(lock, true, on: list.board)
            try await list.settle()
            try await list.hold(try list.row(2), to: try list.row(13))
            #expect(list.state.held == 2)
        }

        /// While it is held, over an empty group.
        @Test(arguments: Lock.allCases) func anItemThatWentToAnotherGroupIsLetGoWhenItIsLocked(lock: Lock) async throws {
            let list = try await LiveBoard(board())
            defer { list.close() }
            try await moveOver(list)
            try await list.hold(try list.row(5), to: try list.space(2))
            #expect(list.state.held == 5 && list.state.area != nil)
            set(lock, true, on: list.board)
            try await list.wait("it is let go of") { list.isClean }
            try await list.mouse(.leftMouseUp, try list.space(2))
            #expect(list.board.moves.count == 1 && list.board.order == [[1, 2], [11, 5, 12, 13], [], [31]])
        }

        /// Each group says by itself what can be dragged, and the row of the item stays the same one.
        @Test func anItemIsLockedByTheGroupItIsInNow() async throws {
            let list = try await LiveBoard(board())
            defer { list.close() }
            list.board.lockedGroups = [1]
            try await list.settle()
            let link = try #require(list.state.links[5])
            func isFree() async throws -> Bool {
                let target = try list.row(1), before = list.board.moves.count
                try await list.hold(try list.row(5), to: target)
                let isHeld = list.state.held == 5
                try list.esc()
                try await list.mouse(.leftMouseUp, target)
                #expect(list.isClean && list.board.moves.count == before)
                return isHeld
            }
            #expect(try await isFree())
            // Twice: the second move over starts from the row the app has moved back.
            for _ in 0..<2 {
                try await moveOver(list)
                #expect(try await !isFree(), "locked in its new group")
                // The user can't drag it back, so the app moves it.
                list.board.parts[1].items.removeAll { $0.id == 5 }
                list.board.parts[0].items.insert(Item(id: 5), at: 1)
                try await list.wait("it is back") { list.state.links[5]?.row?.group == 0 }
                try await list.settle()
                #expect(list.state.links[5] === link, "the row was kept")
                #expect(try await isFree(), "free in its old group")
            }
            // The locks change places with the item in the other group.
            try await moveOver(list)
            list.board.lockedGroups = [0]
            try await list.settle()
            #expect(try await isFree())
        }

        @Test func aListThatIsTurnedOffPutsNothingInAnEmptyGroup() async throws {
            let list = try await LiveBoard(board())
            defer { list.close() }
            let order = list.board.order
            list.board.isEnabled = false
            try await list.settle()
            try await list.hold(try list.row(5), to: try list.space(2))
            #expect(list.isClean)
            try await list.mouse(.leftMouseUp, try list.space(2))
            #expect(list.board.order == order && list.board.moves.isEmpty)
            // Turned off with the item held over the empty group.
            list.board.isEnabled = true
            try await list.settle()
            try await list.hold(try list.row(5), to: try list.space(2))
            #expect(list.state.held == 5 && list.state.area != nil)
            list.board.isEnabled = false
            try await list.wait("it is let go of") { list.isClean }
            try await list.mouse(.leftMouseUp, try list.space(2))
            #expect(list.board.order == order && list.board.moves.isEmpty)
            list.board.isEnabled = true
            try await list.settle()
            try await list.drag(try list.row(5), to: try list.space(2))
            #expect(list.board.order == [[1, 2], [11, 12, 13], [5], [31]])
        }

        /// - Parameter isLate: whether the list has seen it before Esc comes. The app gets that Esc: nothing is held any more.
        @Test(arguments: [false, true]) func escAfterTheGroupOfTheHeldItemWasEmptied(isLate: Bool) async throws {
            let list = try await LiveBoard(board())
            defer { list.close() }
            try await list.hold(try list.row(5), to: try list.row(12))
            #expect(list.state.held == 5 && list.state.line != nil)
            list.board.parts[0].items = []
            if isLate { try await list.wait("it is let go of") { list.isClean } }
            try list.esc()
            #expect(list.isClean && list.keys.isEmpty != isLate)
            try await list.settle()
            try await list.mouse(.leftMouseUp, CGPoint(x: 100, y: 150))
            #expect(list.isClean && list.board.moves.isEmpty && list.board.order == [[], [11, 12, 13], [], [31]])
            // The next drag starts as usual, and the emptied group takes it.
            try await list.drag(try list.row(12), to: try list.space(0))
            #expect(list.board.order == [[12], [11, 13], [], [31]])
        }

        @Test func escOverAnEmptyGroupTakesItsBackgroundAway() async throws {
            let list = try await LiveBoard(board())
            defer { list.close() }
            let order = list.board.order, target = try list.space(2)
            try await list.hold(try list.row(5), to: target)
            #expect(list.state.area == list.state.spaces[2]?.space?.frame && list.state.line == nil)
            try list.esc()
            #expect(list.isClean && list.keys.isEmpty, "in the same turn")
            try await list.mouse(.leftMouseDragged, CGPoint(x: 100, y: target.y + 4))
            #expect(list.isClean, "nor with the rest of this drag")
            try await list.mouse(.leftMouseUp, target)
            #expect(list.board.order == order && list.board.moves.isEmpty)
        }

        @Test(arguments: [[.rightMouseDown, .rightMouseDragged, .rightMouseUp], [.otherMouseDown, .otherMouseDragged, .otherMouseUp]] as [[NSEvent.EventType]])
        func anotherButtonOverAnEmptyGroupChangesNothing(click: [NSEvent.EventType]) async throws {
            let list = try await LiveBoard(board())
            defer { list.close() }
            let order = list.board.order, target = try list.space(2)
            #expect(try list.click(click, at: target), "with nothing held the app gets it")
            try await list.hold(try list.row(5), to: target)
            let area = try #require(list.state.area)
            for type in click {
                #expect(try !list.click([type], at: target))
                try await list.settle()
                #expect(list.state.held == 5 && list.state.area == area && list.state.line == nil)
            }
            #expect(list.board.order == order && list.board.moves.isEmpty)
            try await list.mouse(.leftMouseUp, target)
            #expect(list.isClean && list.board.moves == [LazyReorderMove(item: 5, group: 2, before: nil)])
            #expect(list.board.order == [[1, 2], [11, 12, 13], [5], [31]])
            #expect(try list.click(click, at: target))
        }

        @Test func theControlsOfAnItemThatWentToAnotherGroupAreStillTheirOwn() async throws {
            let turn = try await FocusTurn.take()
            defer { turn.done() }
            let board = board(), field: CGFloat = 210, button: CGFloat = 270
            board.hasControls = true
            let list = try await LiveBoard(board)
            defer { list.close() }
            try await moveOver(list)
            let order = board.order
            var editor: NSTextView? { list.window.firstResponder as? NSTextView }

            try await list.drag(try list.row(5, x: button), to: try list.row(5, x: button + 3))
            try await list.wait("the button counts, also with a shaky hand") { board.clicks == [5] }
            // Let go in another row, and in an empty group.
            for x in [button, field] {
                for target in [try list.row(1), try list.space(2)] {
                    try await list.hold(try list.row(5, x: x), to: target)
                    #expect(list.isClean, "\(x)")
                    try await list.mouse(.leftMouseUp, target)
                    #expect(list.isClean && board.order == order && board.moves.count == 1 && board.clicks == [5], "\(x)")
                }
            }
            list.window.makeFirstResponder(nil)
            #expect(editor == nil)
            try await list.drag(try list.row(5, x: field), to: try list.row(5, x: field))
            try await list.wait("the field has the keyboard") { editor != nil }
            let typed = try #require(editor)
            typed.selectAll(nil)
            typed.insertText("new", replacementRange: typed.selectedRange())
            try await list.wait("the text is told") { board.text == "new" }
            // Beside them the row is dragged as before.
            try await list.drag(try list.row(5), to: try list.space(2))
            #expect(board.order == [[1, 2], [11, 12, 13], [5], [31]])
            try await list.drag(try list.row(5, x: button), to: try list.row(5, x: button))
            try await list.wait("the button counts there too") { board.clicks == [5, 5] }
        }

        @Test func theHandleOfAnItemThatWentToAnotherGroupIsWhereItIsDrawn() async throws {
            let board = board()
            board.hasHandles = true
            let list = try await LiveBoard(board)
            defer { list.close() }
            try await moveOver(list, x: 285)
            let order = board.order
            func takes(_ x: CGFloat) async throws -> Bool {
                try await list.hold(try list.row(5, x: x), to: try list.row(1))
                let isHeld = list.state.held == 5
                try list.esc()
                try await list.mouse(.leftMouseUp, try list.row(1))
                return isHeld
            }
            #expect(try await takes(285))
            for x in [100, 15] as [CGFloat] { #expect(try await !takes(x), "\(x)") }
            // The row draws it at the other end from now on.
            board.isHandleFirst = true
            try await list.settle()
            #expect(try await takes(15))
            #expect(try await !takes(285))
            // Without a handle the whole row starts a drag.
            board.hasHandles = false
            try await list.settle()
            #expect(try await takes(100))
            #expect(board.order == order)
        }
    }
}
