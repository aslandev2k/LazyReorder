import AppKit

/// Clicks, a button, a text field, the menu and hover in rows that can be dragged.
extension CheckRun {
    func checkControls() async throws {
        let menus = MenuWatch()
        try await checkClicks(menus)
        try await checkMenus(menus)
        try await checkHover(menus)
    }

    private static let item = 2
    private static let name = DemoListWindow.rowGrabPoint(item)
    private static let button = CGPoint(x: DemoListWindow.size.width - 42, y: name.y)
    /// In the list, some rows further down.
    private static let far = CGPoint(x: name.x, y: 330)

    private func showControls() async throws -> DemoListWindow {
        let lists = DemoLists(firstList: DemoGroup.sample(items: 30, groups: 1, heights: .same), secondList: [])
        let list = try await show(lists, marked: Self.item, look: DemoLook(rows: .controls, hasSecondList: false, hasPulse: false))
        // Right of the button: only the background of a row is there.
        list.sampledX = DemoListWindow.size.width - 5
        try await RunApp.wait("the marked row is drawn", limit: 3) { list.takeSnapshot()?.marked.count == 1 }
        return list
    }

    // MARK: Clicks

    private func checkClicks(_ menus: MenuWatch) async throws {
        let list = try await showControls(), mouse = list.mouse, log = list.model.controls, item = Self.item
        func count(_ clicks: [Int: Int]) -> Int { clicks.values.reduce(0, +) }

        // The proof that a press there can drag at all, so that "nothing is dragged" says something.
        try await mouse.pressAndDrag(from: Self.name, to: Self.far)
        let (held, _) = try await list.snapshot(heldAt: Self.far)
        guard check("a press on the name drags the item", DemoListWindow.isPicture(held, at: Self.far), seen: words(held), wanted: "the picture at \(Self.far.y)")
        else { return await mouse.abort() }
        try await mouse.continueDrag(to: Self.name)
        _ = try await mouse.release(at: Self.name)
        try await checkOnlyOwnRowIsSeen("back on its own place nothing is left of it", list, menus)
        check("and that is no click", count(log.rowClicks) == 0, seen: "\(count(log.rowClicks))", wanted: "0")

        for (what, point, clicks) in [("the row", Self.name, \ControlLog.rowClicks), ("the button", Self.button, \.buttonClicks)] {
            for (number, distance) in [0, 3].enumerated() {
                let click = distance == 0 ? "a click on \(what)" : "a click on \(what) that moves \(distance) points"
                let end = CGPoint(x: point.x, y: point.y + CGFloat(distance))
                try mouse.put(.leftMouseDown, at: point)
                if distance > 0 {
                    try mouse.put(.leftMouseDragged, at: end)
                    try await checkOnlyOwnRowIsSeen("\(click) holds nothing", list, menus)
                }
                try mouse.put(.leftMouseUp, at: end)
                try await check("\(click) counts", within: 2, wanted: "\(number + 1)", { log[keyPath: clicks][item] == number + 1 }, seen: { "\(log[keyPath: clicks])" })
            }
        }
        check("the button takes its clicks from the row", count(log.rowClicks) == 2, seen: "\(count(log.rowClicks)) clicks on the row", wanted: "2")

        for number in 1...2 { try mouse.click(at: Self.name, number: number) }
        try await check("a double click counts as two", within: 2, wanted: "4", { log.rowClicks[item] == 4 }, seen: { "\(log.rowClicks)" })
        try await checkOnlyOwnRowIsSeen("after the clicks nothing is held", list, menus)

        try await checkField(list, menus)

        let before = count(log.buttonClicks), rows = count(log.rowClicks)
        for (what, start) in [("the button", Self.button), ("the text field", try field(in: list).point)] {
            try await mouse.pressAndDrag(from: start, to: Self.far)
            try await checkOnlyOwnRowIsSeen("a press on \(what) drags nothing", list, menus)
            _ = try await mouse.release(at: Self.far)
            try await checkOnlyOwnRowIsSeen("let go over another row it moves nothing", list, menus)
        }
        check("and neither is a click", count(log.buttonClicks) == before && count(log.rowClicks) == rows, seen: "\(count(log.buttonClicks)) and \(count(log.rowClicks))", wanted: "\(before) and \(rows)")

        try await checkButtonThatEnds(list, menus)

        // The same way beside the button: it could have moved.
        try await mouse.pressAndDrag(from: Self.name, to: Self.far)
        _ = try await list.snapshot(heldAt: Self.far)
        _ = try await mouse.release(at: Self.far)
        try await check("the same way from the name moves the item", within: 2, wanted: "1 move", { list.model.movesSinceReset.count == 1 }, seen: { "\(list.model.movesSinceReset.count)" })

        // Both events wait in the queue together. A list of its own: the items have moved in the one above.
        let quick = try await showControls()
        try quick.mouse.put(.leftMouseDown, at: Self.name)
        try quick.mouse.put(.leftMouseDragged, at: Self.far)
        try quick.mouse.put(.leftMouseUp, at: Self.far)
        try await check("one long movement from the name moves the item", within: 2, wanted: "1 move", { quick.model.movesSinceReset.count == 1 }, seen: { "\(quick.model.movesSinceReset.count)" })
    }

    /// SwiftUI gives the rest of a press to the list when the button that has it is taken away.
    private func checkButtonThatEnds(_ list: DemoListWindow, _ menus: MenuWatch) async throws {
        let mouse = list.mouse, log = list.model.controls

        // Straight down: the picture is held where it was taken, so it stays in the column that is read.
        let near = CGPoint(x: Self.button.x, y: Self.button.y + 6), below = CGPoint(x: Self.button.x, y: Self.far.y)

        // The proof that the list gets the press then: from a few points on it holds the item.
        try await mouse.pressAndDrag(from: Self.button, to: near)
        log.itemWithoutButton = Self.item
        try await mouse.continueDrag(to: below)
        let (held, _) = try await list.snapshot(heldAt: below)
        check("a button taken away under a pointer near its press gives the list the drag", DemoListWindow.isPicture(held, at: below), seen: words(held), wanted: "the picture at \(below.y)")
        try await mouse.continueDrag(to: Self.name)
        _ = try await mouse.release(at: Self.name)
        try await checkOnlyOwnRowIsSeen("back on its own place nothing is left of that", list, menus)

        log.itemWithoutButton = nil
        // Time for the button to be there again.
        try await list.waitUntilEventsAreHandled()
        try await Task.sleep(for: .milliseconds(100))
        let clicks = log.buttonClicks
        try await mouse.pressAndDrag(from: Self.button, to: below)
        log.itemWithoutButton = Self.item
        try await checkOnlyOwnRowIsSeen("a button taken away under a pointer far off holds nothing", list, menus)
        try await mouse.continueDrag(to: CGPoint(x: below.x, y: below.y + 80))
        try await checkOnlyOwnRowIsSeen("nor does the next movement", list, menus)
        _ = try await mouse.release(at: below)
        try await checkOnlyOwnRowIsSeen("and let go it moves nothing", list, menus)
        check("and it is no click", log.buttonClicks == clicks, seen: "\(log.buttonClicks)", wanted: "\(clicks)")
        log.itemWithoutButton = nil
    }

    private func field(in list: DemoListWindow) throws -> (view: NSTextField, point: CGPoint) {
        func all(_ view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(all) }
        for field in all(list.view) {
            let place = field.convert(field.bounds, to: list.view)
            let y = list.view.isFlipped ? place.midY : list.view.bounds.height - place.midY
            if abs(y - Self.name.y) < 10 { return (field, CGPoint(x: place.midX, y: Self.name.y)) }
        }
        throw RunFailure("no text field in the row")
    }

    private func checkField(_ list: DemoListWindow, _ menus: MenuWatch) async throws {
        let (field, point) = try field(in: list), log = list.model.controls
        func hasFocus() -> Bool { (list.window.firstResponder as? NSTextView)?.delegate === field }
        check("the text field has no focus yet", !hasFocus(), seen: "\(hasFocus())", wanted: "false")
        try list.mouse.click(at: point)
        guard try await check("a click gives the text field the focus", within: 2, wanted: "the focus", hasFocus, seen: { hasFocus() ? "the focus" : "none" }) else { return }
        // Digits: no input method of the user makes something else of them.
        for (key, code) in [("2", 19), ("5", 23)] as [(String, UInt16)] { try list.type(key, code: code) }
        try await check("the text field takes the text", within: 2, wanted: "25", { log.texts[Self.item] == "25" }, seen: { log.texts[Self.item] ?? "none" })
        try await checkOnlyOwnRowIsSeen("and nothing is held", list, menus)
    }

    // MARK: Menus

    private func checkMenus(_ menus: MenuWatch) async throws {
        let list = try await showControls(), mouse = list.mouse, log = list.model.controls
        for (name, down, up, flags) in [
            ("a right click", .rightMouseDown, .rightMouseUp, []), ("a Control-click", .leftMouseDown, .leftMouseUp, .control),
        ] as [(String, NSEvent.EventType, NSEvent.EventType, NSEvent.ModifierFlags)] {
            let before = menus.opened.count
            try mouse.put(down, at: Self.name, flags: flags)
            try await check("\(name) opens the menu of the row", within: 3, wanted: "one menu of Item \(Self.item), closed again", {
                menus.opened.count == before + 1 && menus.opened[before].contains { $0.contains("Item \(Self.item) ") } && !menus.isOpen
            }, seen: { "\(menus.opened.dropFirst(before)), \(menus.isOpen ? "open" : "closed")" })
            try await RunApp.wait("the menu is closed", limit: 3) { !menus.isOpen }
            try mouse.put(up, at: Self.name, flags: flags)
            try await checkOnlyOwnRowIsSeen("\(name) holds nothing", list, menus, opened: before + 1)
            check("\(name) is no click", log.rowClicks.isEmpty, seen: "\(log.rowClicks)", wanted: "none")
        }

        let before = menus.opened.count
        try await mouse.pressAndDrag(from: Self.name, to: Self.far)
        let (held, _) = try await list.snapshot(heldAt: Self.far)
        guard check("an item is held", DemoListWindow.isPicture(held, at: Self.far), seen: words(held), wanted: "the picture at \(Self.far.y)") else { return await mouse.abort() }
        try mouse.put(.rightMouseDown, at: Self.far)
        try mouse.put(.rightMouseUp, at: Self.far)
        try await list.waitUntilEventsAreHandled()
        let snapshot = try await list.snapshotAfterNextTurn()
        check(
            "the right button changes nothing then", DemoListWindow.isPicture(snapshot, at: Self.far) && snapshot.line == held.line && snapshot.dimmed == held.dimmed && menus.opened.count == before,
            seen: "\(words(snapshot)), \(menus.opened.count - before) menus", wanted: "\(words(held)), 0 menus"
        )
        let next = CGPoint(x: Self.far.x, y: Self.far.y + 80)
        try await mouse.continueDrag(to: next)
        let (moved, _) = try await list.snapshot(heldAt: next)
        check("the item still follows the pointer", DemoListWindow.isPicture(moved, at: next) && list.isLineRight(moved, pointer: next), seen: words(moved), wanted: "the picture at \(next.y)")
        _ = try await mouse.release(at: next)
        try await check("and lands", within: 2, wanted: "1 move", { list.model.movesSinceReset.count == 1 }, seen: { "\(list.model.movesSinceReset.count)" })
        try mouse.put(.rightMouseDown, at: DemoListWindow.rowGrabPoint(0))
        try await check("after it a right click opens the menu again", within: 3, wanted: "one menu, closed again", { menus.opened.count == before + 1 && !menus.isOpen }, seen: { "\(menus.opened.count - before)" })
        try await RunApp.wait("the menu is closed", limit: 3) { !menus.isOpen }
        try mouse.put(.rightMouseUp, at: DemoListWindow.rowGrabPoint(0))
        try await list.waitUntilEventsAreHandled()
    }

    // MARK: Hover

    func checkHover(_ menus: MenuWatch) async throws {
        let list = try await showControls(), mouse = list.mouse, log = list.model.controls
        // The user's own pointer over the window can only be told of here.
        func hovered() -> String { "\(log.hovered.sorted())" + (mouse.isPointerInView ? ", the real pointer is over the window" : "") }

        try list.enter(at: DemoListWindow.rowGrabPoint(1))
        for row in [1, 4, 6, Self.item] {
            try hover(list, DemoListWindow.rowGrabPoint(row))
            guard try await checkHoverIsTold("the pointer over Item \(row) is told", within: 2, wanted: "[\(row)]", { log.hovered == [row] }, seen: hovered) else { return }
        }
        log.hoverChanges = []
        let wasHidden = isPointerHidden()
        try await mouse.pressAndDrag(from: Self.name, to: Self.far)
        for point in [DemoListWindow.rowGrabPoint(12), DemoListWindow.rowGrabPoint(4), Self.far] { try await mouse.continueDrag(to: point) }
        let (held, _) = try await list.snapshot(heldAt: Self.far)
        check("an item is held over other rows", DemoListWindow.isPicture(held, at: Self.far), seen: words(held), wanted: "the picture at \(Self.far.y)")
        let others = log.hoverChanges.filter { $0 != Self.item }
        // With the pointer hidden no row would be told of, whatever the list did.
        if others.isEmpty, wasHidden || isPointerHidden() {
            notChecked("no other row changes meanwhile")
        } else {
            check("no other row changes meanwhile", others.isEmpty, seen: others.isEmpty ? "none" : "\(others), now \(hovered())", wanted: "none")
        }
        _ = try await mouse.release(at: Self.far)
        try await RunApp.wait("the item lands", limit: 2) { list.model.movesSinceReset.count == 1 }
        // Below the place of the drop each row is where it was.
        for row in [12, 13] {
            try hover(list, DemoListWindow.rowGrabPoint(row))
            try await checkHoverIsTold("after the drop the pointer over Item \(row) is told", within: 2, wanted: "[\(row)]", { log.hovered == [row] }, seen: hovered)
        }
        try await checkNothingLeftAfterDrop(list)
    }

    // MARK: What is seen

    /// Nothing is held: the item's own row alone is seen, and no move was told. All events before it are handled first.
    private func checkOnlyOwnRowIsSeen(_ name: String, _ list: DemoListWindow, _ menus: MenuWatch, opened: Int = 0) async throws {
        try await list.waitUntilEventsAreHandled()
        // An item that is held is shown at once, its line a frame later.
        try await Task.sleep(for: .milliseconds(60))
        let snapshot = try await list.snapshotAfterNextTurn(), top = Int(Self.name.y) - 20
        let isCalm = snapshot.marked == [PixelRange(top: top, bottom: top + 39)] && snapshot.dimmed.isEmpty && snapshot.line == nil && list.model.movesSinceReset.isEmpty && menus.opened.count == opened
        check(name, isCalm, seen: "\(words(snapshot)), \(list.model.movesSinceReset.count) moves, \(menus.opened.count) menus", wanted: "the row from \(top) to \(top + 39) alone, 0 moves, \(opened) menus")
    }

    private func checkNothingLeftAfterDrop(_ list: DemoListWindow) async throws {
        let snapshot = try await list.snapshotAfterNextTurn()
        check("nothing is left of the drag", snapshot.marked.count == 1 && snapshot.dimmed.isEmpty && snapshot.line == nil && list.model.movesSinceReset.count == 1, seen: words(snapshot), wanted: "one row, no line")
    }

    private func words(_ snapshot: DemoListWindow.WindowSnapshot) -> String {
        "marked \(snapshot.marked.map { "\($0.top) to \($0.bottom)" }), dimmed \(snapshot.dimmed.count), line \(snapshot.line.map { "\($0)" } ?? "none")"
    }
}

/// Notes each menu that opens in the app, and closes it at once: one that stays open keeps every other event.
final class MenuWatch {
    /// The titles in each of them.
    private(set) var opened: [[String]] = []
    private var open: NSMenu?
    private var closing: Timer?
    private var notices: [any NSObjectProtocol] = []
    var isOpen: Bool { open != nil }

    init() {
        let center = NotificationCenter.default
        notices.append(center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { [weak self] notice in
            nonisolated(unsafe) let menu = notice.object as? NSMenu
            MainActor.assumeIsolated { if let menu { self?.began(menu) } }
        })
        notices.append(center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.ended() }
        })
    }

    isolated deinit {
        closing?.invalidate()
        notices.forEach(NotificationCenter.default.removeObserver)
    }

    private func began(_ menu: NSMenu) {
        opened.append(menu.items.map(\.title))
        open = menu
        closing?.invalidate()
        // It can't be closed before it is there. Also while a menu has the main thread.
        let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.open?.cancelTrackingWithoutAnimation() } }
        RunLoop.main.add(timer, forMode: .common)
        closing = timer
    }

    private func ended() {
        closing?.invalidate()
        (open, closing) = (nil, nil)
    }
}

extension SimulatedMouse {
    /// Any event of the mouse, by the app's own queue.
    /// - Parameters:
    ///   - point: from the top left corner of the view.
    ///   - number: 2 for the second click of a double click.
    func put(_ type: NSEvent.EventType, at point: CGPoint, number: Int = 1, flags: NSEvent.ModifierFlags = []) throws {
        guard let window = view.window else { throw RunFailure("the window is gone") }
        let place = view.convert(view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y), to: nil)
        let isUp = type == .leftMouseUp || type == .rightMouseUp
        guard var event = NSEvent.mouseEvent(
            with: type, location: place, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: number, pressure: isUp ? 0 : 1
        ) else { throw RunFailure("no mouse event could be made") }
        if [.rightMouseDown, .rightMouseDragged, .rightMouseUp].contains(type) {
            // Made this way it says that it is of the left button, and SwiftUI looks at that.
            guard let system = event.cgEvent else { throw RunFailure("no mouse event could be made") }
            system.setIntegerValueField(.mouseEventButtonNumber, value: Int64(CGMouseButton.right.rawValue))
            guard let right = NSEvent(cgEvent: system) else { throw RunFailure("no mouse event could be made") }
            event = right
        }
        post(event)
    }

    func click(at point: CGPoint, number: Int = 1) throws {
        try put(.leftMouseDown, at: point, number: number)
        try put(.leftMouseUp, at: point, number: number)
    }
}

extension DemoListWindow {
    /// Waits until the app has handled every event that was put in its queue before.
    func waitUntilEventsAreHandled() async throws {
        let number = Int.random(in: 1...Int(Int32.max))
        var isHandled = false
        let watch = NSEvent.addLocalMonitorForEvents(matching: .applicationDefined) { event in
            guard event.data1 == number else { return event }
            isHandled = true
            return nil
        }
        defer { if let watch { NSEvent.removeMonitor(watch) } }
        guard let event = NSEvent.otherEvent(
            with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, subtype: 0, data1: number, data2: 0
        ) else { throw RunFailure("no event could be made") }
        NSApp.postEvent(event, atStart: false)
        try await RunApp.wait("the events are handled", limit: 3) { isHandled }
    }

    /// Presses a key, for whatever has the keyboard in the window.
    func type(_ key: String, code: UInt16) throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code
            ) else { throw RunFailure("no key event could be made") }
            NSApp.postEvent(event, atStart: false)
        }
    }

    /// The pointer comes into the window. AppKit tells the view of it by its tracking area, so the real pointer need not move.
    func enter(at point: CGPoint) throws {
        guard let area = view.trackingAreas.first(where: { $0.options.contains(.mouseEnteredAndExited) }), let event = NSEvent.enterExitEvent(
            with: .mouseEntered, location: inWindow(point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, trackingNumber: Int(bitPattern: Unmanaged.passUnretained(area).toOpaque()), userData: nil
        ) else { throw RunFailure("the view does not follow the pointer") }
        view.mouseEntered(with: event)
    }

    /// The pointer moves in the window, with no button down.
    func hover(at point: CGPoint) throws {
        guard let event = NSEvent.mouseEvent(
            with: .mouseMoved, location: inWindow(point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0
        ) else { throw RunFailure("no mouse event could be made") }
        view.mouseMoved(with: event)
    }

    private func inWindow(_ point: CGPoint) -> CGPoint {
        view.convert(view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y), to: nil)
    }
}
