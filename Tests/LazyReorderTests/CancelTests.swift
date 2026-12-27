import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// A real list in a window that lies beside every screen, driven by mouse and key events as the app gets them.
private final class LiveList {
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

    let model: Model
    let state = DragState<Int, Int>()
    let window = LiveList.emptyWindow()
    let view: NSView

    init(_ model: Model = .long()) async throws {
        self.model = model
        let host = NSHostingView(rootView: TestList<EmptyView>(model: model, state: state, picture: nil))
        host.sizingOptions = []
        view = host
        window.contentView = host
        NSApplication.shared.mainMenu = menu
        try await wait("the rows are there") { state.links[5]?.row != nil && state.stage?.window != nil }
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
    func settle() async throws {
        struct Now: Equatable { let drag: Seen, moves: Int, isWatching: Bool, isListening: Bool }
        try await sleepUntil(still: 5, seen: { Now(drag: Seen(state), moves: model.moves.count, isWatching: isWatching, isListening: isListening) }, turn: view.layoutSubtreeIfNeeded)
    }

    func mouse(_ type: NSEvent.EventType, _ y: CGFloat, x: CGFloat = 40) async throws {
        window.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: x, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )))
        try await settle()
    }

    /// Item 5 stands at 236 to 275. The line is at 76 then.
    func hold(from y: CGFloat = 250) async throws {
        try await mouse(.leftMouseDown, y)
        for next in [y - 10, 120, 81] { try await mouse(.leftMouseDragged, next) }
        #expect(state.held != nil && state.line != nil && state.stage?.heldLayer != nil && isWatching)
    }

    nonisolated static let esc: UInt16 = 53, a: UInt16 = 0

    /// The way every key takes in an app.
    static func press(_ key: UInt16, in window: NSWindow, isRepeat: Bool = false) throws {
        NSApplication.shared.sendEvent(try event(key, in: window, isRepeat: isRepeat))
    }
    static func event(_ key: UInt16, _ type: NSEvent.EventType = .keyDown, in window: NSWindow, isRepeat: Bool = false, at time: TimeInterval = ProcessInfo.processInfo.systemUptime) throws -> NSEvent {
        let text = key == esc ? "\u{1b}" : "a"
        return try #require(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: time,
            windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: isRepeat, keyCode: key
        ))
    }
    func press(_ key: UInt16, isRepeat: Bool = false) throws { try Self.press(key, in: window, isRepeat: isRepeat) }
    func release(_ key: UInt16) throws { NSApplication.shared.sendEvent(try Self.event(key, .keyUp, in: window)) }

    var isWatching: Bool { state.stage?.isWatching == true }
    /// Also for the rest of an Esc that has cancelled.
    var isListening: Bool { state.stage?.isListening == true }

    /// Nothing is held, drawn above the list, dimmed or listened for.
    var isClean: Bool {
        state.held == nil && state.line == nil && state.picture == nil && state.stage?.heldLayer == nil && !isWatching
            && state.links.values.allSatisfy { $0.isDimmed != true }
    }

    var isUnmoved: Bool { model.moves.isEmpty && model.parts == Model.long().parts }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension ShownListTests {
    struct CancelTests {
        // MARK: Esc

        @Test func escEndsTheDragAndGoesNoFurther() async throws {
            let list = try await LiveList()
            defer { list.close() }
            try await list.hold()
            try list.press(LiveList.esc)
            #expect(list.isClean, "in the same turn")
            #expect(list.keys().isEmpty)
            // The button is still down: the rest of this drag holds nothing, and its release moves nothing.
            try await list.mouse(.leftMouseDragged, 150)
            #expect(list.isClean)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isClean && list.isUnmoved)
            // The next one starts at once, and lands.
            try await list.hold()
            #expect(list.state.held == 5)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isClean && list.model.moves == [LazyReorderMove(item: 5, group: 0, before: 1)])
            try list.press(LiveList.esc)
            #expect(list.keys() == [LiveList.esc], "after the drop the app gets it")
        }

        /// While the button is down the app drops every key it takes from its queue, so no event tells of this one.
        @Test func escThatNoEventTellsOfEndsTheDrag() async throws {
            let list = try await LiveList()
            defer { list.close() }
            let watch = try #require(list.state.stage?.cancelWatch)
            var isDown = false, looks = 0
            watch.isEscDown = { looks += 1; return isDown }
            watch.hasKeyboard = { [window = list.window] in $0 === window }
            try await list.hold()
            let before = looks
            try await list.wait("the keyboard is asked") { looks > before + 2 }
            #expect(list.state.held == 5, "not pressed yet")
            isDown = true
            try await list.wait("let go") { list.isClean }
            try await list.mouse(.leftMouseDragged, 150)
            #expect(list.isClean, "the rest of this drag holds nothing")
            // Told late, when the button is up. It is the same Esc, and so are its repeats.
            let late = ProcessInfo.processInfo.systemUptime - 5
            try await list.mouse(.leftMouseUp, 81)
            for key in [LiveList.a, LiveList.esc] { NSApplication.shared.sendEvent(try LiveList.event(key, in: list.window, at: late)) }
            try list.press(LiveList.esc, isRepeat: true)
            #expect(list.isUnmoved && list.keys() == [LiveList.a], "what was typed before it is the app's")
            isDown = false
            try list.release(LiveList.esc)
            #expect(!list.isListening)
            try list.press(LiveList.esc)
            #expect(list.keys() == [LiveList.a, LiveList.esc])
        }

        @Test func escRightBeforeTheReleaseCancels() async throws {
            let list = try await LiveList()
            defer { list.close() }
            let watch = try #require(list.state.stage?.cancelWatch)
            var isDown = false
            watch.isEscDown = { isDown }
            watch.hasKeyboard = { _ in true }
            try await list.hold()
            // No turn of the main thread between the two.
            isDown = true
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isClean && list.isUnmoved)
            try list.press(LiveList.esc, isRepeat: true)
            #expect(list.keys().isEmpty, "the rest of it is not for the app")
            isDown = false
            try await list.hold()
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.count == 1, "the next drag lands")
        }

        /// That the key came up may be told to nobody, too.
        @Test func theNextEscReachesTheAppWithNoReleaseOfTheLast() async throws {
            let list = try await LiveList()
            defer { list.close() }
            let watch = try #require(list.state.stage?.cancelWatch)
            var isDown = false
            watch.isEscDown = { isDown }
            watch.hasKeyboard = { _ in true }
            try await list.hold()
            isDown = true
            try await list.wait("let go") { list.isClean }
            isDown = false
            try await list.mouse(.leftMouseUp, 81)
            try list.press(LiveList.esc)
            #expect(list.keys() == [LiveList.esc] && !list.isListening && list.isUnmoved)
        }

        @Test func onlyAnEscPressedForThisDragInThisWindowEndsIt() async throws {
            let list = try await LiveList()
            defer { list.close() }
            let watch = try #require(list.state.stage?.cancelWatch)
            var isDown = true, hasKeyboard = true, looks = 0
            watch.isEscDown = { looks += 1; return isDown }
            /// The keyboard is really asked before anything is said of what did not happen.
            func look() async throws {
                let before = looks
                try await list.wait("the keyboard is asked") { looks > before + 2 }
            }
            #expect(!watch.hasKeyboard(list.window), "a window beside every screen has none")
            watch.hasKeyboard = { _ in hasKeyboard }
            try await list.hold()
            try await look()
            #expect(list.state.held == 5, "down since before the drag")
            hasKeyboard = false
            isDown = false
            try await look()
            isDown = true
            try await look()
            #expect(list.state.held == 5, "pressed in another app or window")
            isDown = false
            try await look()
            hasKeyboard = true
            isDown = true
            try await list.wait("let go") { list.isClean }
            try await list.mouse(.leftMouseUp, 81)
            let before = looks
            try await list.settle()
            #expect(looks == before && list.isUnmoved, "asked only while an item is held")
        }

        /// A field that is typed in takes Esc itself, if it gets it.
        @Test func escEndsTheDragWithTheFocusInAField() async throws {
            let turn = try await FocusTurn.take()
            defer { turn.done() }
            let model = Model.long()
            model.parts[0].items[3].hasField = true
            let list = try await LiveList(model)
            defer { list.close() }
            func field(_ view: NSView) -> NSTextField? { (view as? NSTextField) ?? view.subviews.lazy.compactMap(field).first }
            let shown = try #require(field(list.view))
            #expect(list.window.makeFirstResponder(shown))
            let editor = try #require(list.window.firstResponder as? NSTextView)
            try await list.hold()
            #expect(list.window.firstResponder === editor)
            try list.press(LiveList.esc)
            #expect(list.isClean && list.keys().isEmpty && list.window.firstResponder === editor)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.isEmpty)
            // With nothing held the same key is seen.
            #expect(list.window.firstResponder === editor)
            try list.press(LiveList.esc)
            #expect(list.keys() == [LiveList.esc])
        }

        /// It could close a sheet, or leave full screen.
        @Test func theRestOfTheEscThatCancelledIsNotForTheApp() async throws {
            let list = try await LiveList()
            defer { list.close() }
            try await list.hold()
            try list.press(LiveList.esc)
            for _ in 0..<3 { try list.press(LiveList.esc, isRepeat: true) }
            try await list.mouse(.leftMouseUp, 81)
            try list.press(LiveList.esc, isRepeat: true)
            #expect(list.keys().isEmpty && list.isListening)
            try list.release(LiveList.esc)
            #expect(!list.isListening, "nothing more of it can come")
            try list.press(LiveList.esc)
            try list.press(LiveList.esc, isRepeat: true)
            #expect(list.keys() == [LiveList.esc, LiveList.esc])
            #expect(list.isUnmoved)
        }

        /// Both are watched while an item is held, and each until the rest of it is over.
        @Test func escWhileTheRightButtonIsDownTakesBoth() async throws {
            let list = try await LiveList()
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
            try await list.settle()
            #expect(list.state.held == 5)
            try list.press(LiveList.esc)
            #expect(list.isClean && list.keys().isEmpty)
            #expect(try !isTold(.rightMouseUp))
            try list.release(LiveList.esc)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isClean && list.isUnmoved && !list.isListening)
            #expect(try isTold(.rightMouseDown) && isTold(.rightMouseUp))
            try list.press(LiveList.esc)
            #expect(list.keys() == [LiveList.esc])
        }

        /// The key may come up where nobody tells it, such as in another app.
        @Test(arguments: [LiveList.esc, LiveList.a]) func aNewKeyIsNeverLost(key: UInt16) async throws {
            let list = try await LiveList()
            defer { list.close() }
            try await list.hold()
            try list.press(LiveList.esc)
            #expect(list.isListening)
            try list.press(key)
            #expect(list.keys() == [key] && !list.isListening)
        }

        /// The next drag starts while the Esc that ended the last one is still down.
        @Test func anEscThatIsStillDownDoesNotEndTheNextDrag() async throws {
            let list = try await LiveList()
            defer { list.close() }
            try await list.hold()
            try list.press(LiveList.esc)
            try await list.mouse(.leftMouseUp, 81)
            try await list.hold()
            try list.press(LiveList.esc, isRepeat: true)
            #expect(list.state.held == 5 && list.isWatching && list.keys().isEmpty)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.count == 1 && list.isClean)
            try list.press(LiveList.esc, isRepeat: true)
            #expect(list.keys().isEmpty, "still the Esc that the first drag took")
            try list.release(LiveList.esc)
            #expect(!list.isListening)
        }

        @Test func noListenerIsLeftWhenTheListGoesAwayBeforeTheKeyComesUp() async throws {
            let list = try await LiveList()
            defer { list.close() }
            try await list.hold()
            try list.press(LiveList.esc)
            #expect(list.isListening)
            list.window.contentView = nil
            #expect(!list.isListening)
        }

        /// By itself: what goes on to the app when a key comes up, and that nothing outlives the listener.
        @Test func onlyTheReleaseOfItsOwnEscIsTaken() throws {
            let window = LiveList.emptyWindow()
            defer { window.orderOut(nil) }
            var watch: CancelWatch? = CancelWatch(), cancels = 0
            func isTaken(_ key: UInt16, _ type: NSEvent.EventType = .keyDown, isRepeat: Bool = false) throws -> Bool {
                try watch?.takes(LiveList.event(key, type, in: window, isRepeat: isRepeat)) == true
            }
            watch?.start(in: window) { cancels += 1 }
            #expect(try isTaken(LiveList.esc, isRepeat: true) && cancels == 0, "down since before the drag: no cancel, and nothing closes under the item")
            #expect(try !isTaken(LiveList.esc, .keyUp), "the app was told that it went down")
            #expect(try isTaken(LiveList.esc) && cancels == 1)
            #expect(try !isTaken(LiveList.a, .keyUp) && isTaken(LiveList.esc, .keyUp) && !isTaken(LiveList.esc, .keyUp))
            // The next drag while the Esc is down: one monitor, not two.
            weak var old: AnyObject?
            try autoreleasepool {
                watch?.start(in: window) { cancels += 1 }
                let isOurs = try isTaken(LiveList.esc)
                #expect(isOurs)
                old = watch?.keys as AnyObject?
                #expect(old != nil)
                watch?.start(in: window) { cancels += 1 }
            }
            #expect(old == nil && watch?.isListening == true)
            for isCancelled in [false, true] {
                weak var monitor: AnyObject?
                try autoreleasepool {
                    watch = CancelWatch()
                    watch?.start(in: window) { cancels += 1 }
                    if isCancelled { _ = try isTaken(LiveList.esc) }
                    monitor = watch?.keys as AnyObject?
                    #expect(monitor != nil)
                    watch = nil
                }
                #expect(monitor == nil, "cancelled: \(isCancelled)")
            }
        }

        @Test func escReachesTheAppWhenNothingIsHeld() async throws {
            let list = try await LiveList()
            defer { list.close() }
            try list.press(LiveList.esc)
            #expect(list.keys().count == 1)
            // Pressed, and moved less than a drag needs.
            try await list.mouse(.leftMouseDown, 250)
            try await list.mouse(.leftMouseDragged, 248)
            try list.press(LiveList.esc)
            #expect(list.keys().count == 2 && list.state.held == nil)
            // It was not for the drag: that starts as usual.
            try await list.mouse(.leftMouseDragged, 200)
            #expect(list.state.held == 5)
            try list.press(LiveList.esc)
            #expect(list.keys().count == 2 && list.isClean)
            try list.press(LiveList.esc)
            #expect(list.keys().count == 3, "the button is still down, but nothing is held")
            try await list.mouse(.leftMouseUp, 200)
            #expect(list.isUnmoved)
        }

        @Test func otherKeysAndOtherWindowsAreLeftAlone() async throws {
            let list = try await LiveList(), other = LiveList.emptyWindow()
            defer { list.close(); other.orderOut(nil) }
            try await list.hold()
            try list.press(LiveList.a)
            #expect(list.keys() == [LiveList.a] && list.state.held == 5)
            try LiveList.press(LiveList.esc, in: other)
            #expect(list.keys(in: other) == [LiveList.esc] && list.state.held == 5)
            for name in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] { NotificationCenter.default.post(name: name, object: other) }
            #expect(list.state.held == 5 && list.isWatching)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isClean && list.model.moves.count == 1)
        }

        // MARK: The keyboard goes elsewhere

        enum Loss: CaseIterable { case window, app, closed, takenOut }

        /// - Parameter isReleased: whether the release of the button is told. It may never come.
        @Test(arguments: Loss.allCases, [true, false]) func losingTheKeyboardEndsTheDrag(loss: Loss, isReleased: Bool) async throws {
            let list = try await LiveList()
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
                try await list.wait("let go") { list.state.held == nil }
            }
            #expect(list.isClean)
            if loss == .takenOut { list.window.contentView = list.view }
            if loss == .closed { list.window.orderFrontRegardless() }
            try await list.settle()
            if isReleased { try await list.mouse(.leftMouseUp, 81) }
            #expect(list.isClean && list.isUnmoved)
            try list.press(LiveList.esc)
            #expect(list.keys() == [LiveList.esc] && !list.isListening, "no listener is left")
            // The next drag, from another row.
            try await list.hold(from: 290)
            #expect(list.state.held == 6)
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.isClean && list.model.moves == [LazyReorderMove(item: 6, group: 0, before: 1)])
        }

        /// The pointer stands still at the lower edge, the list does not.
        /// - Parameter isEsc: or the window loses the keyboard.
        @Test(arguments: [true, false]) func cancelStopsTheScrollingToo(isEsc: Bool) async throws {
            let list = try await LiveList()
            defer { list.close() }
            func find(_ view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first }
            let scroller = try #require(find(list.view)), edges = try #require(list.state.stage).edges
            var place: CGFloat { scroller.contentView.bounds.minY }
            // No display calls for a frame there.
            func scroll() { for _ in 0..<60 { edges.step(seconds: 1 / 120); list.view.layoutSubtreeIfNeeded() } }
            for y in [250, 300, 397, 397] as [CGFloat] { try await list.mouse(y == 250 ? .leftMouseDown : .leftMouseDragged, y) }
            scroll()
            let there = place
            #expect(there > 50 && edges.isRunning && list.state.held == 5 && list.state.line != nil)
            scroll()
            let last = place
            #expect(last > there, "it goes on")
            if isEsc { try list.press(LiveList.esc) } else { NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window) }
            #expect(!edges.isRunning && list.isClean, "in the same turn")
            scroll()
            // Nor does the rest of the drag start it again.
            try await list.mouse(.leftMouseDragged, 398)
            scroll()
            #expect(!edges.isRunning && place == last)
            try await list.mouse(.leftMouseUp, 398)
            #expect(place == last && list.isUnmoved && list.keys().isEmpty)
            // The next drag scrolls and lands.
            for y in [200, 250, 397, 397] as [CGFloat] { try await list.mouse(y == 200 ? .leftMouseDown : .leftMouseDragged, y) }
            scroll()
            #expect(edges.isRunning && place > last)
            try await list.mouse(.leftMouseUp, 397)
            #expect(list.isClean && !edges.isRunning && list.model.moves.count == 1)
        }

        // MARK: Drops that are no move

        /// Beside the list, below the window, and on its own row.
        @Test(arguments: [CGPoint(x: -60, y: 100), CGPoint(x: 40, y: 480), CGPoint(x: 40, y: 252)]) func aDropWithNoPlaceIsNotTold(point: CGPoint) async throws {
            let list = try await LiveList()
            defer { list.close() }
            try await list.hold()
            try await list.mouse(.leftMouseDragged, point.y, x: point.x)
            #expect(list.state.held == 5)
            try await list.mouse(.leftMouseUp, point.y, x: point.x)
            #expect(list.isClean && list.isUnmoved)
            // The same way ends in a move over another row.
            try await list.hold()
            try await list.mouse(.leftMouseUp, 81)
            #expect(list.model.moves.count == 1)
        }

        // MARK: What is seen

        /// The first picture after it, also when the app animates in that moment, as with a sheet that opens. That such
        /// an animation is seen in this window, `anAnimationOfTheAppDoesNotSlideTheDrop` shows.
        @Test(arguments: [false, true]) func theFirstPictureAfterACancelIsAsBefore(isAnimated: Bool) {
            let list = ShownList(.long())
            defer { list.close() }
            list.drag(CGPoint(x: 40, y: 250), CGPoint(x: 40, y: 80))
            list.settle(2)
            #expect(list.rows(.pale) == 236...275 && list.rows(.green) != nil && list.rows(.red, x: 200) != nil)
            withAnimation(isAnimated ? .linear(duration: 2) : nil) { list.state.cancel() }
            list.turn()
            let column = list.column(200)
            #expect(column.indices.filter { column[$0] == .red } == Array(236...275))
            #expect(!column.contains(.green) && !column.contains(.pale))
            #expect(list.model.moves.isEmpty)
        }
    }
}
