import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

/// What a run with `--check` is built on. The run itself needs a window on the screen.
struct CheckRulesTests {
    @Test func readsTheNameOfACheck() throws {
        #expect(try Options.parse(["--check", "edges"]) == .check(.edges))
        #expect(try Options.parse(["--check", "groups"]) == .check(.groups))
        #expect(try Options.parse(["--check", "lists"]) == .check(.lists))
        #expect(try Options.parse(["--check", "controls"]) == .check(.controls))
        #expect(try Options.parse(["--check", "cancel"]) == .check(.cancel) && CheckName.cancel.limit <= 60)
        #expect(try Options.parse(["--check", "locks"]) == .check(.locks))
        #expect(try Options.parse(["--check", "heights"]) == .check(.heights))
        #expect(Options.helpText.contains("--check NAME") && CheckName.allCases.allSatisfy { Options.helpText.contains($0.rawValue) && $0.limit <= 120 })
    }

    @Test(arguments: [["--check"], ["--check", "nothing"], ["--check", "edges", "more"]]) func refusesTheRest(arguments: [String]) {
        #expect(throws: Options.Wrong.self) { try Options.parse(arguments) }
    }

    /// A heading of 36, then rows of 40.
    @Test(arguments: [(0, 0, 0), (55, 0, 0), (57, 0, 1), (97, 0, 2), (57, 400, 11), (636, 1_796, 60), (4, 0, 0)] as [(CGFloat, CGFloat, Int)])
    func thePlaceFollowsFromTheHeights(y: CGFloat, place: CGFloat, rows: Int) {
        #expect(CheckList.rowsAbove(y, place: place, count: 60) == rows)
    }

    @Test func theLineIsInTheList() {
        #expect(CheckList.line(below: 2, place: 0) == 116 && CheckList.line(below: 2, place: 100) == 16)
        #expect(CheckList.line(below: 2, place: 200) == 1 && CheckList.line(below: 60, place: 1_796) == 639)
    }

    /// Held in the middle, at 330 it is seen from 310 to 349. A line cuts it in two, or hides points at one end.
    @Test func thePictureTellsWhereThePointerIs() {
        func isAt(_ y: CGFloat, _ marked: [(Int, Int)], dimmed: [(Int, Int)] = [], grip: CGFloat = 20, line: CGFloat? = nil) -> Bool {
            func ranges(_ all: [(Int, Int)]) -> [PixelRange] { all.map { PixelRange(top: $0.0, bottom: $0.1) } }
            return CheckList.isPicture(CheckList.Look(place: 0, line: line, marked: ranges(marked), dimmed: ranges(dimmed), builtRows: 0), at: CGPoint(x: 40, y: y), grip: grip)
        }
        #expect(isAt(330, [(310, 349)]) && isAt(330, [(310, 314), (317, 349)]) && isAt(330, [(313, 349)], line: 311.5) && isAt(330, [(310, 346)], line: 348.5))
        // The point before it, 4 away.
        #expect(!isAt(330, [(314, 353)]) && !isAt(330, [(306, 345)]) && !isAt(330, [(309, 345)]) && !isAt(330, []))
        // Cut off by the window, and beside its own row.
        #expect(isAt(636, [(616, 637)], line: 639) && isAt(4, [(0, 23), (236, 275)], dimmed: [(236, 275)]) && !isAt(4, [(0, 23), (236, 275)]))
        #expect(isAt(4, [(0, 6), (10, 38)], grip: 5) && !isAt(4, [(0, 6), (10, 38)]))
    }

    @Test func aWrongThingFailsAndSaysWhatWasWanted() async throws {
        let run = CheckRun(isOffScreen: true)
        #expect(run.check("one", true, seen: "1", wanted: "1") && !run.check("two", false, seen: "3", wanted: "2"))
        let isTold = try await run.check("three", within: 0.02, wanted: "4", { false }, seen: { "5" })
        #expect(!isTold && run.lines == ["PASS one: 1", "FAIL two: wanted 2, seen 3", "FAIL three: wanted 4 within 0.02 s, seen 5"])
    }

    /// Beside the screen the system is not asked: the test says it.
    @Test func aWrongThingNamesTheAppThatWasInFront() {
        let run = CheckRun(isOffScreen: true), why = ". Since the last check another app was in front, which may be why: "
        run.cameToFront("Mail")
        run.check("one", true, seen: "1", wanted: "1")
        // Mail still is, and Notes was for a moment.
        run.cameToFront("Notes")
        run.cameToFront(nil)
        run.check("two", false, seen: "1", wanted: "2")
        run.check("three", false, seen: "1", wanted: "2")
        #expect(run.lines == ["PASS one: 1", "FAIL two: wanted 2, seen 1\(why)Mail, Notes", "FAIL three: wanted 2, seen 1"])
    }
}

extension MainThreadTests {
    /// The reading of a window, in one beside every screen. There a list does not scroll by itself, so each place is set.
    @Suite(.serialized) struct CheckListTests {
        @Test func readsTheLineThePictureAndTheRow() async throws {
            let model = DemoModel(lists: DemoLists(long: DemoGroup.sample(items: 60, groups: 1, heights: .same), short: []), way: .library, markedItem: 5, look: DemoLook(hasSecondList: false, hasPulse: false))
            model.showsScrollers = false
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: CheckList.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: CheckList.content(model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            let list = CheckList(model: model, window: window, view: view)
            defer { list.close() }
            try await RunApp.wait("the rows are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= 16 }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: CheckList.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                view.layoutSubtreeIfNeeded()
            }
            func look(sourceLocation: SourceLocation = #_sourceLocation, until isTrue: (CheckList.Look) -> Bool) async throws -> CheckList.Look {
                var look = try await list.look()
                for _ in 0..<100 where !isTrue(look) {
                    try await Task.sleep(for: .milliseconds(10))
                    look = try await list.look()
                }
                #expect(isTrue(look), "waited 1 s in vain for what is looked for, at last \(look)", sourceLocation: sourceLocation)
                return look
            }
            // Nothing held: the row alone.
            #expect(CheckList.row(5).y == 256)
            let calm = try await look { $0.marked.count == 1 }
            #expect(calm.place == 0 && calm.line == nil && calm.marked == [PixelRange(top: 236, bottom: 275)] && calm.dimmed.isEmpty)
            #expect((16...40).contains(calm.builtRows))
            // SwiftUI guesses the heights of what is not built yet, and not the same in the first list of a process
            // and in a later one. So all of it is shown once, down and up again.
            let whole = try #require(list.scroller)
            for y in Array(stride(from: 0.0, through: 1_796, by: 200)) + [1_796, 0] {
                whole.contentView.scroll(to: CGPoint(x: 0, y: y))
                whole.reflectScrolledClipView(whole.contentView)
                view.layoutSubtreeIfNeeded()
                _ = try await list.look()
            }
            #expect(abs(list.end - 1_796) < 1 && list.place == 0, "\(list.end)")

            for (type, y) in [(.leftMouseDown, 256), (.leftMouseDragged, 300), (.leftMouseDragged, 400), (.leftMouseDragged, 410)] as [(NSEvent.EventType, CGFloat)] { try await mouse(type, y) }
            let point = CGPoint(x: 40, y: 410)
            let held = try await look { $0.line != nil && !$0.dimmed.isEmpty }
            #expect(list.isLineRight(held, pointer: point) && !list.isLineRight(held, pointer: CGPoint(x: 40, y: 450)), "\(held)")
            // The picture is held in its middle, 390 to 429, with the line at 396 over it.
            #expect(held.line == 396 && held.dimmed == [PixelRange(top: 236, bottom: 275)] && held.marked.map(\.top) == [236, 390, 397] && held.marked.last?.bottom == 429, "\(held)")

            // Scrolled under a pointer that stands still.
            let scroller = try #require(list.scroller)
            scroller.contentView.scroll(to: CGPoint(x: 0, y: 1_010))
            scroller.reflectScrolledClipView(scroller.contentView)
            let away = try await look { $0.place == 1_010 && $0.dimmed.isEmpty && list.isLineRight($0, pointer: point) }
            #expect(list.isLineRight(away, pointer: point) && away.dimmed.isEmpty && away.marked.first?.top == 390, "\(away)")

            try await mouse(.leftMouseUp, 410)
            try await RunApp.wait("the item lands", limit: 2) { model.calls.count == 1 }
            #expect(list.recentPlaces.last == 1_010)
            try await RunApp.wait("the first frame is read", limit: 2) { list.landing != nil }
            #expect(list.landing?.line == nil && list.landing?.marked.count == 1 && list.landing?.marked.first?.height == 40, "\(list.landing as Any)")
            #expect(model.calls[0].before == CheckList.rowsAbove(410, place: 1_010, count: 60))
            let over = try await look { $0.line == nil }
            #expect(over.line == nil && over.dimmed.isEmpty)
            // To stand still is to do so for a time: nothing tells that nothing moves. That it could, the looks above show.
            let isStill = try await list.isStill(for: 0.05)
            #expect(isStill)
        }

        /// The run puts each movement in the queue of the app, where it waits. Here it waits in a task.
        @Test func aLookWaitsUntilTheMovementIsHandled() async throws {
            let model = DemoModel(lists: DemoLists(long: DemoGroup.sample(items: 60, groups: 1, heights: .same), short: []), way: .library, markedItem: 5, look: DemoLook(hasSecondList: false, hasPulse: false))
            model.showsScrollers = false
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: CheckList.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: CheckList.content(model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            let list = CheckList(model: model, window: window, view: view)
            defer { list.close() }
            try await RunApp.wait("the rows are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= 16 }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: CheckList.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                view.layoutSubtreeIfNeeded()
            }
            try await RunApp.wait("the row is drawn", limit: 2) { list.read()?.marked.count == 1 }
            // Over the middle of a row with the last of its movements: at 418 the line is below it, at 414 above.
            let before = CGPoint(x: 40, y: 418), point = CGPoint(x: 40, y: 414)
            for (type, y) in [(.leftMouseDown, 256), (.leftMouseDragged, 300), (.leftMouseDragged, 400), (.leftMouseDragged, before.y)] as [(NSEvent.EventType, CGFloat)] { try mouse(type, y) }
            let (first, _) = try await list.look(heldAt: before)
            #expect(CheckList.isPicture(first, at: before) && list.isLineRight(first, pointer: before) && first.line == 436, "\(first)")

            // The movement to 414 is not handled yet: this is what one look sees, and it is told apart by the picture.
            let (early, looks) = try await list.look(heldAt: point, limit: 0)
            #expect(early.line == 436 && !CheckList.isPicture(early, at: point) && !list.isLineRight(early, pointer: point) && looks == 2, "\(early)")
            // Later than the look starts: it is the look that has to wait for it.
            let later = Task { try await Task.sleep(for: .milliseconds(20)); try mouse(.leftMouseDragged, point.y) }
            let (look, _) = try await list.look(heldAt: point)
            try await later.value
            #expect(look.line == 396 && CheckList.isPicture(look, at: point) && list.isLineRight(look, pointer: point), "\(look)")
            try mouse(.leftMouseUp, -50)
        }
    }
}
