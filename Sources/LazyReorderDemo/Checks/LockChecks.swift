import AppKit

/// Locked items, a handle, and dragging turned off, in the cases of the window.
///
/// Where nothing must happen, the same movement is made right after it where it must.
extension CheckRun {
    func checkLocks() async throws {
        try await checkLockedItem()
        try await checkClickOnLocked()
        try await checkHandle()
        try await checkTurnedOff()
    }

    /// Over the middle of a handle, and beside one in the same row.
    private static let handle: CGFloat = DemoListWindow.size.width - 24, besideHandle: CGFloat = DemoListWindow.size.width - 50
    /// On the button of a row.
    private static let button: CGFloat = DemoListWindow.size.width - 40

    /// - Parameter rows: how they look, if not as in the case.
    private func show(_ id: String, marked: Int, rows: DemoLook.Rows? = nil) async throws -> DemoListWindow {
        guard let demoCase = DemoCase.all.first(where: { $0.id == id }) else { throw RunFailure("there is no case \(id)") }
        var look = demoCase.look
        look.hasPulse = false
        look.rows = rows ?? look.rows
        let list = try await show(demoCase.lists, marked: marked, look: look)
        try await RunApp.wait("item \(marked) is seen", limit: 3) { list.takeSnapshot()?.marked == [Self.rowRange(at: marked)] }
        return list
    }

    private func checkLockedItem() async throws {
        let list = try await show("locked", marked: 2), order = list.model.firstList[0].items.map(\.id)
        try await checkNothingIsHeld("a locked item", list, item: 2, x: 40)
        // Item 1, to the lower half of the locked one.
        list.model.markedItem = 1
        try await RunApp.wait("item 1 is marked", limit: 2) { list.takeSnapshot()?.marked == [Self.rowRange(at: 1)] }
        let end = CGPoint(x: 40, y: DemoListWindow.rowGrabPoint(2).y + 12)
        try await checkIsHeld("the item above it", list, from: DemoListWindow.rowGrabPoint(1), to: end)
        try await checkDrop("it is dropped past the locked one", list, item: 1, before: 3, at: end, order: [0, 2, 1] + order.dropFirst(3), seenAt: 2)
    }

    private func checkClickOnLocked() async throws {
        let list = try await show("locked", marked: 2, rows: .controls)
        try await checkClicks("on a locked item", list, item: 2)
        check("the clicks moved nothing", list.model.movesSinceReset.isEmpty, seen: "\(list.model.movesSinceReset.count) moves", wanted: "none")
    }

    private func checkHandle() async throws {
        let list = try await show("handle", marked: 3), order = list.model.firstList[0].items.map(\.id)
        try await checkNothingIsHeld("an item with a handle, taken by its text,", list, item: 3, x: 40)
        try await checkNothingIsHeld("the same, taken beside the handle,", list, item: 3, x: Self.besideHandle)
        let end = CGPoint(x: Self.handle, y: DemoListWindow.rowGrabPoint(5).y + 12)
        try await checkIsHeld("the same, taken by the handle,", list, from: CGPoint(x: Self.handle, y: DemoListWindow.rowGrabPoint(3).y), to: end)
        try await checkDrop("by its handle it is dropped", list, item: 3, before: 6, at: end, order: [0, 1, 2, 4, 5, 3] + order.dropFirst(6), seenAt: 5)
    }

    private func checkTurnedOff() async throws {
        let list = try await show("dragging-off", marked: 3), order = list.model.firstList[0].items.map(\.id)
        try await checkNothingIsHeld("with dragging off an item", list, item: 3, x: 40)
        try await checkClicks("with dragging off", list, item: 3)

        list.model.look.isDraggingEnabled = true
        // The next picture of the window: the list has heard of it by then.
        _ = try await list.snapshotAfterNextTurn()
        let end = CGPoint(x: 40, y: DemoListWindow.rowGrabPoint(5).y + 12)
        try await checkIsHeld("turned on again, the first drag", list, from: DemoListWindow.rowGrabPoint(3), to: end)
        try await checkDrop("it is dropped", list, item: 3, before: 6, at: end, order: [0, 1, 2, 4, 5, 3] + order.dropFirst(6), seenAt: 5)

        // Turned off while the list scrolls by itself. The item stands sixth now.
        list.model.movesSinceReset = []
        let nearBottomEdge = CGPoint(x: 40, y: DemoListWindow.size.height - 4)
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        try await list.mouse.pressAndDrag(from: DemoListWindow.rowGrabPoint(5), to: nearBottomEdge)
        guard try await check("held at the lower edge the list scrolls", within: 5, wanted: "past 30", { scrollOffset() > 30 }, seen: { "at \(scrollOffset()) of \(list.maxScrollOffset)" })
        else { return await list.mouse.abort() }
        list.model.look.isDraggingEnabled = false
        // Its own row may still be seen, far above the pointer.
        try await check("turned off, the picture and the line are gone", within: 2, wanted: "neither", {
            list.takeSnapshot().map { $0.line == nil && $0.dimmed.isEmpty && $0.marked.allSatisfy { $0.bottom < Int(nearBottomEdge.y) - 60 } } ?? false
        }, seen: { Self.words(list.takeSnapshot()) })
        let there = scrollOffset(), isStill = try await list.isStill()
        check(
            "and the list stops at once", isStill && abs(scrollOffset() - there) < 0.6 && there < list.maxScrollOffset - 1,
            seen: "at \(scrollOffset()) of \(list.maxScrollOffset)", wanted: "still at \(there), before its end"
        )
        _ = try await dragAndWait(list, to: CGPoint(x: 40, y: 300))
        _ = try await list.mouse.release(at: CGPoint(x: 40, y: 300))
        try await checkClicks("after the release", list, item: list.model.firstList[0].items[0].id, at: 0, scrolledTo: 0)
        check("the app was told of no move", list.model.movesSinceReset.isEmpty, seen: "\(list.model.movesSinceReset.count) moves", wanted: "none")
    }

    // MARK: Steps

    private static func rowRange(at index: Int) -> PixelRange {
        let top = Int(DemoListWindow.rowGrabPoint(index).y) - 20
        return PixelRange(top: top, bottom: top + 39)
    }

    /// Drags on, and waits until the app has handled the last movement.
    /// - Parameter start: where the button goes down. `nil`: it is down.
    private func dragAndWait(_ list: DemoListWindow, from start: CGPoint? = nil, to end: CGPoint) async throws -> DemoListWindow.WindowSnapshot {
        final class Last { var place: CGPoint? }
        let last = Last()
        let watch = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDragged) { last.place = $0.locationInWindow; return $0 }
        defer { if let watch { NSEvent.removeMonitor(watch) } }
        if let start { try await list.mouse.pressAndDrag(from: start, to: end) } else { try await list.mouse.continueDrag(to: end) }
        let view = list.view, wanted = view.convert(view.isFlipped ? end : CGPoint(x: end.x, y: view.bounds.height - end.y), to: nil)
        try await RunApp.wait("the last movement is handled", limit: 2) { last.place.map { hypot($0.x - wanted.x, $0.y - wanted.y) < 0.5 } ?? false }
        return try await list.snapshotAfterNextTurn()
    }

    /// Four rows down and let go: the row is as before all the while, and the app hears nothing.
    private func checkNothingIsHeld(_ name: String, _ list: DemoListWindow, item: Int, x: CGFloat) async throws {
        let index = list.model.firstList[0].items.firstIndex { $0.id == item } ?? 0, start = CGPoint(x: x, y: DemoListWindow.rowGrabPoint(index).y)
        let end = CGPoint(x: x, y: start.y + 160), row = Self.rowRange(at: index)
        let half = try await dragAndWait(list, from: start, to: CGPoint(x: x, y: start.y + 60)), full = try await dragAndWait(list, to: end)
        let isCalm = [half, full].allSatisfy { $0.marked == [row] && $0.dimmed.isEmpty && $0.line == nil }
        check("\(name) is not held", isCalm, seen: "\(Self.words(half)), then \(Self.words(full))", wanted: "its row alone, from \(row.top) to \(row.bottom)")
        _ = try await list.mouse.release(at: end)
    }

    private func checkIsHeld(_ name: String, _ list: DemoListWindow, from start: CGPoint, to end: CGPoint) async throws {
        // What came before this told the app nothing: all of it is handled when the picture is seen.
        try await list.mouse.pressAndDrag(from: start, to: end)
        let (snapshot, count) = try await list.snapshot(heldAt: end)
        check(
            "\(name) is held", DemoListWindow.isPicture(snapshot, at: end) && list.isLineRight(snapshot, pointer: end),
            seen: "\(Self.words(snapshot)) in look \(count)", wanted: "the picture at \(end.y), and the line below the row there"
        )
        check("the app was told of nothing until then", list.model.movesSinceReset.isEmpty, seen: "\(list.model.movesSinceReset.count) moves", wanted: "none")
    }

    /// - Parameter index: which row it is afterwards.
    private func checkDrop(_ name: String, _ list: DemoListWindow, item: Int, before: Int, at point: CGPoint, order: [Int], seenAt index: Int) async throws {
        _ = try await list.mouse.release(at: point)
        guard try await check("\(name): the app is told once", within: 2, wanted: "1", { list.model.movesSinceReset.count == 1 }, seen: { "\(list.model.movesSinceReset.count)" }) else { return }
        let call = list.model.movesSinceReset[0], now = list.model.firstList[0].items.map(\.id)
        check(name, call.item == item && call.before == before && now == order, seen: "Item \(call.item) before Item \(call.before ?? -1)", wanted: "Item \(item) before Item \(before)")
        let snapshot = try await list.snapshotAfterNextTurn()
        check("\(name) and seen there", snapshot.marked == [Self.rowRange(at: index)] && snapshot.dimmed.isEmpty && snapshot.line == nil, seen: Self.words(snapshot), wanted: "its row alone, from \(Self.rowRange(at: index).top)")
    }

    /// A steady click and one that shakes by three points, on the button of a row.
    /// - Parameters:
    ///   - index: which row it is, if not the one of its number.
    ///   - scrollOffset: where the list is to be scrolled first.
    private func checkClicks(_ name: String, _ list: DemoListWindow, item: Int, at index: Int? = nil, scrolledTo scrollOffset: CGFloat? = nil) async throws {
        if let scrollOffset, let scrollView = list.scrollView {
            scrollView.contentView.scroll(to: CGPoint(x: 0, y: scrollOffset))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            _ = try await list.snapshotAfterNextTurn()
        }
        let log = list.model.controls
        log.buttonClicks = [:]
        let point = CGPoint(x: Self.button, y: DemoListWindow.rowGrabPoint(index ?? item).y)
        for (number, shake) in [0.0, 3].enumerated() {
            let end = CGPoint(x: point.x, y: point.y + shake)
            try await list.mouse.pressAndDrag(from: point, to: end)
            _ = try await list.mouse.release(at: end)
            try await check(
                "\(name) a click \(shake == 0 ? "" : "that shakes ")counts", within: 2, wanted: "\(number + 1) of Item \(item)",
                { log.buttonClicks == [item: number + 1] }, seen: { "\(log.buttonClicks)" }
            )
        }
    }

    private static func words(_ snapshot: DemoListWindow.WindowSnapshot?) -> String {
        guard let snapshot else { return "nothing" }
        let parts = snapshot.marked.map { "\($0.top) to \($0.bottom)\(snapshot.dimmed.contains($0) ? " dimmed" : "")" }
        return "the item at \(parts.isEmpty ? "no place" : parts.joined(separator: " and ")), \(snapshot.line.map { "the line at \($0)" } ?? "no line")"
    }
}
