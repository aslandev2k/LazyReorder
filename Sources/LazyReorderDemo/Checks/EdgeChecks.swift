import AppKit
import LazyReorder
import SwiftUI

/// Scrolling at the edges, and with the wheel, while an item is held.
extension CheckRun {
    func checkEdges() async throws {
        try await checkLongList()
        try await checkShortList()
        try await checkWheel()
        try await checkCutOffRows()
        try await checkMovedList()
        try await checkMargin()
        try await checkSplitView()
        try await checkSplitColumns()
    }

    private static let item = 5
    private static let x: CGFloat = 40
    private static let nearBottomEdge = CGPoint(x: x, y: DemoListWindow.size.height - 4), nearTopEdge = CGPoint(x: x, y: 4), middle = CGPoint(x: x, y: 330)
    /// How far the item's own row has to be scrolled until it is surely taken down.
    private static let farAway: CGFloat = 600

    private func rows(_ count: Int) -> DemoLists { DemoLists(firstList: DemoGroup.sample(items: count, groups: 1, heights: .same), secondList: []) }

    private func checkLongList() async throws {
        let list = try await show(rows(10_000), marked: Self.item), mouse = list.mouse
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        func at() -> String { "at \(scrollOffset())" }

        try await mouse.pressAndDrag(from: DemoListWindow.rowGrabPoint(Self.item), to: Self.nearBottomEdge)
        guard try await check("held at the lower edge the list scrolls down", within: 5, wanted: "past \(Self.farAway)", { scrollOffset() > Self.farAway }, seen: at)
        else { return await mouse.abort() }
        try await checkWhileItScrolls(list, at: Self.nearBottomEdge, down: true)

        // Back into the list, and out of it: it did scroll right before.
        for (name, point) in [("back in the list", Self.middle), ("below the window", CGPoint(x: Self.x, y: DemoListWindow.size.height + 30))] {
            try await mouse.continueDrag(to: Self.nearBottomEdge)
            let from = scrollOffset()
            guard try await check("it scrolls before the pointer goes \(name)", within: 3, wanted: "past \(from + 50)", { scrollOffset() > from + 50 }, seen: at) else { break }
            try await mouse.continueDrag(to: point)
            let isStill = try await list.isStill()
            check("with the pointer \(name) it stops", isStill, seen: at(), wanted: "a list that stands still")
        }
        try await mouse.continueDrag(to: Self.middle)
        try await checkLine("then the line is at the pointer", list, at: Self.middle)

        try await mouse.continueDrag(to: Self.nearBottomEdge)
        let from = scrollOffset()
        try await check("it scrolls again", within: 3, wanted: "past \(from + 50)", { scrollOffset() > from + 50 }, seen: at)
        try await dropWhileItScrolls(list, at: Self.nearBottomEdge, name: "a drop at the lower edge")

        // Up again with another item, the one under the pointer now. It is marked, so that it is seen when it lands.
        let there = scrollOffset(), order = list.model.firstList[0].items.map(\.id)
        list.model.movesSinceReset = []
        let height = DemoHeights.same.height(of: 0), contentY = Self.middle.y + there - DemoGroup.headingHeight
        list.model.markedItem = order[Int(contentY / height)]
        try await RunApp.wait("the item under the pointer is marked", limit: 2) { list.takeSnapshot()?.marked.count == 1 }
        try await mouse.pressAndDrag(from: Self.middle, to: Self.nearTopEdge)
        try await check("held at the upper edge the list scrolls up", within: 5, wanted: "above \(there - 400)", { scrollOffset() < there - 400 }, seen: at)
        try await dropWhileItScrolls(list, at: Self.nearTopEdge, grabOffsetY: contentY.truncatingRemainder(dividingBy: height), name: "a drop at the upper edge")
    }

    /// The pointer stands still, the list does not.
    private func checkWhileItScrolls(_ list: DemoListWindow, at point: CGPoint, down: Bool) async throws {
        var snapshots: [DemoListWindow.WindowSnapshot] = []
        for _ in 0..<12 {
            snapshots.append(try await list.snapshotAfterNextTurn())
            try await Task.sleep(for: .milliseconds(40))
        }
        let scrollOffsets = snapshots.map(\.scrollOffset), isMoving = zip(scrollOffsets, scrollOffsets.dropFirst()).allSatisfy { down ? $0 < $1 : $0 > $1 }
        check("it goes on under a pointer that stands still", isMoving, seen: "\(scrollOffsets)", wanted: "12 places, each further")
        let wrong = snapshots.first { !list.isLineRight($0, pointer: point) }
        check("the line is always where the item would land", wrong == nil, seen: wrong.map(line) ?? "12 of 12", wanted: wrong.map { line(for: $0, at: point, in: list) } ?? "")
        // Held in the middle of its height. What is below the window is not seen, and the line may lie over its upper edge.
        let top = Int(point.y) - 20
        let astray = snapshots.first { !DemoListWindow.isPicture($0, at: point) || !$0.dimmed.isEmpty }
        check("the picture stays at the pointer, with its own row out of sight", astray == nil, seen: astray.map { "\($0.marked)" } ?? "12 of 12", wanted: "from \(top) on")
        let built = snapshots.map(\.builtRows).max() ?? 0
        // 16 fill the window.
        check("only rows near the visible area are built", (10...40).contains(built), seen: "\(built) of \(list.model.lists.itemCount)", wanted: "10 to 40")
    }

    /// The line in the first snapshot that shows the picture at the pointer.
    @discardableResult private func checkLine(_ name: String, _ list: DemoListWindow, at point: CGPoint) async throws -> DemoListWindow.WindowSnapshot {
        let (snapshot, count) = try await list.snapshot(heldAt: point), isThere = DemoListWindow.isPicture(snapshot, at: point)
        check(
            name, isThere && list.isLineRight(snapshot, pointer: point), seen: "\(line(snapshot)), \(picture(snapshot)) in look \(count)",
            wanted: "\(line(for: snapshot, at: point, in: list)), the picture at \(point.y)"
        )
        return snapshot
    }

    private func checkShortList() async throws {
        let count = 60, list = try await show(rows(count), marked: Self.item), mouse = list.mouse
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        func at() -> String { "at \(scrollOffset()) of \(list.maxScrollOffset)" }
        let height = Int(DemoListWindow.size.height)

        try await mouse.pressAndDrag(from: DemoListWindow.rowGrabPoint(Self.item), to: Self.nearBottomEdge)
        guard try await check("the list scrolls to its very end", within: 15, wanted: "the end", { scrollOffset() > Self.farAway && abs(scrollOffset() - list.maxScrollOffset) < 0.6 }, seen: at)
        else { return await mouse.abort() }
        try await checkLine("there the line is below the last item", list, at: Self.nearBottomEdge)

        try await mouse.continueDrag(to: Self.nearTopEdge)
        try await check("and back to its very start", within: 15, wanted: "0", { scrollOffset() == 0 }, seen: at)
        let snapshot = try await checkLine("there the line is above the first item", list, at: Self.nearTopEdge)
        let own = Int(DemoListWindow.rowGrabPoint(Self.item).y) - 20
        check("the item's own row is dimmed when it is back", snapshot.dimmed == [PixelRange(top: own, bottom: own + 39)], seen: "\(snapshot.dimmed)", wanted: "\(own) to \(own + 39)")

        try await mouse.continueDrag(to: Self.nearBottomEdge)
        try await check("to the end once more", within: 15, wanted: "the end", { scrollOffset() > Self.farAway && abs(scrollOffset() - list.maxScrollOffset) < 0.6 }, seen: at)
        _ = try await mouse.release(at: Self.nearBottomEdge)
        try await checkLanding(list, "the item is the last one now", before: nil, seenAt: height - 40)

        list.model.movesSinceReset = []
        try await mouse.pressAndDrag(from: CGPoint(x: Self.x, y: CGFloat(height - 20)), to: Self.nearTopEdge)
        try await check("the last item is taken to the start", within: 15, wanted: "0", { scrollOffset() == 0 }, seen: at)
        _ = try await mouse.release(at: Self.nearTopEdge)
        try await checkLanding(list, "it is the first one now", before: 0, seenAt: Int(DemoGroup.headingHeight))
    }

    private func checkWheel() async throws {
        let list = try await show(rows(10_000), marked: Self.item), mouse = list.mouse
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        func at() -> String { "at \(scrollOffset())" }

        try mouse.wheel(by: 100, at: Self.middle)
        guard try await check("with nothing held the wheel scrolls the list", within: 3, wanted: "further than 0", { scrollOffset() > 0 }, seen: at) else { return }
        try mouse.wheel(by: -10_000, at: Self.middle)
        try await RunApp.wait("the list is back at its start", limit: 5) { scrollOffset() == 0 }
        let isStill = try await list.isStill()
        guard isStill else { throw RunFailure("the list does not stand still after the wheel") }

        try await mouse.pressAndDrag(from: DemoListWindow.rowGrabPoint(Self.item), to: Self.middle)
        for step in 1...2 {
            let from = scrollOffset()
            try mouse.wheel(by: 400, at: Self.middle)
            guard try await check("the wheel scrolls while an item is held (\(step))", within: 3, wanted: "past \(from + 100)", { scrollOffset() > from + 100 }, seen: at)
            else { return await mouse.abort() }
        }
        _ = try await list.isStill()
        let snapshot = try await checkLine("the line follows", list, at: Self.middle)
        check("the picture is still at the pointer", DemoListWindow.isPicture(snapshot, at: Self.middle), seen: picture(snapshot), wanted: "the picture at \(Self.middle.y)")
        try await dropWhileItScrolls(list, at: Self.middle, name: "a drop after the wheel")
    }

    // MARK: Drops beside a row that is cut off

    /// At each edge: the item is seen, and the list stands about where it did. The button goes up there with no
    /// movement before, so that the list does not scroll by itself and the row is cut off by just this much.
    func checkCutOffRows() async throws {
        let cut: CGFloat = 10, height = DemoHeights.same.height(of: 0), index = 106
        // The first row that is seen starts above the upper edge, or the last one ends below the lower edge. The item
        // is taken from a row in the middle, so many rows from the one that is cut off.
        let edges = [("upper", -cut, Self.nearTopEdge, -8, 0), ("lower", DemoListWindow.size.height - height + cut, Self.nearBottomEdge, 8, 1)]
        for (name, cutTop, point, rows, after) in edges {
            let list = try await show(self.rows(10_000), marked: Self.item), mouse = list.mouse, order = list.model.firstList[0].items.map(\.id)
            let top = cutTop - CGFloat(rows) * height
            list.model.markedItem = order[index]
            // SwiftUI guesses the heights of what it never built, so the marked row says where the list is.
            guard let scrollView = list.scrollView else { throw RunFailure("there is no list") }
            func scroll(to y: CGFloat) async throws {
                scrollView.contentView.scroll(to: CGPoint(x: 0, y: y))
                scrollView.reflectScrolledClipView(scrollView.contentView)
                guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
            }
            try await scroll(to: DemoGroup.headingHeight + CGFloat(index) * height - top)
            guard let found = try await list.snapshotAfterNextTurn().marked.first else { throw RunFailure("the marked row is not found") }
            try await scroll(to: (list.scrollOffset ?? 0) + CGFloat(found.top) - top)
            let marked = try await list.snapshotAfterNextTurn().marked, scrollOffset = list.scrollOffset ?? -1
            guard marked.count == 1, let row = marked.first, abs(CGFloat(row.top) - top) <= 1 else { throw RunFailure("the marked row is at \(marked), not at \(top)") }
            let start = CGPoint(x: Self.x, y: top + height / 2)
            try await mouse.pressAndDrag(from: start, to: CGPoint(x: Self.x, y: start.y - height))
            _ = try await mouse.release(at: point)
            guard try await check("a drop beside a cut off row at the \(name) edge is told once", within: 2, wanted: "1", { list.model.movesSinceReset.count == 1 }, seen: { "\(list.model.movesSinceReset.count)" })
            else { return await mouse.abort() }
            let wanted = order[index + rows + after], before = list.model.movesSinceReset[0].before
            check("it goes beside the row that is cut off at the \(name) edge", before == wanted, seen: words(before), wanted: words(wanted))
            try await RunApp.wait("the first frame after the drop is read", limit: 2) { list.firstFrameAfterDrop != nil }
            let seen = list.firstFrameAfterDrop?.marked ?? []
            check("the item is seen in the first frame, at the \(name) edge", seen.count == 1 && (seen.first?.height ?? 0) >= 8, seen: "\(seen)", wanted: "8 points of it or more")
            let isStill = try await list.isStill(), now = list.scrollOffset ?? -1
            check("the list did not jump, at the \(name) edge", isStill && abs(now - scrollOffset) <= height + 0.5, seen: "from \(scrollOffset) to \(now)", wanted: "at most \(height) points")
        }
    }

    // MARK: Lists that the app moves

    /// The app makes room above the lists while the mouse stands still: the line goes to the place that is under the
    /// pointer then, and the item lands there.
    func checkMovedList() async throws {
        let above = RoomAbove(), model = DemoModel(lists: rows(60), provider: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model) { MovedContent(model: $0, above: above) }, mouse = list.mouse, order = model.firstList[0].items.map(\.id)
        let point = CGPoint(x: Self.x, y: 150), room: CGFloat = 60
        /// The place under the pointer, and the line there, with the list moved down and scrolled by so much.
        func line(movedBy distance: CGFloat, scrollOffset: CGFloat) -> (rows: Int, y: CGFloat) {
            let rows = DemoListWindow.rowsAbove(point.y - distance, scrollOffset: scrollOffset, count: order.count)
            return (rows, DemoListWindow.line(below: rows, scrollOffset: scrollOffset) + distance)
        }
        func isRight(_ snapshot: DemoListWindow.WindowSnapshot, movedBy distance: CGFloat) -> Bool {
            snapshot.line.map { abs($0 - line(movedBy: distance, scrollOffset: snapshot.scrollOffset).y) <= 1.5 } ?? false
        }
        /// The line passes by many places on the way, so the lists have to have arrived.
        func hasArrived() -> Bool { list.scrollView.map { list.frame(of: $0).minY == room } ?? false }
        try await mouse.pressAndDrag(from: DemoListWindow.rowGrabPoint(Self.item), to: point)
        let (held, _) = try await list.snapshot(heldAt: point)
        withAnimation(.linear(duration: 0.3)) { above.height = room }
        var now = try await list.snapshotAfterNextTurn()
        let limit = CACurrentMediaTime() + 2
        while !(hasArrived() && isRight(now, movedBy: room)), CACurrentMediaTime() < limit { now = try await list.snapshotAfterNextTurn() }
        // SwiftUI may scroll a list by a little as it gets lower: so by the scroll offset it has now.
        let wanted = line(movedBy: room, scrollOffset: now.scrollOffset)
        _ = try await mouse.release(at: point)
        do { try await RunApp.wait("the drop is told", limit: 2) { !model.movesSinceReset.isEmpty } } catch is RunFailure {}
        check(
            "lists moved down under a mouse that stands still: the line goes to the pointer and the item lands on it",
            isRight(held, movedBy: 0) && hasArrived() && isRight(now, movedBy: room) && now.line != held.line && DemoListWindow.isPicture(now, at: point)
                && model.movesSinceReset.count == 1 && model.movesSinceReset[0].before == order[wanted.rows],
            seen: "the line at \(held.line ?? -1), then \(now.line ?? -1), told \(model.movesSinceReset.count) times, \(words(model.movesSinceReset.first?.before))",
            wanted: "\(line(movedBy: 0, scrollOffset: held.scrollOffset).y), then \(wanted.y), told once, \(words(order[wanted.rows]))"
        )
    }

    // MARK: The margins of a list

    /// A row that lies in the margin of the list as a whole is taken there.
    func checkMargin() async throws {
        let margin: CGFloat = 60, height = DemoHeights.same.height(of: 0)
        let model = DemoModel(lists: rows(60), provider: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model) { DemoListWindow.content($0).contentMargins(.vertical, margin) }, mouse = list.mouse, order = model.firstList[0].items.map(\.id)
        // The item's row right above the part between the margins, and all of it in the margin.
        let top = margin - height, start = CGPoint(x: Self.x, y: top + height / 2), point = CGPoint(x: Self.x, y: 300)
        let own = DemoGroup.headingHeight + CGFloat(Self.item) * height
        guard let scrollView = list.scrollView else { throw RunFailure("there is no list") }
        scrollView.contentView.scroll(to: CGPoint(x: 0, y: own - top))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
        try await mouse.pressAndDrag(from: start, to: point)
        let (held, count) = try await list.snapshot(heldAt: point)
        // On the way it was held near the edge, so the list may have scrolled a little, and its row with it.
        let row = own - held.scrollOffset, dimmed = held.dimmed.count == 1 ? held.dimmed.first : nil
        check(
            "an item is taken from the margin of the list, with all of its row",
            DemoListWindow.isPicture(held, at: point) && dimmed.map { abs(CGFloat($0.top) - row) <= 1 && abs(CGFloat($0.height) - height) <= 1 } == true,
            seen: "\(picture(held)) in look \(count), dimmed \(held.dimmed)", wanted: "the picture at \(point.y), its row dimmed from \(row) on"
        )
        _ = try await mouse.release(at: point)
        let wanted = order[DemoListWindow.rowsAbove(point.y, scrollOffset: held.scrollOffset, count: order.count)]
        try await check(
            "an item from the margin lands where the line was", within: 2, wanted: "told once, \(words(wanted))",
            { model.movesSinceReset.count == 1 && model.movesSinceReset[0].before == wanted }, seen: { "told \(model.movesSinceReset.count) times, \(words(model.movesSinceReset.first?.before))" }
        )
    }

    // MARK: A split view

    /// One container around a split view, whose list is in its detail, under a toolbar. Only a window on screen has one.
    func checkSplitView() async throws {
        let height = DemoHeights.same.height(of: 0)
        let model = DemoModel(lists: rows(60), provider: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model, size: CGSize(width: 600, height: 400), hasToolbar: true) { SplitContent(model: $0) }
        let mouse = list.mouse, order = model.firstList[0].items.map(\.id)
        guard list.scrollViews.count == 1, let scrollView = list.scrollView, let content = scrollView.documentView else { throw RunFailure("there is not one list") }
        guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        func at() -> String { "at \(scrollOffset())" }
        /// A row where it is seen now.
        func row(_ index: Int) -> CGRect { list.view.convert(CGRect(x: 0, y: CGFloat(index) * height, width: content.bounds.width, height: height), from: content) }
        // The list may go on under the sidebar and the toolbar: all points are where it is seen.
        let frame = list.frame(of: scrollView), inset = scrollView.contentInsets, x = frame.minX + inset.left + 40, start = scrollOffset()
        let nearBottomEdge = CGPoint(x: x, y: frame.maxY - 4), nearTopEdge = CGPoint(x: x, y: frame.minY + inset.top + 4)
        list.sampledX = frame.minX + inset.left + (frame.width - inset.left) * 3 / 4

        try await mouse.pressAndDrag(from: CGPoint(x: x, y: row(Self.item).midY), to: nearBottomEdge)
        if try await check("in a split view with a toolbar the list scrolls down at its lower edge", within: 5, wanted: "past \(start + 400)", { scrollOffset() > start + 400 }, seen: at) {
            try await mouse.continueDrag(to: nearTopEdge)
            try await check("and back to its start at its upper edge", within: 5, wanted: "\(start)", { abs(scrollOffset() - start) < 0.6 }, seen: at)
        }
        // Over the lower half of the row below the item's own: it goes after that one.
        let point = CGPoint(x: x, y: row(Self.item + 1).midY + 10)
        try await mouse.continueDrag(to: point)
        let (held, count) = try await list.snapshot(heldAt: point), end = row(Self.item + 1).maxY
        check(
            "in a split view the line is below the row under the pointer, and the picture at it",
            DemoListWindow.isPicture(held, at: point) && held.line.map { abs($0 - end) <= 1.5 } == true,
            seen: "\(line(held)), \(picture(held)) in look \(count)", wanted: "a line at \(end), the picture at \(point.y)"
        )
        _ = try await mouse.release(at: point)
        let wanted = order[Self.item + 2]
        try await check(
            "in a split view the item that was pressed lands where the line was", within: 2, wanted: "told once, Item \(order[Self.item]) \(words(wanted))",
            { model.movesSinceReset.count == 1 && model.movesSinceReset[0].item == order[Self.item] && model.movesSinceReset[0].before == wanted },
            seen: { "told \(model.movesSinceReset.count) times, Item \(model.movesSinceReset.first.map { "\($0.item)" } ?? "none") \(words(model.movesSinceReset.first?.before))" }
        )
    }

    /// The same with a list in each column: an item goes from the detail into the sidebar, and is seen there.
    func checkSplitColumns() async throws {
        let height = DemoHeights.same.height(of: 0)
        let lists = DemoLists(firstList: DemoGroup.sample(items: 60, groups: 1, heights: .same), secondList: DemoGroup.sample(items: 3, groups: 1, heights: .same, firstID: 100_000))
        let model = DemoModel(lists: lists, provider: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model, size: CGSize(width: 600, height: 400), hasToolbar: true) { SplitContent(model: $0) }
        /// Where a list is seen from on the left: the one of the detail may go on under the sidebar.
        func left(_ scrollView: NSScrollView) -> CGFloat { list.frame(of: scrollView).minX + scrollView.contentInsets.left }
        let scrollViews = list.scrollViews.sorted { left($0) < left($1) }
        guard scrollViews.count == 2, let sidebar = scrollViews.first, let side = sidebar.documentView, let detail = scrollViews.last, let content = detail.documentView
        else { throw RunFailure("there are not two lists") }
        guard try await list.isStill() else { throw RunFailure("the lists do not stand still") }
        func row(_ index: Int, in content: NSView) -> CGRect { list.view.convert(CGRect(x: 0, y: CGFloat(index) * height, width: content.bounds.width, height: height), from: content) }
        let order = model.firstList[0].items.map(\.id), sideOrder = model.secondList[0].items.map(\.id), group = model.secondList[0].id
        list.sampledX = left(sidebar) + (list.frame(of: sidebar).maxX - left(sidebar)) * 3 / 4
        // Over the lower half of the second row of the sidebar: it goes after that one.
        let point = CGPoint(x: left(sidebar) + 40, y: row(1, in: side).midY + 10)
        try await list.mouse.pressAndDrag(from: CGPoint(x: left(detail) + 40, y: row(Self.item, in: content).midY), to: point)
        let (held, count) = try await list.snapshot(heldAt: point), end = row(1, in: side).maxY
        check(
            "in the sidebar of a split view the line is below the row under the pointer, and the picture at it",
            DemoListWindow.isPicture(held, at: point) && held.line.map { abs($0 - end) <= 1.5 } == true,
            seen: "\(line(held)), \(picture(held)) in look \(count)", wanted: "a line at \(end), the picture at \(point.y)"
        )
        _ = try await list.mouse.release(at: point)
        try await check(
            "an item from the detail lands in the sidebar where the line was", within: 2, wanted: "told once, Item \(order[Self.item]) \(words(sideOrder[2]))",
            { model.movesSinceReset.count == 1 && model.movesSinceReset[0].item == order[Self.item] && model.movesSinceReset[0].group == group && model.movesSinceReset[0].before == sideOrder[2] },
            seen: { "told \(model.movesSinceReset.count) times, Item \(model.movesSinceReset.first.map { "\($0.item)" } ?? "none") \(words(model.movesSinceReset.first?.before))" }
        )
    }

    // MARK: Drops

    /// Lets go at the pointer, and checks that the item went to where the line was in the turn of the release,
    /// and that the list stands still from then on.
    /// - Parameter grabOffsetY: how far below its upper edge the row was taken.
    private func dropWhileItScrolls(_ list: DemoListWindow, at point: CGPoint, grabOffsetY: CGFloat = 20, name: String) async throws {
        let order = list.model.firstList[0].items.map(\.id)
        // Its own row is out of sight: all that is seen of it is the picture at the pointer.
        let (held, count) = try await list.snapshot(heldAt: point, grabOffsetY: grabOffsetY)
        check(
            "\(name): only the picture is seen before", held.dimmed.isEmpty && DemoListWindow.isPicture(held, at: point, grabOffsetY: grabOffsetY),
            seen: "\(picture(held)) in look \(count), dimmed \(held.dimmed)", wanted: "the picture at \(point.y), nothing dimmed"
        )
        _ = try await list.mouse.release(at: point)
        guard try await check("\(name) is told once", within: 2, wanted: "1", { list.model.movesSinceReset.count == 1 }, seen: { "\(list.model.movesSinceReset.count)" }) else { return }
        // The release came in the turn after the last scroll offset, or in the one before that was not drawn yet.
        let wanted = list.recentScrollOffsets.map { scrollOffset -> Int? in
            let rows = DemoListWindow.rowsAbove(point.y, scrollOffset: scrollOffset, count: order.count)
            return rows < order.count ? order[rows] : nil
        }
        let before = list.model.movesSinceReset[0].before
        check("\(name) goes where the line was", wanted.contains(before), seen: words(before), wanted: wanted.map(words).joined(separator: " or "))
        try await RunApp.wait("the first frame after the drop is read", limit: 2) { list.firstFrameAfterDrop != nil }
        let now = list.firstFrameAfterDrop?.marked ?? [], height = Int(DemoHeights.same.height(of: 0)), bottom = Int(DemoListWindow.size.height) - 1
        // As a whole, unless the line was outside of the list: then up to where the list stood before.
        let row = now.count == 1 ? now.first : nil
        let isSeen = row.map { ($0.height >= height - 1 || $0.height >= height / 2 && ($0.top == 0 || $0.bottom == bottom)) && abs(CGFloat($0.top + $0.bottom) / 2 - point.y) <= CGFloat(height) } ?? false
        check("\(name) shows the item at the pointer in the first frame", isSeen, seen: "\(now)", wanted: "one row of \(height), beside \(point.y)")
        let isStill = try await list.isStill()
        check("\(name) ends the scrolling", isStill && list.model.movesSinceReset.count == 1, seen: "at \(list.scrollOffset ?? -1)", wanted: "a list that stands still")
        let snapshot = try await list.snapshotAfterNextTurn()
        check("\(name) leaves no line and nothing dimmed", snapshot.line == nil && snapshot.dimmed.isEmpty, seen: "line \(line(snapshot)), dimmed \(snapshot.dimmed)", wanted: "none")
    }

    private func checkLanding(_ list: DemoListWindow, _ name: String, before: Int?, seenAt top: Int) async throws {
        try await check("the app is told once", within: 2, wanted: "1", { list.model.movesSinceReset.count == 1 }, seen: { "\(list.model.movesSinceReset.count)" })
        let toldNextItem = list.model.movesSinceReset.first?.before, snapshot = try await list.snapshotAfterNextTurn()
        let isRight = list.model.movesSinceReset.count == 1 && toldNextItem == before && snapshot.marked == [PixelRange(top: top, bottom: top + 39)] && snapshot.line == nil
        check(name, isRight, seen: "\(words(toldNextItem)), \(snapshot.marked)", wanted: "\(words(before)), \(top) to \(top + 39)")
    }

    // MARK: Words

    private func words(_ before: Int?) -> String { before.map { "before Item \($0)" } ?? "at the end" }
    private func line(_ snapshot: DemoListWindow.WindowSnapshot) -> String { snapshot.line.map { "\($0) with the list at \(snapshot.scrollOffset)" } ?? "none" }
    private func picture(_ snapshot: DemoListWindow.WindowSnapshot) -> String { DemoListWindow.picture(in: snapshot).map { "the picture from \($0.top) to \($0.bottom)" } ?? "no picture" }
    private func line(for snapshot: DemoListWindow.WindowSnapshot, at point: CGPoint, in list: DemoListWindow) -> String {
        "\(DemoListWindow.line(below: DemoListWindow.rowsAbove(point.y, scrollOffset: snapshot.scrollOffset, count: list.model.firstList[0].items.count), scrollOffset: snapshot.scrollOffset))"
    }
}

/// The first list in the detail of a split view, under a toolbar, and the second one in its sidebar if it has items, with
/// one container around the split view.
private struct SplitContent: View {
    let model: DemoModel

    var body: some View {
        NavigationSplitView {
            if model.secondList.isEmpty { Text("Side") } else { DemoListView(model: model, groups: model.secondList, hasHeadings: false) }
        } detail: {
            DemoListView(model: model, groups: model.firstList, hasHeadings: false)
                .toolbar { Button("One") {} }
        }
        .lazyReorderContainer(for: DemoItem.self, in: (model.firstList + model.secondList).map(\.id), showsDropPulse: false) { move in
            model.move(move.itemID, toGroup: move.destination.groupID, before: move.destination.nextItemID, source: move.source, destination: move.destination)
        }
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

/// Room that the app makes above its lists.
@Observable private final class RoomAbove {
    var height: CGFloat = 0
}

private struct MovedContent: View {
    let model: DemoModel
    let above: RoomAbove

    var body: some View {
        DemoListWindow.content(model).padding(.top, above.height)
    }
}
