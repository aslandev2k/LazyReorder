import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// A real list in a window that lies beside every screen, driven by mouse and key events as the app gets them. It is
/// told of its drags.
final class MouseDrivenCancelList {
    /// The first in an app that gets a key, before the window and its views. So a test sees which ones the drag
    /// lets through, and no window has to take the keyboard from the user.
    private nonisolated final class Menu: NSMenu {
        var keys: [(window: Int, key: UInt16)] = []
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            keys.append((event.windowNumber, event.keyCode))
            return true
        }
    }
    private let menu = Menu()
    private let menuBefore = NSApplication.shared.mainMenu

    /// The keys that the app got in a window.
    func keys(in window: NSWindow? = nil) -> [UInt16] { menu.keys.filter { $0.window == (window ?? self.window).windowNumber }.map(\.key) }

    let model: ListModel
    let state = DragState<Int, Int>()
    let window = MouseDrivenCancelList.emptyWindow()
    let view: NSView

    convenience init(_ model: ListModel = .twentyGroupsOf500()) async throws {
        try await self.init(model) { TestList<EmptyView>(model: model, state: $0, preview: nil, isToldOfDrags: true) }
    }

    /// A list of another shape, laid out as `TestList` is.
    init(_ model: ListModel, @ViewBuilder content: (DragState<Int, Int>) -> some View) async throws {
        self.model = model
        let host = NSHostingView(rootView: content(state))
        host.sizingOptions = []
        view = host
        window.contentView = host
        NSApplication.shared.mainMenu = menu
        try await wait("the rows are there") { state.rowRecords[5]?.row != nil && state.overlay?.window != nil }
        #expect(window.screen == nil)
    }

    static func emptyWindow() -> NSWindow {
        let window = EventWindow(contentRect: CGRect(x: -20000, y: -20000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        return window
    }

    func close() {
        NSApplication.shared.mainMenu = menuBefore
        window.contentView = nil
        window.orderOut(nil)
    }

    /// Turns of the main thread until something is so, 2 s at most.
    func wait(_ what: Comment, until isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(2)
        while !isSo(), .now < end { view.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(4)) }
        #expect(isSo(), what)
    }

    /// An event tells of no end of its work, and after some nothing is to happen: waits until the list has stood still
    /// for some turns, which are also the time in which something could come.
    func waitUntilStill() async throws {
        struct CancelListSnapshot: Equatable { let drag: DragSnapshot, moves: Int, isWatching: Bool, isListening: Bool }
        try await sleepUntil(stillTurns: 5, snapshot: { CancelListSnapshot(drag: DragSnapshot(state), moves: model.moves.count, isWatching: isWatching, isListening: isListening) }, turn: view.layoutSubtreeIfNeeded)
    }

    func mouse(_ type: NSEvent.EventType, _ y: CGFloat, x: CGFloat = 40) async throws {
        window.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: x, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )))
        try await waitUntilStill()
    }

    /// Item 5 stands at 236 to 275. The line is at 76 then.
    func hold(from y: CGFloat = 250) async throws {
        try await mouse(.leftMouseDown, y)
        for next in [y - 10, 120, 81] { try await mouse(.leftMouseDragged, next) }
        #expect(state.heldItemID != nil && state.line != nil && state.overlay?.shownPictureLayer != nil && isWatching)
    }

    nonisolated static let escapeKeyCode: UInt16 = 53, letterAKeyCode: UInt16 = 0

    /// The way every key takes in an app.
    static func press(_ key: UInt16, in window: NSWindow, isRepeat: Bool = false) throws {
        NSApplication.shared.sendEvent(try event(key, in: window, isRepeat: isRepeat))
    }
    static func event(_ key: UInt16, _ type: NSEvent.EventType = .keyDown, in window: NSWindow, isRepeat: Bool = false, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) throws -> NSEvent {
        let text = key == escapeKeyCode ? "\u{1b}" : "a"
        return try #require(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: time,
            windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: isRepeat, keyCode: key
        ))
    }
    func press(_ key: UInt16, isRepeat: Bool = false) throws { try Self.press(key, in: window, isRepeat: isRepeat) }
    func release(_ key: UInt16) throws { NSApplication.shared.sendEvent(try Self.event(key, .keyUp, in: window)) }

    var isWatching: Bool { state.overlay?.isWatching == true }
    /// Also for the rest of an Esc that has cancelled.
    var isListening: Bool { state.overlay?.isListening == true }

    /// Nothing is held, drawn above the list, dimmed or listened for.
    var isDragCleared: Bool {
        state.heldItemID == nil && state.line == nil && state.heldPicture == nil && state.overlay?.shownPictureLayer == nil && !isWatching
            && state.rowRecords.values.allSatisfy { $0.isDimmed != true }
    }

    var isUnmoved: Bool { model.moves.isEmpty && model.groups == ListModel.twentyGroupsOf500().groups }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    struct CancelTests {
        // MARK: Esc

        @Test func escEndsTheDragAndGoesNoFurther() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.hold()
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.isDragCleared, "in the same turn")
            #expect(list.keys().isEmpty)
            // The button is still down: the rest of this drag holds nothing, and its release moves nothing.
            try await list.mouse(.leftMouseDragged, 150)
            #expect(list.isDragCleared)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isDragCleared && list.isUnmoved)
            // The next one starts at once, and lands.
            try await list.hold()
            #expect(list.state.heldItemID == 5)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isDragCleared && list.model.moves == [MoveEnd(itemID: 5, groupID: 0, nextItemID: 1)])
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys() == [MouseDrivenCancelList.escapeKeyCode], "after the drop the app gets it")
        }

        /// While the button is down the app drops every key it takes from its queue, so no event tells of this one.
        @Test func escThatNoEventTellsOfEndsTheDrag() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            let watch = try #require(list.state.overlay?.cancelWatch)
            var isDown = false, looks = 0
            watch.isEscapeDown = { looks += 1; return isDown }
            watch.hasKeyboard = { [window = list.window] in $0 === window }
            try await list.hold()
            let before = looks
            try await list.wait("the keyboard is asked") { looks > before + 2 }
            #expect(list.state.heldItemID == 5, "not pressed yet")
            isDown = true
            try await list.wait("let go") { list.isDragCleared }
            try await list.mouse(.leftMouseDragged, 150)
            #expect(list.isDragCleared, "the rest of this drag holds nothing")
            // Told late, when the button is up. It is the same Esc, and so are its repeats.
            let late = ProcessInfo.processInfo.systemUptime - 5
            try await list.mouse(.leftMouseUp, 81)
            for key in [MouseDrivenCancelList.letterAKeyCode, MouseDrivenCancelList.escapeKeyCode] { NSApplication.shared.sendEvent(try MouseDrivenCancelList.event(key, in: list.window, at: late)) }
            try list.press(MouseDrivenCancelList.escapeKeyCode, isRepeat: true)
            #expect(list.isUnmoved && list.keys() == [MouseDrivenCancelList.letterAKeyCode], "what was typed before it is the app's")
            isDown = false
            try list.release(MouseDrivenCancelList.escapeKeyCode)
            #expect(!list.isListening)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys() == [MouseDrivenCancelList.letterAKeyCode, MouseDrivenCancelList.escapeKeyCode])
        }

        @Test func escRightBeforeTheReleaseCancels() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            let watch = try #require(list.state.overlay?.cancelWatch)
            var isDown = false
            watch.isEscapeDown = { isDown }
            watch.hasKeyboard = { _ in true }
            try await list.hold()
            // No turn of the main thread between the two.
            isDown = true
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isDragCleared && list.isUnmoved)
            try list.press(MouseDrivenCancelList.escapeKeyCode, isRepeat: true)
            #expect(list.keys().isEmpty, "the rest of it is not for the app")
            isDown = false
            try await list.hold()
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.count == 1, "the next drag lands")
        }

        /// That the key came up may be told to nobody, too.
        @Test func theNextEscReachesTheAppWithNoReleaseOfTheLast() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            let watch = try #require(list.state.overlay?.cancelWatch)
            var isDown = false
            watch.isEscapeDown = { isDown }
            watch.hasKeyboard = { _ in true }
            try await list.hold()
            isDown = true
            try await list.wait("let go") { list.isDragCleared }
            isDown = false
            try await list.mouse(.leftMouseUp, 81)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys() == [MouseDrivenCancelList.escapeKeyCode] && !list.isListening && list.isUnmoved)
        }

        @Test func onlyAnEscPressedForThisDragInThisWindowEndsIt() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            let watch = try #require(list.state.overlay?.cancelWatch)
            var isDown = true, hasKeyboard = true, keyboardCheckCount = 0
            watch.isEscapeDown = { keyboardCheckCount += 1; return isDown }
            /// The keyboard is really asked before anything is said of what did not happen.
            func waitForKeyboardCheck() async throws {
                let before = keyboardCheckCount
                try await list.wait("the keyboard is asked") { keyboardCheckCount > before + 2 }
            }
            #expect(!watch.hasKeyboard(list.window), "a window beside every screen has none")
            watch.hasKeyboard = { _ in hasKeyboard }
            try await list.hold()
            try await waitForKeyboardCheck()
            #expect(list.state.heldItemID == 5, "down since before the drag")
            hasKeyboard = false
            isDown = false
            try await waitForKeyboardCheck()
            isDown = true
            try await waitForKeyboardCheck()
            #expect(list.state.heldItemID == 5, "pressed in another app or window")
            isDown = false
            try await waitForKeyboardCheck()
            hasKeyboard = true
            isDown = true
            try await list.wait("let go") { list.isDragCleared }
            try await list.mouse(.leftMouseUp, 81)
            let before = keyboardCheckCount
            try await list.waitUntilStill()
            #expect(keyboardCheckCount == before && list.isUnmoved, "asked only while an item is held")
        }

        /// A field that is typed in takes Esc itself, if it gets it.
        @Test func escEndsTheDragWithTheFocusInAField() async throws {
            let focusLock = try await KeyboardFocusLock.acquire()
            defer { focusLock.release() }
            let model = ListModel.twentyGroupsOf500()
            model.groups[0].items[3].hasField = true
            let list = try await MouseDrivenCancelList(model)
            defer { list.close() }
            func firstTextField(in view: NSView) -> NSTextField? { (view as? NSTextField) ?? view.subviews.lazy.compactMap(firstTextField).first }
            let shown = try #require(firstTextField(in: list.view))
            #expect(list.window.makeFirstResponder(shown))
            let editor = try #require(list.window.firstResponder as? NSTextView)
            try await list.hold()
            #expect(list.window.firstResponder === editor)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.isDragCleared && list.keys().isEmpty && list.window.firstResponder === editor)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.isEmpty)
            // With nothing held the same key is seen.
            #expect(list.window.firstResponder === editor)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys() == [MouseDrivenCancelList.escapeKeyCode])
        }

        /// It could close a sheet, or leave full screen.
        @Test func theRestOfTheEscThatCancelledIsNotForTheApp() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.hold()
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            for _ in 0..<3 { try list.press(MouseDrivenCancelList.escapeKeyCode, isRepeat: true) }
            try await list.mouse(.leftMouseUp, 81)
            try list.press(MouseDrivenCancelList.escapeKeyCode, isRepeat: true)
            #expect(list.keys().isEmpty && list.isListening)
            try list.release(MouseDrivenCancelList.escapeKeyCode)
            #expect(!list.isListening, "nothing more of it can come")
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            try list.press(MouseDrivenCancelList.escapeKeyCode, isRepeat: true)
            #expect(list.keys() == [MouseDrivenCancelList.escapeKeyCode, MouseDrivenCancelList.escapeKeyCode])
            #expect(list.isUnmoved)
        }

        /// Both are watched while an item is held, and each until the rest of it is over.
        @Test func escWhileTheRightButtonIsDownTakesBoth() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            /// The rows have no menu that could open.
            func isTold(_ type: NSEvent.EventType) throws -> Bool {
                let event = try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: 150), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: list.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                )).withItsButton()
                NSApplication.shared.sendEvent(event)
                return list.window.currentEvent === event
            }
            try await list.hold()
            #expect(try !isTold(.rightMouseDown))
            try await list.waitUntilStill()
            #expect(list.state.heldItemID == 5)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.isDragCleared && list.keys().isEmpty)
            #expect(try !isTold(.rightMouseUp))
            try list.release(MouseDrivenCancelList.escapeKeyCode)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isDragCleared && list.isUnmoved && !list.isListening)
            #expect(try isTold(.rightMouseDown) && isTold(.rightMouseUp))
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys() == [MouseDrivenCancelList.escapeKeyCode])
        }

        /// The key may come up where nobody tells it, such as in another app.
        @Test(arguments: [MouseDrivenCancelList.escapeKeyCode, MouseDrivenCancelList.letterAKeyCode]) func aNewKeyIsNeverLost(key: UInt16) async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.hold()
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.isListening)
            try list.press(key)
            #expect(list.keys() == [key] && !list.isListening)
        }

        /// The next drag starts while the Esc that ended the last one is still down.
        @Test func anEscThatIsStillDownDoesNotEndTheNextDrag() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.hold()
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            try await list.mouse(.leftMouseUp, 81)
            try await list.hold()
            try list.press(MouseDrivenCancelList.escapeKeyCode, isRepeat: true)
            #expect(list.state.heldItemID == 5 && list.isWatching && list.keys().isEmpty)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.count == 1 && list.isDragCleared)
            try list.press(MouseDrivenCancelList.escapeKeyCode, isRepeat: true)
            #expect(list.keys().isEmpty, "still the Esc that the first drag took")
            try list.release(MouseDrivenCancelList.escapeKeyCode)
            #expect(!list.isListening)
        }

        @Test func noListenerIsLeftWhenTheListGoesAwayBeforeTheKeyComesUp() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.hold()
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.isListening)
            list.window.contentView = nil
            #expect(!list.isListening)
        }

        /// By itself: what goes on to the app when a key comes up, and that nothing outlives the listener.
        @Test func onlyTheReleaseOfItsOwnEscIsTaken() throws {
            let window = MouseDrivenCancelList.emptyWindow()
            defer { window.orderOut(nil) }
            var watch: CancelWatch? = CancelWatch(), cancels = 0
            func isTaken(_ key: UInt16, _ type: NSEvent.EventType = .keyDown, isRepeat: Bool = false) throws -> Bool {
                try watch?.consumesKey(MouseDrivenCancelList.event(key, type, in: window, isRepeat: isRepeat)) == true
            }
            watch?.start(in: window) { cancels += 1 }
            #expect(try isTaken(MouseDrivenCancelList.escapeKeyCode, isRepeat: true) && cancels == 0, "down since before the drag: no cancel, and nothing closes under the item")
            #expect(try !isTaken(MouseDrivenCancelList.escapeKeyCode, .keyUp), "the app was told that it went down")
            #expect(try isTaken(MouseDrivenCancelList.escapeKeyCode) && cancels == 1)
            #expect(try !isTaken(MouseDrivenCancelList.letterAKeyCode, .keyUp) && isTaken(MouseDrivenCancelList.escapeKeyCode, .keyUp) && !isTaken(MouseDrivenCancelList.escapeKeyCode, .keyUp))
            // The next drag while the Esc is down: one monitor, not two.
            weak var old: AnyObject?
            try autoreleasepool {
                watch?.start(in: window) { cancels += 1 }
                let isOurs = try isTaken(MouseDrivenCancelList.escapeKeyCode)
                #expect(isOurs)
                old = watch?.keyMonitor as AnyObject?
                #expect(old != nil)
                watch?.start(in: window) { cancels += 1 }
            }
            #expect(old == nil && watch?.isListening == true)
            for isCancelled in [false, true] {
                weak var monitor: AnyObject?
                try autoreleasepool {
                    watch = CancelWatch()
                    watch?.start(in: window) { cancels += 1 }
                    if isCancelled { _ = try isTaken(MouseDrivenCancelList.escapeKeyCode) }
                    monitor = watch?.keyMonitor as AnyObject?
                    #expect(monitor != nil)
                    watch = nil
                }
                #expect(monitor == nil, "cancelled: \(isCancelled)")
            }
        }

        @Test func escReachesTheAppWhenNothingIsHeld() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys().count == 1)
            // Pressed, and moved less than a drag needs.
            try await list.mouse(.leftMouseDown, 250)
            try await list.mouse(.leftMouseDragged, 248)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys().count == 2 && list.state.heldItemID == nil)
            // It was not for the drag: that starts as usual.
            try await list.mouse(.leftMouseDragged, 200)
            #expect(list.state.heldItemID == 5)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys().count == 2 && list.isDragCleared)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys().count == 3, "the button is still down, but nothing is held")
            try await list.mouse(.leftMouseUp, 200)
            #expect(list.isUnmoved)
        }

        @Test func otherKeysAndOtherWindowsAreLeftAlone() async throws {
            let list = try await MouseDrivenCancelList(), other = MouseDrivenCancelList.emptyWindow()
            defer { list.close(); other.orderOut(nil) }
            try await list.hold()
            try list.press(MouseDrivenCancelList.letterAKeyCode)
            #expect(list.keys() == [MouseDrivenCancelList.letterAKeyCode] && list.state.heldItemID == 5)
            try MouseDrivenCancelList.press(MouseDrivenCancelList.escapeKeyCode, in: other)
            #expect(list.keys(in: other) == [MouseDrivenCancelList.escapeKeyCode] && list.state.heldItemID == 5)
            for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] { NotificationCenter.default.post(name: name, object: other) }
            #expect(list.state.heldItemID == 5 && list.isWatching)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isDragCleared && list.model.moves.count == 1)
        }

        // MARK: The keyboard goes elsewhere

        enum Loss: CaseIterable { case window, app, closed, takenOut }

        /// - Parameter isReleased: whether the release of the button is told. It may never come.
        @Test(arguments: Loss.allCases, [true, false]) func losingTheKeyboardEndsTheDrag(loss: Loss, isReleased: Bool) async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.hold()
            switch loss {
            case .window: NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window)
            case .app: NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApplication.shared)
            case .closed: list.window.close()
            case .takenOut:
                list.window.contentView = nil
                #expect(!list.isWatching)
                // Views may be updated right then, so the drag is told a turn later.
                try await list.wait("let go") { list.state.heldItemID == nil }
            }
            #expect(list.isDragCleared && list.model.toldBeginsAndEnds == [.began, .cancelled], "the app is told how it ended")
            if loss == .takenOut { list.window.contentView = list.view }
            if loss == .closed { list.window.orderFrontRegardless() }
            try await list.waitUntilStill()
            if isReleased { try await list.mouse(.leftMouseUp, 81) }
            #expect(list.isDragCleared && list.isUnmoved)
            try list.press(MouseDrivenCancelList.escapeKeyCode)
            #expect(list.keys() == [MouseDrivenCancelList.escapeKeyCode] && !list.isListening, "no listener is left")
            // The next drag, from another row.
            try await list.hold(from: 290)
            #expect(list.state.heldItemID == 6)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isDragCleared && list.model.moves == [MoveEnd(itemID: 6, groupID: 0, nextItemID: 1)])
        }

        /// The pointer stands still at the lower edge, the list does not.
        /// - Parameter isEsc: or the window loses the keyboard.
        @Test(arguments: [true, false]) func cancelStopsTheScrollingToo(isEsc: Bool) async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
            let scrollView = try #require(firstScrollView(in: list.view)), edges = try #require(list.state.overlay).edgeScroller
            var scrollOffset: CGFloat { scrollView.contentView.bounds.minY }
            // No display calls for a frame there.
            func runEdgeScroll() { for _ in 0..<60 { edges.step(seconds: 1 / 120); list.view.layoutSubtreeIfNeeded() } }
            for y in [250, 300, 397, 397] as [CGFloat] { try await list.mouse(y == 250 ? .leftMouseDown : .leftMouseDragged, y) }
            runEdgeScroll()
            let firstScrollOffset = scrollOffset
            #expect(firstScrollOffset > 50 && edges.isRunning && list.state.heldItemID == 5 && list.state.line != nil)
            runEdgeScroll()
            let lastScrollOffset = scrollOffset
            #expect(lastScrollOffset > firstScrollOffset, "it goes on")
            if isEsc { try list.press(MouseDrivenCancelList.escapeKeyCode) } else { NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window) }
            #expect(!edges.isRunning && list.isDragCleared, "in the same turn")
            runEdgeScroll()
            // Nor does the rest of the drag start it again.
            try await list.mouse(.leftMouseDragged, 398)
            runEdgeScroll()
            #expect(!edges.isRunning && scrollOffset == lastScrollOffset)
            try await list.mouse(.leftMouseUp, 398)
            #expect(scrollOffset == lastScrollOffset && list.isUnmoved && list.keys().isEmpty)
            // The next drag scrolls and lands.
            for y in [200, 250, 397, 397] as [CGFloat] { try await list.mouse(y == 200 ? .leftMouseDown : .leftMouseDragged, y) }
            runEdgeScroll()
            #expect(edges.isRunning && scrollOffset > lastScrollOffset)
            try await list.mouse(.leftMouseUp, 397)
            #expect(list.isDragCleared && !edges.isRunning && list.model.moves.count == 1)
        }

        // MARK: Drops that are no move

        /// Beside the list, below the window, and on its own row.
        @Test(arguments: [CGPoint(x: -60, y: 100), CGPoint(x: 40, y: 480), CGPoint(x: 40, y: 252)]) func aDropWithNoPlaceIsNotTold(point: CGPoint) async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.hold()
            try await list.mouse(.leftMouseDragged, point.y, x: point.x)
            #expect(list.state.heldItemID == 5)
            try await list.mouse(.leftMouseUp, point.y, x: point.x)
            #expect(list.isDragCleared && list.isUnmoved)
            // The same way ends in a move over another row.
            try await list.hold()
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.count == 1)
        }

        // MARK: What is seen

        /// The first picture after it, also when the app animates in that moment, as with a sheet that opens. That such
        /// an animation is seen in this window, `anAnimationOfTheAppDoesNotSlideTheDrop` shows.
        @Test(arguments: [false, true]) func theFirstPictureAfterACancelIsAsBefore(isAnimated: Bool) {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: 250), at: CGPoint(x: 40, y: 80))
            list.waitUntilStill(2)
            #expect(list.pixelRows(of: .dimmedRed) == 236...275 && list.pixelRows(of: .green) != nil && list.pixelRows(of: .red, x: 200) != nil)
            withAnimation(isAnimated ? .linear(duration: 2) : nil) { list.state.cancel() }
            list.turn()
            let column = list.colors(inPixelColumn: 200)
            #expect(column.indices.filter { column[$0] == .red } == Array(236...275))
            #expect(!column.contains(.green) && !column.contains(.dimmedRed))
            #expect(list.model.moves.isEmpty)
        }
    }
}
