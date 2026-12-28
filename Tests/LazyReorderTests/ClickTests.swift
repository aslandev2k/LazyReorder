import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What the rows of a ``MouseDrivenClickList`` were told.
@Observable final class Clicked {
    enum Control { case on, disabled, gone }

    var text = "abc"
    /// What the button of every row is.
    var button = Control.on
    @ObservationIgnored var buttons = 0
    @ObservationIgnored var rows = 0
    @ObservationIgnored var moves = 0
    @ObservationIgnored var rowEvaluationCount = 0
    /// Each time the pointer came over a row or left it.
    @ObservationIgnored var hovers: [String] = []
}

/// Notes what it is told of the other buttons. It keeps their presses: so no menu opens, which would wait for a click.
private struct OtherButtonsCounter: NSViewRepresentable {
    final class Counter: NSView {
        var told: [String] = []
        override func rightMouseDown(with event: NSEvent) { told.append("right down") }
        override func rightMouseDragged(with event: NSEvent) { told.append("right dragged") }
        override func rightMouseUp(with event: NSEvent) { told.append("right up") }
        override func otherMouseDown(with event: NSEvent) { told.append("other down") }
        override func otherMouseDragged(with event: NSEvent) { told.append("other dragged") }
        override func otherMouseUp(with event: NSEvent) { told.append("other up") }
    }

    func makeNSView(context: Context) -> Counter { Counter() }
    func updateNSView(_ view: Counter, context: Context) {}
}

/// A row that is clicked by a tap gesture, with a counter from 160 to 180, a field from there to 240, a button from
/// 240 to 300, and a menu.
private struct ClickRow: View {
    let item: Item
    let clicked: Clicked
    /// How many clicks count on the row. 0: it takes none.
    let requiredClickCount: Int
    let longPressMaximumDistance: CGFloat?

    var body: some View {
        @Bindable var clicked = clicked
        let _ = clicked.rowEvaluationCount += 1
        HStack(spacing: 0) {
            Text("Item \(item.id)")
            Spacer(minLength: 0)
            OtherButtonsCounter().frame(width: 20)
            TextField("", text: $clicked.text).frame(width: 60)
            if clicked.button == .gone {
                Color.clear.frame(width: 60)
            } else {
                Button("B") { clicked.buttons += 1 }.frame(width: 60).disabled(clicked.button == .disabled)
            }
        }
        .frame(height: 40)
        .contentShape(.rect)
        .gesture(TapGesture(count: max(requiredClickCount, 1)).onEnded { clicked.rows += 1 }, isEnabled: requiredClickCount > 0)
        // It takes far longer than any test, so only the movement ends it.
        .gesture(LongPressGesture(minimumDuration: 60, maximumDistance: longPressMaximumDistance ?? 0), isEnabled: longPressMaximumDistance != nil)
        .contextMenu { Button("Menu of \(item.id)") {} }
        .onHover { clicked.hovers.append("\($0 ? "over" : "left") \(item.id)") }
    }
}

/// The app gives an event out of its queue to the window, which can then ask for it. Here the window is given it at once:
/// the app's queue stops the run loop now and then, and that ends a test run as if all had passed.
final class EventWindow: NSWindow {
    private var event: NSEvent?
    override var currentEvent: NSEvent? { event }

    override func sendEvent(_ event: NSEvent) {
        self.event = event
        super.sendEvent(event)
    }
}

extension NSEvent {
    /// An event that is made says that it is of button 0, whatever its type. SwiftUI and the library look at the number.
    func withItsButton() throws -> NSEvent {
        let button: Int64
        switch type {
        case .rightMouseDown, .rightMouseDragged, .rightMouseUp: button = 1
        case .otherMouseDown, .otherMouseDragged, .otherMouseUp: button = 2
        default: return self
        }
        let numbered = try #require(cgEvent)
        numbered.setIntegerValueField(.mouseEventButtonNumber, value: button)
        let made = try #require(NSEvent(cgEvent: numbered))
        #expect(made.buttonNumber == button && made.window === window && made.locationInWindow == locationInWindow)
        return made
    }
}

/// Whether macOS hides the pointer now, as it does while someone types, until the mouse moves. SwiftUI tells no hover
/// then. The call that says so is no longer given to Swift, so it is looked up by its name. Not found: `false`.
private func isPointerHidden() -> Bool {
    typealias IsVisible = @convention(c) () -> boolean_t
    guard let found = dlsym(dlopen(nil, RTLD_NOW), "CGCursorIsVisible") else { return false }
    return unsafeBitCast(found, to: IsVisible.self)() == 0
}

/// Fifty rows of 40, in a window of 300 by 400 that lies beside every screen, with mouse events.
private final class MouseDrivenClickList {
    let clicked = Clicked()
    let state = DragState<Int, Int>()
    let window: NSWindow
    let host: NSView
    private let usesLibrary: Bool

    /// - Parameters:
    ///   - usesLibrary: `false`: the same list without the library, to compare with.
    ///   - longPressMaximumDistance: of a long press on each row, how far the pointer may move during it. `nil`: the rows
    ///   take none.
    ///   - scale: of a stack around the list with the library, from its top left corner.
    init(usesLibrary: Bool = true, requiredClickCount: Int = 1, longPressMaximumDistance: CGFloat? = nil, scale: CGFloat = 1) {
        self.usesLibrary = usesLibrary
        let clicked = clicked, rows = (0..<50).map { Item(id: $0) }
        let row = { ClickRow(item: $0, clicked: clicked, requiredClickCount: requiredClickCount, longPressMaximumDistance: longPressMaximumDistance) }
        if usesLibrary {
            let list = ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach(rows, in: 0, row: row) } }
            let container = ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in clicked.moves += 1 }, preview: nil, state: state)
            let host = NSHostingView(rootView: ZStack { list.modifier(container) }.scaleEffect(scale, anchor: .topLeading))
            host.sizingOptions = []
            self.host = host
        } else {
            let host = NSHostingView(rootView: ScrollView { LazyVStack(spacing: 0) { ForEach(rows, content: row) } })
            host.sizingOptions = []
            self.host = host
        }
        window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        #expect(window.screen == nil)
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    /// An event tells of no end of its work, and after some nothing is to happen: waits until the list and its rows
    /// have stood still for some turns, which are also the time in which something could come.
    func waitUntilStill() async throws {
        struct ClickListSnapshot: Equatable { let drag: DragSnapshot, evaluated: Int, told: [Int], hovers: Int, text: String }
        try await sleepUntil(
            stillTurns: 5,
            snapshot: { ClickListSnapshot(drag: DragSnapshot(state), evaluated: clicked.rowEvaluationCount, told: [clicked.rows, clicked.buttons, clicked.moves], hovers: clicked.hovers.count, text: clicked.text) },
            turn: host.layoutSubtreeIfNeeded
        )
    }

    func turn() async throws {
        try await Task.sleep(for: .milliseconds(8))
        host.layoutSubtreeIfNeeded()
    }

    func wait(_ what: String, until condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < end else { throw Late(what: what) }
            try await turn()
        }
    }

    struct Late: Error { let what: String }

    /// The rows stand in the window, and the library knows where.
    func waitUntilRowsAreReady() async throws {
        try await wait("the rows are there") {
            clicked.rowEvaluationCount >= 10 && (!usesLibrary || state.overlay != nil && state.containerBounds != nil && state.rowRecords.count >= 10 && state.rowRecords.values.allSatisfy { $0.row != nil })
        }
        try await waitUntilStill()
    }

    /// Nothing of a drag is left.
    var isDragCleared: Bool { state.heldItemID == nil && state.line == nil && state.heldPicture == nil && state.overlay?.shownPictureLayer == nil }

    func event(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, clicks: Int = 1) throws -> NSEvent {
        let event = try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: x, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: type == .leftMouseUp ? 0 : 1
        ))
        return try event.withItsButton()
    }

    /// Moves the pointer with no button down. AppKit tells the view of it, by its tracking area.
    func hover(_ y: CGFloat, enters: Bool = false) throws {
        if enters {
            let area = try #require(host.trackingAreas.first)
            host.mouseEntered(with: try #require(NSEvent.enterExitEvent(
                with: .mouseEntered, location: CGPoint(x: 60, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: Int(bitPattern: Unmanaged.passUnretained(area).toOpaque()), userData: nil
            )))
        }
        host.mouseMoved(with: try event(.mouseMoved, 60, y))
    }

    /// Hovers over an item and waits until it is told.
    ///
    /// The first hover of a new window is sent once more in each turn: none is told while the pointer is hidden, and the mouse
    /// may move meanwhile. Every other one is sent once: one that is lost after a drag would be a fault.
    func hover(_ y: CGFloat, until item: Int, isFirst: Bool = false) async throws {
        let end = ContinuousClock.now + .seconds(5)
        try hover(y, enters: isFirst)
        repeat {
            try await turn()
            if clicked.hovers.last == "over \(item)" { return }
            if isFirst { try hover(y, enters: true) }
        } while ContinuousClock.now < end
        throw Late(what: "Item \(item) is hovered, told was \(clicked.hovers)")
    }

    /// By way of the app, as a real event comes: the library's watch of the button sees only that way.
    func send(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) throws { NSApplication.shared.sendEvent(try event(type, x, y)) }

    /// - Parameter held: the item that is expected to be held then. `nil`: none.
    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, held: Int? = nil) async throws {
        try send(type, x, y)
        if let held { try await wait("Item \(held) is held at \(y)") { state.heldItemID == held } } else { try await waitUntilStill() }
        #expect(state.heldItemID == held, "at \(y)")
    }

    /// A press in Item 2 that is let go `distance` further down.
    func click(_ x: CGFloat, distance: CGFloat, held: Int? = nil) async throws {
        try await mouse(.leftMouseDown, x, 90)
        if distance > 0 { try await mouse(.leftMouseDragged, x, 90 + distance, held: held) }
        try await mouse(.leftMouseUp, x, 90 + distance)
    }

    /// From Item 2 to the lower half of Item 6.
    func dragAndDrop(_ x: CGFloat, held: Int? = nil) async throws {
        try await mouse(.leftMouseDown, x, 90)
        for y in [100, 140, 200, 270] as [CGFloat] { try await mouse(.leftMouseDragged, x, y, held: held) }
        try await mouse(.leftMouseUp, x, 270)
    }
}

// One after the other with the other lists: two windows with a pressed button at the same time disturb each other.
extension HiddenWindowListTests {
    @Suite(.serialized) struct ClickTests {
        private nonisolated static let onRow: CGFloat = 60, onField: CGFloat = 200, onButton: CGFloat = 270

        @Test func aShakyClickIsAClick() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            for (number, distance) in [0, 3, 3.9].enumerated() {
                try await list.click(Self.onRow, distance: distance)
                try await list.wait("the row counts a click of \(distance) points") { list.clicked.rows == number + 1 }
                try await list.click(Self.onButton, distance: distance)
                try await list.wait("the button counts a click of \(distance) points") { list.clicked.buttons == number + 1 }
            }
            // Further than a shaky hand goes, it is a drag.
            try await list.click(Self.onRow, distance: 8, held: 2)
            #expect(list.clicked.rows == 3 && list.clicked.buttons == 3 && list.clicked.moves == 0)
        }

        /// Nothing in the row takes the press, so only the library says what is shaky.
        @Test func aRowThatTakesNoClickIsHeldFromFourPointsOn() async throws {
            let list = MouseDrivenClickList(requiredClickCount: 0)
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            for distance in [0, 3, 3.9] as [CGFloat] { try await list.click(Self.onRow, distance: distance) }
            try await list.click(Self.onRow, distance: 5, held: 2)
            #expect(list.clicked.moves == 0)
        }

        /// The library takes no click away that the same list without it would get.
        @Test func everyClickIsWhatItIsWithoutTheLibrary() async throws {
            let distances: [CGFloat] = [0, 3, 3.9, 4.5, 5, 6, 10]
            var without: [[Int]] = []
            for usesLibrary in [false, true] {
                let list = MouseDrivenClickList(usesLibrary: usesLibrary)
                defer { list.close() }
                try await list.waitUntilRowsAreReady()
                for (number, distance) in distances.enumerated() {
                    for x in [Self.onRow, Self.onButton] {
                        for type in [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] where type != .leftMouseDragged || distance > 0 {
                            try list.send(type, x, type == .leftMouseDown ? 90 : 90 + distance)
                            try await list.waitUntilStill()
                        }
                    }
                    var counts: [Int] { [list.clicked.rows, list.clicked.buttons] }
                    if usesLibrary { try await list.wait("\(without[number]) clicks at \(distance) points") { counts == without[number] } } else { without.append(counts) }
                }
            }
            #expect(without.last?.last == distances.count, "\(without)")
        }

        /// SwiftUI tells the list of a press on a button only at the release: the item would jump away with nothing seen
        /// before. A field keeps the whole press, so it says nothing of the library's own check.
        @Test(arguments: [onButton, onField]) func aDragThatStartsOnAControlMovesNothing(x: CGFloat) async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            // Twice: the second drag starts from what the first one left behind, which must be nothing.
            for _ in 0..<2 {
                try await list.dragAndDrop(x)
                #expect(list.isDragCleared && list.clicked.moves == 0 && list.clicked.buttons == 0)
            }
            // The same way beside it does drag, and evaluates no row.
            let evaluated = list.clicked.rowEvaluationCount
            try await list.dragAndDrop(Self.onRow, held: 2)
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
            #expect(list.clicked.rowEvaluationCount == evaluated)
            // The button is as good as before.
            try await list.click(Self.onButton, distance: 0)
            try await list.wait("the button counts") { list.clicked.buttons == 1 }
        }

        /// With no turn of the main thread between the events: a quick hand, or an app that was busy.
        @Test(arguments: [[270], [96, 270], [100, 140, 200, 270]] as [[CGFloat]], [0, 1, 2]) func eventsWithNoWaitBetweenThemAreADrag(ys: [CGFloat], requiredClickCount: Int) async throws {
            let list = MouseDrivenClickList(requiredClickCount: requiredClickCount)
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            func quick(_ x: CGFloat) throws {
                try list.send(.leftMouseDown, x, 90)
                for y in ys { try list.send(.leftMouseDragged, x, y) }
                try list.send(.leftMouseUp, x, 270)
            }
            // From the button to Item 6.
            try quick(Self.onButton)
            try await list.waitUntilStill()
            #expect(list.clicked.moves == 0 && list.clicked.buttons == 0 && list.isDragCleared)
            try quick(Self.onRow)
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
            try await list.waitUntilStill()
            #expect(list.clicked.moves == 1 && list.clicked.rows == 0 && list.isDragCleared)
        }

        /// A tap and a long press give the press to the list only a few points out, in points of the window also when
        /// the list is scaled. A slow hand can still drag.
        @Test(arguments: [(1, nil, 1), (2, nil, 1), (0, 10, 1), (2, nil, 2), (0, 10, 2)] as [(Int, CGFloat?, CGFloat)])
        func aSlowDragOnARowThatTakesThePressIsADrag(requiredClickCount: Int, longPressMaximumDistance: CGFloat?, scale: CGFloat) async throws {
            let list = MouseDrivenClickList(requiredClickCount: requiredClickCount, longPressMaximumDistance: longPressMaximumDistance, scale: scale)
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            // In Item 2, and further down in the window.
            let (press, far): (CGFloat, CGFloat) = scale == 1 ? (90, 270) : (180, 390)
            try list.send(.leftMouseDown, Self.onRow, press)
            // Half a point at a time, each event in a turn of its own.
            for y in stride(from: press + 0.5, through: press + 20, by: 0.5) {
                try list.send(.leftMouseDragged, Self.onRow, y)
                try await list.turn()
            }
            try await list.wait("Item 2 is held") { list.state.heldItemID == 2 }
            try await list.mouse(.leftMouseDragged, Self.onRow, far, held: 2)
            try await list.mouse(.leftMouseUp, Self.onRow, far)
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
        }

        /// A long press that lets the pointer move further than the watch does keeps a slow hand: README says it.
        @Test func aLongPressThatReachesFurtherKeepsASlowDrag() async throws {
            let list = MouseDrivenClickList(requiredClickCount: 0, longPressMaximumDistance: 30)
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            try list.send(.leftMouseDown, Self.onRow, 90)
            for y in stride(from: 92, through: 150, by: 2) as StrideThrough<CGFloat> {
                try list.send(.leftMouseDragged, Self.onRow, y)
                try await list.turn()
            }
            try await list.waitUntilStill()
            #expect(list.isDragCleared)
            try await list.mouse(.leftMouseUp, Self.onRow, 150)
            #expect(list.clicked.moves == 0)
            // One movement past its reach is a drag all the same.
            for (type, y) in [(.leftMouseDown, 90), (.leftMouseDragged, 270), (.leftMouseDragged, 270), (.leftMouseUp, 270)] as [(NSEvent.EventType, CGFloat)] {
                try list.send(type, Self.onRow, y)
                try await list.waitUntilStill()
            }
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
        }

        /// The button is disabled or taken away while pressed, with the pointer 5, 20 or 110 points from the press.
        /// Further than 12 points nothing is held. Nearer the item is held as in any drag.
        @Test(arguments: [Clicked.Control.disabled, .gone], [95, 110, 200] as [CGFloat])
        func aButtonThatEndsWhilePressedLeavesNothingBehind(button: Clicked.Control, y: CGFloat) async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            try await list.mouse(.leftMouseDown, Self.onButton, 90)
            // With no turn before the button ends: the event counts as over when the list is told, not sooner.
            try list.send(.leftMouseDragged, Self.onButton, y)
            list.clicked.button = button
            try await list.waitUntilStill()
            var held: [Int?] = [list.state.heldItemID]
            for step in [1, 40, 70] as [CGFloat] {
                try list.send(.leftMouseDragged, Self.onButton, y + step)
                try await list.waitUntilStill()
                held.append(list.state.heldItemID)
            }
            let isNear = y == 95
            // Taken away it is told at once, so a near one is held with no movement. Disabled, with the next one.
            #expect(held == (isNear ? [button == .gone ? 2 : nil, 2, 2, 2] : [nil, nil, nil, nil]), "\(held)")
            try list.send(.leftMouseUp, Self.onButton, y + 70)
            try await list.wait("nothing of the drag is left") { list.isDragCleared && list.clicked.moves == (isNear ? 1 : 0) }
            try await list.waitUntilStill()
            #expect(list.clicked.moves == (isNear ? 1 : 0) && list.clicked.buttons == 0)
            // The next click and the next drag are as always.
            list.clicked.button = .on
            try await list.waitUntilStill()
            let moves = list.clicked.moves
            try await list.click(Self.onButton, distance: 0)
            try await list.wait("the button counts") { list.clicked.buttons == 1 }
            try await list.dragAndDrop(Self.onRow, held: 2)
            try await list.wait("the app is told of a move") { list.clicked.moves == moves + 1 }
        }

        /// The watch is there before anything is held, and goes with the window also when the app keeps the list.
        @Test func theButtonIsWatchedWhileTheListIsInAWindow() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            let watch = try #require(list.state.overlay).pressWatch
            var stops = 0
            watch.didStop = { stops += 1 }
            try list.send(.leftMouseDown, Self.onRow, 90)
            #expect(watch.isActive && watch.path != nil && list.state.heldItemID == nil)
            try list.send(.leftMouseUp, Self.onRow, 90)
            #expect(watch.path == nil)
            list.window.contentView = NSView()
            #expect(!watch.isActive && stops == 1)
            list.window.contentView = list.host
            try await list.wait("the list is watched again") { watch.isActive }
        }

        // MARK: The other buttons

        private static let rightClick: [NSEvent.EventType] = [.rightMouseDown, .rightMouseDragged, .rightMouseUp]
        private static let otherClick: [NSEvent.EventType] = [.otherMouseDown, .otherMouseDragged, .otherMouseUp]

        /// Sends events of the other buttons as they come out of the app's queue, at Item 6.
        /// - Returns: what the row there was told of them.
        private func told(_ types: [NSEvent.EventType], in list: MouseDrivenClickList) throws -> [String] {
            let events = try types.map { try list.event($0, 170, 250) }
            let counter = try #require(list.host.superview?.hitTest(events[0].locationInWindow) as? OtherButtonsCounter.Counter)
            counter.told = []
            for event in events { NSApplication.shared.sendEvent(event) }
            return counter.told
        }

        private func hold(_ list: MouseDrivenClickList) async throws {
            try await list.mouse(.leftMouseDown, Self.onRow, 90)
            for y in [100, 140, 200] as [CGFloat] { try await list.mouse(.leftMouseDragged, Self.onRow, y, held: 2) }
        }

        /// Still held after it, follows the pointer and lands.
        private func goOnAndLand(_ list: MouseDrivenClickList) async throws {
            try await list.waitUntilStill()
            #expect(list.state.heldItemID == 2 && list.state.line != nil && list.clicked.moves == 0)
            let before = list.state.line
            try await list.mouse(.leftMouseDragged, Self.onRow, 270, held: 2)
            #expect(list.state.line != before)
            try await list.mouse(.leftMouseUp, Self.onRow, 270)
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
        }

        /// SwiftUI ends the drag for a press and for a release, and a menu would keep the release from the list.
        @Test func aClickOfAnotherButtonWhileAnItemIsHeldIsNotTold() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            #expect(try told(Self.rightClick, in: list) == ["right down", "right dragged", "right up"])
            #expect(try told(Self.otherClick, in: list) == ["other down", "other dragged", "other up"])
            try await hold(list)
            for click in [Self.rightClick, Self.otherClick] {
                #expect(try told(click, in: list) == [])
                try await list.waitUntilStill()
                #expect(list.state.heldItemID == 2 && list.clicked.moves == 0)
            }
            try await goOnAndLand(list)
            #expect(try told(Self.rightClick, in: list).count == 3 && told(Self.otherClick, in: list).count == 3)
        }

        /// The app gets both ends of a click or none, also when the item was let go of in between.
        @Test(arguments: [true, false]) func aButtonThatIsLetGoAfterTheDropIsNotTold(comesUp: Bool) async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            // A window gives a release only to a view that had a press before.
            #expect(try told(Self.rightClick, in: list).count == 3)
            try await hold(list)
            #expect(try told([.rightMouseDown], in: list) == [])
            try await goOnAndLand(list)
            // The other button was not down.
            #expect(try told(Self.otherClick, in: list).count == 3)
            if comesUp { #expect(try told([.rightMouseDragged, .rightMouseUp], in: list) == []) }
            // Also when nobody said that it came up.
            #expect(try told(Self.rightClick, in: list) == ["right down", "right dragged", "right up"])
        }

        /// The app was told of its press, so it is told of the release too, and SwiftUI would end a drag for that and drop
        /// the item. So no drag starts while the button is down, also when it is pressed between the press and the first
        /// movement.
        @Test(arguments: [true, false], [false, true]) func noDragStartsWhileAnotherButtonIsDown(isRight: Bool, isAfterThePress: Bool) async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            let click = isRight ? Self.rightClick : Self.otherClick, name = isRight ? "right" : "other"
            // Events that are made do not change what the system says of the buttons, so it is said here.
            var down = 0, asked = 0
            try #require(list.state.overlay).otherButtonFilter.pressedButtons = { asked += 1; return down }
            func pressTheOther() throws {
                down |= isRight ? 2 : 4
                #expect(try told([click[0]], in: list) == ["\(name) down"])
            }
            if !isAfterThePress { try pressTheOther() }
            down |= 1
            try await list.mouse(.leftMouseDown, Self.onRow, 90)
            if isAfterThePress { try pressTheOther() }
            try await list.mouse(.leftMouseDragged, Self.onRow, 100)
            // For a button that is pressed after the press, SwiftUI itself may give the list no drag.
            #expect(list.isDragCleared && (isAfterThePress ? asked <= 1 : asked == 1), "asked \(asked)")
            for y in [140, 200] as [CGFloat] { try await list.mouse(.leftMouseDragged, Self.onRow, y) }
            #expect(list.isDragCleared && asked <= 1, "also further on, asked \(asked)")
            // It comes up while the left one is still down: nothing is held for the rest of this press.
            down = 1
            #expect(try told([click[2]], in: list) == ["\(name) up"])
            try await list.waitUntilStill()
            for y in [101, 140, 200, 270] as [CGFloat] { try await list.mouse(.leftMouseDragged, Self.onRow, y) }
            #expect(list.isDragCleared)
            down = 0
            try await list.mouse(.leftMouseUp, Self.onRow, 270)
            #expect(list.isDragCleared && list.clicked.moves == 0)
            // A new press drags, and only its start asks again.
            asked = 0
            down = 1
            try await list.dragAndDrop(Self.onRow, held: 2)
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
            #expect(asked == 1)
        }

        /// SwiftUI ends a drag for that release also before it has told the list of it, on a row with a tap from 4 to 5.25
        /// points of the press. It tells the list afterwards, when no other button is down any more.
        @Test(arguments: [true, false]) func aButtonThatComesUpBeforeTheListIsToldOfTheDragMovesNothing(isRight: Bool) async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            let click = isRight ? Self.rightClick : Self.otherClick, name = isRight ? "right" : "other"
            var down = isRight ? 2 : 4
            try #require(list.state.overlay).otherButtonFilter.pressedButtons = { down }
            #expect(try told([click[0]], in: list) == ["\(name) down"])
            down |= 1
            try await list.mouse(.leftMouseDown, Self.onRow, 90)
            try await list.mouse(.leftMouseDragged, Self.onRow, 95)
            down = 1
            #expect(try told([click[2]], in: list) == ["\(name) up"])
            try await list.waitUntilStill()
            for y in [96, 101, 140, 270] as [CGFloat] { try await list.mouse(.leftMouseDragged, Self.onRow, y) }
            try await list.mouse(.leftMouseUp, Self.onRow, 270)
            #expect(list.isDragCleared && list.clicked.moves == 0)
            try await list.dragAndDrop(Self.onRow, held: 2)
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
        }

        /// Asked of the watch alone: in a list the release would end the drag, and the watch with it.
        @Test func onlyAButtonThatWasKeptBackIsKeptBackToTheEnd() async throws {
            let list = MouseDrivenClickList(), buttons = OtherMouseButtonFilter()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            #expect(try told([.rightMouseDown], in: list) == ["right down"])
            buttons.setActive(true, in: list.window)
            #expect(try told(Self.otherClick, in: list) == [])
            #expect(try told([.rightMouseDragged, .rightMouseUp], in: list) == ["right dragged", "right up"])
            #expect(try told(Self.rightClick, in: list) == [])
            buttons.setActive(false)
            #expect(try told(Self.rightClick, in: list).count == 3)
        }

        /// The pointer is the same in every window, and a menu keeps the release from the list wherever it opens.
        @Test func otherWindowsAreNotToldEither() async throws {
            let list = MouseDrivenClickList(), other = EventWindow(contentRect: CGRect(x: -21_000, y: -20_000, width: 100, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
            other.isReleasedWhenClosed = false
            other.orderFrontRegardless()
            defer { list.close(); other.orderOut(nil) }
            try await list.waitUntilRowsAreReady()
            func isTold() throws -> Bool {
                let events = try [NSEvent.EventType.rightMouseDown, .rightMouseUp].map { type in
                    try #require(NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: 50, y: 50), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: other.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
                    )).withItsButton()
                }
                return events.map { NSApplication.shared.sendEvent($0); return other.currentEvent === $0 } == [true, true]
            }
            #expect(try isTold())
            try await hold(list)
            #expect(try !isTold())
            try await goOnAndLand(list)
            #expect(try isTold())
        }

        /// The app keeps the list, so nothing of it ends by itself.
        @Test func aListThatLeavesItsWindowWhileAnItemIsHeldKeepsNothingBack() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            try await hold(list)
            #expect(try told([.rightMouseDown], in: list) == [])
            #expect(list.state.heldItemID == 2)
            list.window.contentView = NSView()
            for type in [NSEvent.EventType.rightMouseDown, .rightMouseUp] {
                let event = try list.event(type, 170, 250)
                NSApplication.shared.sendEvent(event)
                #expect(list.window.currentEvent === event)
            }
        }

        /// A window that hides by itself, such as a panel, tells nobody that the drag is over.
        @Test func aListWhoseWindowIsHiddenWhileAnItemIsHeldKeepsNothingBack() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            try await hold(list)
            #expect(try told([.rightMouseDown], in: list) == [])
            list.window.orderOut(nil)
            for type in [NSEvent.EventType.rightMouseDown, .rightMouseUp] {
                let event = try list.event(type, 170, 250)
                NSApplication.shared.sendEvent(event)
                #expect(list.window.currentEvent === event)
            }
        }

        /// The app puts the list elsewhere in the same window, and the drag goes on.
        @Test func aListThatStaysInItsWindowStillKeepsTheButtonsBack() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            try await hold(list)
            let stage = try #require(list.state.overlay), window = try #require(stage.window)
            stage.viewWillMove(toWindow: window)
            #expect(list.state.heldItemID == 2)
            #expect(try told([.rightMouseDown, .rightMouseUp], in: list) == [])
        }

        /// AppKit tells of no hover while a button is down, unless a tracking area asks for it. The dragged events come to the view all the same.
        @Test func noOtherRowIsHoveredWhileAnItemIsHeld() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            do {
                try await list.hover(90, until: 2, isFirst: true)
            } catch let late as MouseDrivenClickList.Late where isPointerHidden() {
                withKnownIssue("The test could not begin: the pointer is hidden, and SwiftUI tells no hover then") { throw late }
                return
            }
            try await list.hover(130, until: 3)
            try await list.hover(90, until: 2)
            #expect(list.host.trackingAreas.allSatisfy { !$0.options.contains(.enabledDuringMouseDrag) })
            list.clicked.hovers = []
            try await list.mouse(.leftMouseDown, Self.onRow, 90)
            for y in [100, 140, 200, 270] as [CGFloat] { try await list.mouse(.leftMouseDragged, Self.onRow, y, held: 2) }
            #expect(list.clicked.hovers.allSatisfy { $0.hasSuffix(" 2") }, "\(list.clicked.hovers)")
            try await list.mouse(.leftMouseUp, Self.onRow, 270)
            try await list.hover(330, until: 8)
        }

        @Test func aFieldTakesTheClickAndTheText() async throws {
            let focusLock = try await KeyboardFocusLock.acquire()
            defer { focusLock.release() }
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            var editor: NSTextView? { list.window.firstResponder as? NSTextView }
            #expect(editor == nil)
            try await list.click(Self.onField, distance: 3)
            try await list.wait("the field has the keyboard") { editor != nil }
            let first = try #require(editor)
            #expect(first.string == "abc")
            first.selectAll(nil)
            first.insertText("new", replacementRange: first.selectedRange())
            try await list.wait("the text is told") { list.clicked.text == "new" }
            // The field still has the keyboard after a drag.
            let field = first.delegate as? NSView
            try await list.dragAndDrop(Self.onRow, held: 2)
            try await list.wait("the app is told of a move") { list.clicked.moves == 1 }
            #expect(field != nil && editor?.delegate as? NSView === field)
        }

        @Test(arguments: [1, 2]) func aDoubleClickReachesTheRow(requiredClickCount: Int) async throws {
            let list = MouseDrivenClickList(requiredClickCount: requiredClickCount)
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            for number in [1, 2] {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { list.window.sendEvent(try list.event(type, Self.onRow, 90, clicks: number)) }
            }
            try await list.wait("the row counts") { list.clicked.rows == 2 / requiredClickCount }
            try await list.waitUntilStill()
            #expect(list.clicked.rows == 2 / requiredClickCount && list.isDragCleared && list.clicked.moves == 0)
        }

        /// The menu AppKit would open. To open it here would wait for a click.
        @Test func aRightClickFindsTheMenuOfTheRow() async throws {
            let list = MouseDrivenClickList()
            defer { list.close() }
            try await list.waitUntilRowsAreReady()
            func menu(_ y: CGFloat) throws -> [String]? {
                let event = try list.event(.rightMouseDown, Self.onRow, y)
                var view = list.host.superview?.hitTest(event.locationInWindow)
                while let here = view {
                    if let menu = here.menu(for: event) { return menu.items.map(\.title) }
                    view = here.superview
                }
                return nil
            }
            #expect(try menu(90) == ["Menu of 2"] && menu(210) == ["Menu of 5"])
            // After a drag too, with the pulse still there.
            try await list.dragAndDrop(Self.onRow, held: 2)
            list.state.overlay?.startPulse(around: CGRect(x: 0, y: 70, width: 300, height: 40), in: nil)
            #expect(try menu(90) == ["Menu of 2"])
        }
    }
}
