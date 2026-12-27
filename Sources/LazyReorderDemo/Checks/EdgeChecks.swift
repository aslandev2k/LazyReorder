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
    private static let low = CGPoint(x: x, y: CheckList.size.height - 4), high = CGPoint(x: x, y: 4), middle = CGPoint(x: x, y: 330)
    /// How far the item's own row has to be scrolled until it is surely taken down.
    private static let farAway: CGFloat = 600

    private func rows(_ count: Int) -> DemoLists { DemoLists(long: DemoGroup.sample(items: count, groups: 1, heights: .same), short: []) }

    private func checkLongList() async throws {
        let list = try await show(rows(10_000), marked: Self.item), hand = list.hand
        func place() -> CGFloat { list.place ?? -1 }
        func at() -> String { "at \(place())" }

        try await hand.drag(from: CheckList.row(Self.item), to: Self.low)
        guard try await check("held at the lower edge the list scrolls down", within: 5, wanted: "past \(Self.farAway)", { place() > Self.farAway }, seen: at)
        else { return await hand.abort() }
        try await checkWhileItScrolls(list, at: Self.low, down: true)

        // Back into the list, and out of it: it did scroll right before.
        for (name, point) in [("back in the list", Self.middle), ("below the window", CGPoint(x: Self.x, y: CheckList.size.height + 30))] {
            try await hand.move(to: Self.low)
            let from = place()
            guard try await check("it scrolls before the pointer goes \(name)", within: 3, wanted: "past \(from + 50)", { place() > from + 50 }, seen: at) else { break }
            try await hand.move(to: point)
            let isStill = try await list.isStill()
            check("with the pointer \(name) it stops", isStill, seen: at(), wanted: "a list that stands still")
        }
        try await hand.move(to: Self.middle)
        try await checkLine("then the line is at the pointer", list, at: Self.middle)

        try await hand.move(to: Self.low)
        let from = place()
        try await check("it scrolls again", within: 3, wanted: "past \(from + 50)", { place() > from + 50 }, seen: at)
        try await dropWhileItScrolls(list, at: Self.low, name: "a drop at the lower edge")

        // Up again with another item, the one under the pointer now. It is marked, so that it is seen when it lands.
        let there = place(), order = list.model.long[0].items.map(\.id)
        list.model.calls = []
        let height = DemoHeights.same.height(of: 0), way = Self.middle.y + there - DemoGroup.headingHeight
        list.model.markedItem = order[Int(way / height)]
        try await RunApp.wait("the item under the pointer is marked", limit: 2) { list.read()?.marked.count == 1 }
        try await hand.drag(from: Self.middle, to: Self.high)
        try await check("held at the upper edge the list scrolls up", within: 5, wanted: "above \(there - 400)", { place() < there - 400 }, seen: at)
        try await dropWhileItScrolls(list, at: Self.high, grip: way.truncatingRemainder(dividingBy: height), name: "a drop at the upper edge")
    }

    /// The pointer stands still, the list does not.
    private func checkWhileItScrolls(_ list: CheckList, at point: CGPoint, down: Bool) async throws {
        var looks: [CheckList.Look] = []
        for _ in 0..<12 {
            looks.append(try await list.look())
            try await Task.sleep(for: .milliseconds(40))
        }
        let places = looks.map(\.place), isMoving = zip(places, places.dropFirst()).allSatisfy { down ? $0 < $1 : $0 > $1 }
        check("it goes on under a pointer that stands still", isMoving, seen: "\(places)", wanted: "12 places, each further")
        let wrong = looks.first { !list.isLineRight($0, pointer: point) }
        check("the line is always where the item would land", wrong == nil, seen: wrong.map(line) ?? "12 of 12", wanted: wrong.map { line(for: $0, at: point, in: list) } ?? "")
        // Held in the middle of its height. What is below the window is not seen, and the line may lie over its upper edge.
        let top = Int(point.y) - 20
        let astray = looks.first { !CheckList.isPicture($0, at: point) || !$0.dimmed.isEmpty }
        check("the picture stays at the pointer, with its own row out of sight", astray == nil, seen: astray.map { "\($0.marked)" } ?? "12 of 12", wanted: "from \(top) on")
        let built = looks.map(\.builtRows).max() ?? 0
        // 16 fill the window.
        check("only rows near the visible area are built", (10...40).contains(built), seen: "\(built) of \(list.model.lists.itemCount)", wanted: "10 to 40")
    }

    /// The line in the first look that shows the picture at the pointer.
    @discardableResult private func checkLine(_ name: String, _ list: CheckList, at point: CGPoint) async throws -> CheckList.Look {
        let (look, count) = try await list.look(heldAt: point), isThere = CheckList.isPicture(look, at: point)
        check(
            name, isThere && list.isLineRight(look, pointer: point), seen: "\(line(look)), \(picture(look)) in look \(count)",
            wanted: "\(line(for: look, at: point, in: list)), the picture at \(point.y)"
        )
        return look
    }

    private func checkShortList() async throws {
        let count = 60, list = try await show(rows(count), marked: Self.item), hand = list.hand
        func place() -> CGFloat { list.place ?? -1 }
        func at() -> String { "at \(place()) of \(list.end)" }
        let height = Int(CheckList.size.height)

        try await hand.drag(from: CheckList.row(Self.item), to: Self.low)
        guard try await check("the list scrolls to its very end", within: 15, wanted: "the end", { place() > Self.farAway && abs(place() - list.end) < 0.6 }, seen: at)
        else { return await hand.abort() }
        try await checkLine("there the line is below the last item", list, at: Self.low)

        try await hand.move(to: Self.high)
        try await check("and back to its very start", within: 15, wanted: "0", { place() == 0 }, seen: at)
        let look = try await checkLine("there the line is above the first item", list, at: Self.high)
        let own = Int(CheckList.row(Self.item).y) - 20
        check("the item's own row is dimmed when it is back", look.dimmed == [PixelRange(top: own, bottom: own + 39)], seen: "\(look.dimmed)", wanted: "\(own) to \(own + 39)")

        try await hand.move(to: Self.low)
        try await check("to the end once more", within: 15, wanted: "the end", { place() > Self.farAway && abs(place() - list.end) < 0.6 }, seen: at)
        _ = try await hand.letGo(at: Self.low)
        try await landed(list, "the item is the last one now", before: nil, seenAt: height - 40)

        list.model.calls = []
        try await hand.drag(from: CGPoint(x: Self.x, y: CGFloat(height - 20)), to: Self.high)
        try await check("the last item is taken to the start", within: 15, wanted: "0", { place() == 0 }, seen: at)
        _ = try await hand.letGo(at: Self.high)
        try await landed(list, "it is the first one now", before: 0, seenAt: Int(DemoGroup.headingHeight))
    }

    private func checkWheel() async throws {
        let list = try await show(rows(10_000), marked: Self.item), hand = list.hand
        func place() -> CGFloat { list.place ?? -1 }
        func at() -> String { "at \(place())" }

        try hand.wheel(by: 100, at: Self.middle)
        guard try await check("with nothing held the wheel scrolls the list", within: 3, wanted: "further than 0", { place() > 0 }, seen: at) else { return }
        try hand.wheel(by: -10_000, at: Self.middle)
        try await RunApp.wait("the list is back at its start", limit: 5) { place() == 0 }
        let isStill = try await list.isStill()
        guard isStill else { throw RunFailure("the list does not stand still after the wheel") }

        try await hand.drag(from: CheckList.row(Self.item), to: Self.middle)
        for step in 1...2 {
            let from = place()
            try hand.wheel(by: 400, at: Self.middle)
            guard try await check("the wheel scrolls while an item is held (\(step))", within: 3, wanted: "past \(from + 100)", { place() > from + 100 }, seen: at)
            else { return await hand.abort() }
        }
        _ = try await list.isStill()
        let look = try await checkLine("the line follows", list, at: Self.middle)
        check("the picture is still at the pointer", CheckList.isPicture(look, at: Self.middle), seen: picture(look), wanted: "the picture at \(Self.middle.y)")
        try await dropWhileItScrolls(list, at: Self.middle, name: "a drop after the wheel")
    }

    // MARK: Drops beside a row that is cut off

    /// At each edge: the item is seen, and the list stands about where it did. The button goes up there with no
    /// movement before, so that the list does not scroll by itself and the row is cut off by just this much.
    func checkCutOffRows() async throws {
        let cut: CGFloat = 10, height = DemoHeights.same.height(of: 0), index = 106
        // The first row that is seen starts above the upper edge, or the last one ends below the lower edge. The item
        // is taken from a row in the middle, so many rows from the one that is cut off.
        let edges = [("upper", -cut, Self.high, -8, 0), ("lower", CheckList.size.height - height + cut, Self.low, 8, 1)]
        for (name, cutTop, point, rows, after) in edges {
            let list = try await show(self.rows(10_000), marked: Self.item), hand = list.hand, order = list.model.long[0].items.map(\.id)
            let top = cutTop - CGFloat(rows) * height
            list.model.markedItem = order[index]
            // SwiftUI guesses the heights of what it never built, so the marked row says where the list is.
            guard let scroller = list.scroller else { throw RunFailure("there is no list") }
            func scroll(to y: CGFloat) async throws {
                scroller.contentView.scroll(to: CGPoint(x: 0, y: y))
                scroller.reflectScrolledClipView(scroller.contentView)
                guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
            }
            try await scroll(to: DemoGroup.headingHeight + CGFloat(index) * height - top)
            guard let found = try await list.look().marked.first else { throw RunFailure("the marked row is not found") }
            try await scroll(to: (list.place ?? 0) + CGFloat(found.top) - top)
            let marked = try await list.look().marked, place = list.place ?? -1
            guard marked.count == 1, let row = marked.first, abs(CGFloat(row.top) - top) <= 1 else { throw RunFailure("the marked row is at \(marked), not at \(top)") }
            let start = CGPoint(x: Self.x, y: top + height / 2)
            try await hand.drag(from: start, to: CGPoint(x: Self.x, y: start.y - height))
            _ = try await hand.letGo(at: point)
            guard try await check("a drop beside a cut off row at the \(name) edge is told once", within: 2, wanted: "1", { list.model.calls.count == 1 }, seen: { "\(list.model.calls.count)" })
            else { return await hand.abort() }
            let wanted = order[index + rows + after], before = list.model.calls[0].before
            check("it goes beside the row that is cut off at the \(name) edge", before == wanted, seen: words(before), wanted: words(wanted))
            try await RunApp.wait("the first frame after the drop is read", limit: 2) { list.landing != nil }
            let seen = list.landing?.marked ?? []
            check("the item is seen in the first frame, at the \(name) edge", seen.count == 1 && (seen.first?.height ?? 0) >= 8, seen: "\(seen)", wanted: "8 points of it or more")
            let isStill = try await list.isStill(), now = list.place ?? -1
            check("the list did not jump, at the \(name) edge", isStill && abs(now - place) <= height + 0.5, seen: "from \(place) to \(now)", wanted: "at most \(height) points")
        }
    }

    // MARK: Lists that the app moves

    /// The app makes room above the lists while the mouse stands still: the line goes to the place that is under the
    /// pointer then, and the item lands there.
    func checkMovedList() async throws {
        let above = RoomAbove(), model = DemoModel(lists: rows(60), way: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model) { MovedContent(model: $0, above: above) }, hand = list.hand, order = model.long[0].items.map(\.id)
        let point = CGPoint(x: Self.x, y: 150), room: CGFloat = 60
        /// The place under the pointer, and the line there, with the list moved down and scrolled by so much.
        func line(movedBy way: CGFloat, place: CGFloat) -> (rows: Int, y: CGFloat) {
            let rows = CheckList.rowsAbove(point.y - way, place: place, count: order.count)
            return (rows, CheckList.line(below: rows, place: place) + way)
        }
        func isRight(_ look: CheckList.Look, movedBy way: CGFloat) -> Bool {
            look.line.map { abs($0 - line(movedBy: way, place: look.place).y) <= 1.5 } ?? false
        }
        /// The line passes by many places on the way, so the lists have to have arrived.
        func hasArrived() -> Bool { list.scroller.map { list.frame(of: $0).minY == room } ?? false }
        try await hand.drag(from: CheckList.row(Self.item), to: point)
        let (held, _) = try await list.look(heldAt: point)
        withAnimation(.linear(duration: 0.3)) { above.height = room }
        var now = try await list.look()
        let limit = CACurrentMediaTime() + 2
        while !(hasArrived() && isRight(now, movedBy: room)), CACurrentMediaTime() < limit { now = try await list.look() }
        // SwiftUI may scroll a list by a little as it gets lower: so by the place it has now.
        let wanted = line(movedBy: room, place: now.place)
        _ = try await hand.letGo(at: point)
        do { try await RunApp.wait("the drop is told", limit: 2) { !model.calls.isEmpty } } catch is RunFailure {}
        check(
            "lists moved down under a mouse that stands still: the line goes to the pointer and the item lands on it",
            isRight(held, movedBy: 0) && hasArrived() && isRight(now, movedBy: room) && now.line != held.line && CheckList.isPicture(now, at: point)
                && model.calls.count == 1 && model.calls[0].before == order[wanted.rows],
            seen: "the line at \(held.line ?? -1), then \(now.line ?? -1), told \(model.calls.count) times, \(words(model.calls.first?.before))",
            wanted: "\(line(movedBy: 0, place: held.place).y), then \(wanted.y), told once, \(words(order[wanted.rows]))"
        )
    }

    // MARK: The margins of a list

    /// A row that lies in the margin of the list as a whole is taken there.
    func checkMargin() async throws {
        let margin: CGFloat = 60, height = DemoHeights.same.height(of: 0)
        let model = DemoModel(lists: rows(60), way: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model) { CheckList.content($0).contentMargins(.vertical, margin) }, hand = list.hand, order = model.long[0].items.map(\.id)
        // The item's row right above the part between the margins, and all of it in the margin.
        let top = margin - height, start = CGPoint(x: Self.x, y: top + height / 2), point = CGPoint(x: Self.x, y: 300)
        let own = DemoGroup.headingHeight + CGFloat(Self.item) * height
        guard let scroller = list.scroller else { throw RunFailure("there is no list") }
        scroller.contentView.scroll(to: CGPoint(x: 0, y: own - top))
        scroller.reflectScrolledClipView(scroller.contentView)
        guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
        try await hand.drag(from: start, to: point)
        let (held, count) = try await list.look(heldAt: point)
        // On the way it was held near the edge, so the list may have scrolled a little, and its row with it.
        let row = own - held.place, dimmed = held.dimmed.count == 1 ? held.dimmed.first : nil
        check(
            "an item is taken from the margin of the list, with all of its row",
            CheckList.isPicture(held, at: point) && dimmed.map { abs(CGFloat($0.top) - row) <= 1 && abs(CGFloat($0.height) - height) <= 1 } == true,
            seen: "\(picture(held)) in look \(count), dimmed \(held.dimmed)", wanted: "the picture at \(point.y), its row dimmed from \(row) on"
        )
        _ = try await hand.letGo(at: point)
        let wanted = order[CheckList.rowsAbove(point.y, place: held.place, count: order.count)]
        try await check(
            "an item from the margin lands where the line was", within: 2, wanted: "told once, \(words(wanted))",
            { model.calls.count == 1 && model.calls[0].before == wanted }, seen: { "told \(model.calls.count) times, \(words(model.calls.first?.before))" }
        )
    }

    // MARK: A split view

    /// One container around a split view, whose list is in its detail, under a toolbar. Only a window on screen has one.
    func checkSplitView() async throws {
        let height = DemoHeights.same.height(of: 0)
        let model = DemoModel(lists: rows(60), way: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model, size: CGSize(width: 600, height: 400), hasToolbar: true) { SplitContent(model: $0) }
        let hand = list.hand, order = model.long[0].items.map(\.id)
        guard list.scrollers.count == 1, let scroller = list.scroller, let content = scroller.documentView else { throw RunFailure("there is not one list") }
        guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
        func place() -> CGFloat { list.place ?? -1 }
        func at() -> String { "at \(place())" }
        /// A row where it is seen now.
        func row(_ index: Int) -> CGRect { list.view.convert(CGRect(x: 0, y: CGFloat(index) * height, width: content.bounds.width, height: height), from: content) }
        // The list may go on under the sidebar and the toolbar: all points are where it is seen.
        let frame = list.frame(of: scroller), inset = scroller.contentInsets, x = frame.minX + inset.left + 40, start = place()
        let low = CGPoint(x: x, y: frame.maxY - 4), high = CGPoint(x: x, y: frame.minY + inset.top + 4)
        list.column = frame.minX + inset.left + (frame.width - inset.left) * 3 / 4

        try await hand.drag(from: CGPoint(x: x, y: row(Self.item).midY), to: low)
        if try await check("in a split view with a toolbar the list scrolls down at its lower edge", within: 5, wanted: "past \(start + 400)", { place() > start + 400 }, seen: at) {
            try await hand.move(to: high)
            try await check("and back to its start at its upper edge", within: 5, wanted: "\(start)", { abs(place() - start) < 0.6 }, seen: at)
        }
        // Over the lower half of the row below the item's own: it goes after that one.
        let point = CGPoint(x: x, y: row(Self.item + 1).midY + 10)
        try await hand.move(to: point)
        let (held, count) = try await list.look(heldAt: point), end = row(Self.item + 1).maxY
        check(
            "in a split view the line is below the row under the pointer, and the picture at it",
            CheckList.isPicture(held, at: point) && held.line.map { abs($0 - end) <= 1.5 } == true,
            seen: "\(line(held)), \(picture(held)) in look \(count)", wanted: "a line at \(end), the picture at \(point.y)"
        )
        _ = try await hand.letGo(at: point)
        let wanted = order[Self.item + 2]
        try await check(
            "in a split view the item that was pressed lands where the line was", within: 2, wanted: "told once, Item \(order[Self.item]) \(words(wanted))",
            { model.calls.count == 1 && model.calls[0].item == order[Self.item] && model.calls[0].before == wanted },
            seen: { "told \(model.calls.count) times, Item \(model.calls.first.map { "\($0.item)" } ?? "none") \(words(model.calls.first?.before))" }
        )
    }

    /// The same with a list in each column: an item goes from the detail into the sidebar, and is seen there.
    func checkSplitColumns() async throws {
        let height = DemoHeights.same.height(of: 0)
        let lists = DemoLists(long: DemoGroup.sample(items: 60, groups: 1, heights: .same), short: DemoGroup.sample(items: 3, groups: 1, heights: .same, firstID: 100_000))
        let model = DemoModel(lists: lists, way: .library, markedItem: Self.item, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        let list = try await show(model, size: CGSize(width: 600, height: 400), hasToolbar: true) { SplitContent(model: $0) }
        /// Where a list is seen from on the left: the one of the detail may go on under the sidebar.
        func left(_ scroller: NSScrollView) -> CGFloat { list.frame(of: scroller).minX + scroller.contentInsets.left }
        let scrollers = list.scrollers.sorted { left($0) < left($1) }
        guard scrollers.count == 2, let sidebar = scrollers.first, let side = sidebar.documentView, let detail = scrollers.last, let content = detail.documentView
        else { throw RunFailure("there are not two lists") }
        guard try await list.isStill() else { throw RunFailure("the lists do not stand still") }
        func row(_ index: Int, in content: NSView) -> CGRect { list.view.convert(CGRect(x: 0, y: CGFloat(index) * height, width: content.bounds.width, height: height), from: content) }
        let order = model.long[0].items.map(\.id), sideOrder = model.short[0].items.map(\.id), group = model.short[0].id
        list.column = left(sidebar) + (list.frame(of: sidebar).maxX - left(sidebar)) * 3 / 4
        // Over the lower half of the second row of the sidebar: it goes after that one.
        let point = CGPoint(x: left(sidebar) + 40, y: row(1, in: side).midY + 10)
        try await list.hand.drag(from: CGPoint(x: left(detail) + 40, y: row(Self.item, in: content).midY), to: point)
        let (held, count) = try await list.look(heldAt: point), end = row(1, in: side).maxY
        check(
            "in the sidebar of a split view the line is below the row under the pointer, and the picture at it",
            CheckList.isPicture(held, at: point) && held.line.map { abs($0 - end) <= 1.5 } == true,
            seen: "\(line(held)), \(picture(held)) in look \(count)", wanted: "a line at \(end), the picture at \(point.y)"
        )
        _ = try await list.hand.letGo(at: point)
        try await check(
            "an item from the detail lands in the sidebar where the line was", within: 2, wanted: "told once, Item \(order[Self.item]) \(words(sideOrder[2]))",
            { model.calls.count == 1 && model.calls[0].item == order[Self.item] && model.calls[0].group == group && model.calls[0].before == sideOrder[2] },
            seen: { "told \(model.calls.count) times, Item \(model.calls.first.map { "\($0.item)" } ?? "none") \(words(model.calls.first?.before))" }
        )
    }

    // MARK: Drops

    /// Lets go at the pointer, and checks that the item went to where the line was in the turn of the release,
    /// and that the list stands still from then on.
    /// - Parameter grip: how far below its upper edge the row was taken.
    private func dropWhileItScrolls(_ list: CheckList, at point: CGPoint, grip: CGFloat = 20, name: String) async throws {
        let order = list.model.long[0].items.map(\.id)
        // Its own row is out of sight: all that is seen of it is the picture at the pointer.
        let (held, count) = try await list.look(heldAt: point, grip: grip)
        check(
            "\(name): only the picture is seen before", held.dimmed.isEmpty && CheckList.isPicture(held, at: point, grip: grip),
            seen: "\(picture(held)) in look \(count), dimmed \(held.dimmed)", wanted: "the picture at \(point.y), nothing dimmed"
        )
        _ = try await list.hand.letGo(at: point)
        guard try await check("\(name) is told once", within: 2, wanted: "1", { list.model.calls.count == 1 }, seen: { "\(list.model.calls.count)" }) else { return }
        // The release came in the turn after the last place, or in the one before that was not drawn yet.
        let wanted = list.recentPlaces.map { place -> Int? in
            let rows = CheckList.rowsAbove(point.y, place: place, count: order.count)
            return rows < order.count ? order[rows] : nil
        }
        let before = list.model.calls[0].before
        check("\(name) goes where the line was", wanted.contains(before), seen: words(before), wanted: wanted.map(words).joined(separator: " or "))
        try await RunApp.wait("the first frame after the drop is read", limit: 2) { list.landing != nil }
        let now = list.landing?.marked ?? [], height = Int(DemoHeights.same.height(of: 0)), bottom = Int(CheckList.size.height) - 1
        // As a whole, unless the line was outside of the list: then up to where the list stood before.
        let row = now.count == 1 ? now.first : nil
        let isSeen = row.map { ($0.height >= height - 1 || $0.height >= height / 2 && ($0.top == 0 || $0.bottom == bottom)) && abs(CGFloat($0.top + $0.bottom) / 2 - point.y) <= CGFloat(height) } ?? false
        check("\(name) shows the item at the pointer in the first frame", isSeen, seen: "\(now)", wanted: "one row of \(height), beside \(point.y)")
        let isStill = try await list.isStill()
        check("\(name) ends the scrolling", isStill && list.model.calls.count == 1, seen: "at \(list.place ?? -1)", wanted: "a list that stands still")
        let look = try await list.look()
        check("\(name) leaves no line and nothing dimmed", look.line == nil && look.dimmed.isEmpty, seen: "line \(line(look)), dimmed \(look.dimmed)", wanted: "none")
    }

    private func landed(_ list: CheckList, _ name: String, before: Int?, seenAt top: Int) async throws {
        try await check("the app is told once", within: 2, wanted: "1", { list.model.calls.count == 1 }, seen: { "\(list.model.calls.count)" })
        let told = list.model.calls.first?.before, look = try await list.look()
        let isRight = list.model.calls.count == 1 && told == before && look.marked == [PixelRange(top: top, bottom: top + 39)] && look.line == nil
        check(name, isRight, seen: "\(words(told)), \(look.marked)", wanted: "\(words(before)), \(top) to \(top + 39)")
    }

    // MARK: Words

    private func words(_ before: Int?) -> String { before.map { "before Item \($0)" } ?? "at the end" }
    private func line(_ look: CheckList.Look) -> String { look.line.map { "\($0) with the list at \(look.place)" } ?? "none" }
    private func picture(_ look: CheckList.Look) -> String { CheckList.picture(in: look).map { "the picture from \($0.top) to \($0.bottom)" } ?? "no picture" }
    private func line(for look: CheckList.Look, at point: CGPoint, in list: CheckList) -> String {
        "\(CheckList.line(below: CheckList.rowsAbove(point.y, place: look.place, count: list.model.long[0].items.count), place: look.place))"
    }
}

/// The long list in the detail of a split view, under a toolbar, and the short one in its sidebar if it has items, with one
/// container around the split view.
private struct SplitContent: View {
    let model: DemoModel

    var body: some View {
        NavigationSplitView {
            if model.short.isEmpty { Text("Side") } else { DemoListView(model: model, groups: model.short, hasHeadings: false) }
        } detail: {
            DemoListView(model: model, groups: model.long, hasHeadings: false)
                .toolbar { Button("One") {} }
        }
        .lazyReorderContainer(for: DemoItem.self, in: (model.long + model.short).map(\.id), pulse: false) { move in
            model.move(move.item, toGroup: move.group, before: move.before)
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
        CheckList.content(model).padding(.top, above.height)
    }
}
