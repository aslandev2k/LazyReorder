import SwiftUI

/// Heights that change, with nothing held and while an item is held: the rows in sight are where the new heights
/// put them from the first turn of the main thread on, and nothing else moves.
///
/// What is looked at is what the app has drawn at the end of each turn, not the frames of the screen: those are
/// recorded by `--measure`.
extension CheckRun {
    func checkHeights() async throws {
        try await checkHeightsWithNothingHeld()
        try await checkHeightsWhileHeld()
        try await checkHeightOfTheHeldItem()
        try await checkAnimatedHeightWhileHeld()
    }

    /// The first row that is seen, 14 points of it cut off, and the marked one, the third.
    private static let first = 999, item = first + 2
    /// Where the marked row is to be seen.
    private static let top: CGFloat = 66
    private static let normalHeight = DemoHeights.same.height(of: 0)
    /// Not by a whole row more: then the line would be at the same point for another place.
    private static let tallHeight: CGFloat = 90
    /// So little that no row comes into view or leaves it: nothing but the new places tells of it.
    private static let little: CGFloat = 48
    private static let far = first - 60

    /// One change for each way a row can lie to what is seen.
    private static let changes = [
        ("a row in sight", first + 4), ("the row that is cut off at the top", first), ("the row right above", first - 1),
        ("a row far above that was never built", far), ("a row far below", first + 4_000),
    ]

    /// A list of 10,000 plain rows, far down, and where its rows stand.
    private func showScrolledList() async throws -> (list: DemoListWindow, rows: ExpectedRows, colors: [Int: DemoListWindow.PixelColor]) {
        let list = try await show(DemoLists(firstList: DemoGroup.sample(items: 10_000, groups: 1, heights: .same), secondList: []), marked: Self.item)
        // Over all that is above in one leap: the list never builds it. It guesses its height then, so the rest of
        // the way is walked until the marked row is there.
        try scroll(list, by: CGFloat(Self.first) * Self.normalHeight - 1_000)
        var top: Int?
        for _ in 0..<40 where top == nil {
            top = try await list.snapshotAfterNextTurn().marked.first { $0.height >= Int(Self.normalHeight) - 1 }?.top
            if top == nil { try scroll(list, by: 100) }
        }
        guard let top else { throw RunFailure("the marked row is not found") }
        try scroll(list, by: CGFloat(top) - Self.top)
        guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
        let snapshot = try await list.snapshotAfterNextTurn()
        guard let marked = snapshot.marked.first, snapshot.marked.count == 1, abs(marked.height - Int(Self.normalHeight)) <= 1 else { throw RunFailure("the marked row is not seen as a whole") }
        // SwiftUI guesses the heights of what it never built, so the marked row says where the others are.
        let rows = ExpectedRows(items: list.model.firstList[0].items, visibleItem: Self.item, top: CGFloat(marked.top))
        return (list, rows, rows.colors(in: snapshot, but: Self.item))
    }

    private func scroll(_ list: DemoListWindow, by points: CGFloat) throws {
        guard let scrollView = list.scrollView else { throw RunFailure("there is no list") }
        let clip = scrollView.contentView
        clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + points))
        scrollView.reflectScrolledClipView(clip)
    }

    // MARK: Nothing held

    private func checkHeightsWithNothingHeld() async throws {
        var (list, rows, colors) = try await showScrolledList()
        let snapshot = try await list.snapshotAfterNextTurn()
        let wrong = rows.firstMismatch(in: snapshot, colors: colors, item: Self.item)
        guard check("the rows are where their heights say", wrong == nil && colors.count >= 14, seen: wrong ?? "\(colors.count) colors known", wanted: "at least 14 colors known") else { return }
        try await change(Self.first + 4, "a row in sight by a little", list, &rows, colors, tallHeight: Self.little)
        for (name, id) in Self.changes { try await change(id, name, list, &rows, colors) }

        // Two that were out of sight are higher now. Up to them, point by point known where each row must be.
        for id in [Self.first - 1, Self.far] { try await change(id, to: Self.tallHeight, "a row out of sight, for good", list, &rows, colors) }
        var astray: String?, steps = 0
        while astray == nil, steps < 200, !rows.isWhollySeen(Self.far) {
            try scroll(list, by: -Self.normalHeight)
            rows.scroll(by: Self.normalHeight)
            astray = rows.firstMismatch(in: try await list.snapshotAfterNextTurn(), colors: colors, item: Self.item)
            steps += 1
        }
        check(
            "scrolled up to them no row jumps, and they are as high as they should be", astray == nil && rows.isWhollySeen(Self.far),
            seen: astray ?? "\(steps) steps, up to Item \(Self.far)", wanted: "every row 40 points further at each step"
        )
    }

    // MARK: Held

    private func checkHeightsWhileHeld() async throws {
        var (list, rows, colors) = try await showScrolledList()
        let pointer = try await hold(list, rows, colors)
        try await change(Self.first + 4, "held: a row in sight by a little", list, &rows, colors, pointer, tallHeight: Self.little)
        for (name, id) in Self.changes { try await change(id, "held: \(name)", list, &rows, colors, pointer) }
        // The place under the pointer is another one when it stays so.
        try await change(Self.first + 4, to: Self.tallHeight, "held: a row in sight, for good", list, &rows, colors, pointer)
        try await releaseAndCheck(list, rows, colors, at: pointer, "a drop after that")
    }

    private func checkHeightOfTheHeldItem() async throws {
        var (list, rows, colors) = try await showScrolledList()
        let pointer = try await hold(list, rows, colors)
        try await change(Self.item, "held: its own row", list, &rows, colors, pointer)
        try await change(Self.item, to: Self.tallHeight, "held: its own row, for good", list, &rows, colors, pointer)
        try await releaseAndCheck(list, rows, colors, at: pointer, "a drop of the item that is higher now")
    }

    /// The app animates the change. At the end of each turn there is one height between the two that explains all that
    /// is drawn: where each row is, and the line right between two of them.
    private func checkAnimatedHeightWhileHeld() async throws {
        var (list, rows, colors) = try await showScrolledList()
        let pointer = try await hold(list, rows, colors), id = Self.first + 4
        var snapshots: [DemoListWindow.WindowSnapshot] = []
        list.turnEnded = { [weak list] in if let snapshot = list?.takeSnapshot() { snapshots.append(snapshot) } }
        defer { list.turnEnded = nil }
        let isThere = withAnimation(.linear(duration: 0.4)) { list.model.setHeight(Self.tallHeight, of: id) }
        guard isThere else { throw RunFailure("there is no item \(id)") }
        let isStill = try await list.isStill(for: 0.8)
        list.turnEnded = nil
        var height = Self.normalHeight, between: Set<CGFloat> = [], wrong: String?
        for (number, snapshot) in snapshots.enumerated() where wrong == nil {
            // It only grows, and a snapshot is right to a point.
            let found = stride(from: max(Self.normalHeight, height - 1), through: Self.tallHeight, by: 0.5).first { height in
                var drawn = rows
                drawn.setHeight(height, of: id)
                return drawn.firstMismatch(in: snapshot, colors: colors, item: Self.item, pointer: pointer) == nil
            }
            if let found {
                height = found
                if found > Self.normalHeight + 1, found < Self.tallHeight - 1 { between.insert(found) }
            } else {
                var drawn = rows
                drawn.setHeight(height, of: id)
                wrong = "turn \(number + 1) of \(snapshots.count), \(height) high in the one before: \(drawn.firstMismatch(in: snapshot, colors: colors, item: Self.item, pointer: pointer) ?? "")"
            }
        }
        rows.setHeight(Self.tallHeight, of: id)
        let last = snapshots.last.flatMap { rows.firstMismatch(in: $0, colors: colors, item: Self.item, pointer: pointer) }
        check(
            "held: a row in sight grows in an animation", isStill && wrong == nil && last == nil && between.count >= 3,
            seen: wrong ?? last ?? "\(isStill ? "" : "the list still moves, ")right at the end of each of \(snapshots.count) turns, \(between.count) heights between",
            wanted: "in every turn the line right between two rows as they are drawn, 3 heights between at least"
        )
        try await releaseAndCheck(list, rows, colors, at: pointer, "a drop after the animation")
    }

    /// Holds the marked item over the upper half of a row below it.
    private func hold(_ list: DemoListWindow, _ rows: ExpectedRows, _ colors: [Int: DemoListWindow.PixelColor]) async throws -> CGPoint {
        guard let own = rows.seen.first(where: { $0.id == Self.item }), let below = rows.seen.first(where: { $0.id == Self.item + 10 }) else { throw RunFailure("the rows are not in sight") }
        let pointer = CGPoint(x: 40, y: below.top + 4)
        list.model.movesSinceReset = []
        try await list.mouse.pressAndDrag(from: CGPoint(x: 40, y: own.top + 20), to: pointer)
        let (snapshot, count) = try await list.snapshot(heldAt: pointer), wrong = rows.firstMismatch(in: snapshot, colors: colors, item: Self.item, pointer: pointer)
        check("held: every row stands where it stood", wrong == nil, seen: wrong ?? "all, in look \(count)", wanted: "the line at \(rows.line(at: pointer.y) ?? -1), nothing else changed")
        return pointer
    }

    private func releaseAndCheck(_ list: DemoListWindow, _ rows: ExpectedRows, _ colors: [Int: DemoListWindow.PixelColor], at pointer: CGPoint, _ name: String) async throws {
        let before = rows.before(at: pointer.y), was = rows.id(under: pointer.y)
        var snapshots: [DemoListWindow.WindowSnapshot] = []
        // From the turn in which the app is told of the move.
        list.turnEnded = { [weak list] in if let list, !list.model.movesSinceReset.isEmpty, let snapshot = list.takeSnapshot() { snapshots.append(snapshot) } }
        defer { list.turnEnded = nil }
        _ = try await list.mouse.release(at: pointer)
        guard try await check("\(name): the app is told once", within: 2, wanted: "1", { list.model.movesSinceReset.count == 1 }, seen: { "\(list.model.movesSinceReset.count)" }) else { return }
        let call = list.model.movesSinceReset[0]
        check("\(name): it goes where the line was", call.item == Self.item && call.before == before, seen: "Item \(call.item) before \(call.before ?? -1)", wanted: "Item \(Self.item) before \(before ?? -1), at Item \(was ?? -1)")
        try await RunApp.wait("the turn of the drop is read", limit: 2) { !snapshots.isEmpty }
        // It was in sight, so what is above it stays.
        let new = rows.with(list.model.firstList[0].items)
        let first = new.firstMismatch(in: snapshots[0], colors: colors, item: Self.item)
        check("\(name): in the turn in which the app is told every row is in its place", first == nil, seen: first ?? "all", wanted: "all, no line")
        let isStill = try await list.isStill(for: 0.5), wrong = firstTurnWithMismatch(in: snapshots, new, colors)
        check(
            "\(name): nothing changes in the 0.5 s after that", isStill && wrong == nil && list.model.movesSinceReset.count == 1,
            seen: wrong ?? "\(isStill ? "nothing" : "the list still moves"), in \(snapshots.count) turns, \(list.model.movesSinceReset.count) move", wanted: "nothing, 1 move"
        )
    }

    // MARK: One change

    /// Higher, and lower again.
    private func change(
        _ id: Int, _ name: String, _ list: DemoListWindow, _ rows: inout ExpectedRows, _ colors: [Int: DemoListWindow.PixelColor], _ pointer: CGPoint? = nil,
        tallHeight: CGFloat = tallHeight
    ) async throws {
        try await change(id, to: tallHeight, "\(name) gets higher", list, &rows, colors, pointer)
        try await change(id, to: Self.normalHeight, "\(name) gets lower", list, &rows, colors, pointer)
    }

    /// Looks at what is drawn at the end of each turn of the main thread from the change on, until the list stood still
    /// for a while.
    private func change(
        _ id: Int, to height: CGFloat, _ name: String, _ list: DemoListWindow, _ rows: inout ExpectedRows, _ colors: [Int: DemoListWindow.PixelColor], _ pointer: CGPoint? = nil
    ) async throws {
        rows.setHeight(height, of: id)
        var snapshots: [DemoListWindow.WindowSnapshot] = []
        list.turnEnded = { [weak list] in if let snapshot = list?.takeSnapshot() { snapshots.append(snapshot) } }
        defer { list.turnEnded = nil }
        guard list.model.setHeight(height, of: id) else { throw RunFailure("there is no item \(id)") }
        let isStill = try await list.isStill()
        let wrong = firstTurnWithMismatch(in: snapshots, rows, colors, pointer)
        check(
            name, isStill && wrong == nil && !snapshots.isEmpty, seen: wrong ?? "\(isStill ? "" : "the list still moves, ")right at the end of each of \(snapshots.count) turns",
            wanted: "every row where the heights say, from the first turn on"
        )
    }

    private func firstTurnWithMismatch(
        in snapshots: [DemoListWindow.WindowSnapshot], _ rows: ExpectedRows, _ colors: [Int: DemoListWindow.PixelColor], _ pointer: CGPoint? = nil
    ) -> String? {
        snapshots.lazy.enumerated().compactMap { number, snapshot in
            rows.firstMismatch(in: snapshot, colors: colors, item: Self.item, pointer: pointer).map { "turn \(number + 1) of \(snapshots.count): \($0)" }
        }.first
    }
}

/// Where the rows of a list are seen, worked out from their heights and the place of one of them.
///
/// Rows out of sight may change as they like: what is seen stays. In sight the ones below move by the difference.
nonisolated struct ExpectedRows {
    struct Row: Equatable {
        let id: Int
        let top: CGFloat, bottom: CGFloat
    }

    private(set) var items: [DemoItem]
    /// The place in `items` of the first row that is seen, and its upper edge.
    private var firstVisibleIndex: Int
    private var top: CGFloat
    private let height: CGFloat

    /// - Parameters:
    ///   - visibleItem: an item that is seen.
    ///   - top: its upper edge.
    ///   - height: of the list.
    init(items: [DemoItem], visibleItem: Int, top: CGFloat, height: CGFloat = DemoListWindow.size.height) {
        self.items = items
        self.firstVisibleIndex = items.firstIndex { $0.id == visibleItem } ?? 0
        self.top = top
        self.height = height
        findFirst()
    }

    private mutating func findFirst() {
        while firstVisibleIndex > 0, top > 0 { firstVisibleIndex -= 1; top -= items[firstVisibleIndex].height }
        while firstVisibleIndex + 1 < items.count, top + items[firstVisibleIndex].height <= 0 { top += items[firstVisibleIndex].height; firstVisibleIndex += 1 }
    }

    var seen: [Row] {
        var all: [Row] = [], y = top
        for item in items[firstVisibleIndex...] {
            guard y < height else { break }
            all.append(Row(id: item.id, top: y, bottom: y + item.height))
            y += item.height
        }
        return all
    }

    func isWhollySeen(_ id: Int) -> Bool { seen.contains { $0.id == id && $0.top >= 0 && $0.bottom <= height } }

    mutating func setHeight(_ new: CGFloat, of id: Int) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        // The first row that is seen keeps its upper edge. If it would be out of sight then, its lower one: the rows
        // below stay.
        if index == firstVisibleIndex, top + new <= 0 { top += items[index].height - new }
        items[index].height = new
        findFirst()
    }

    /// - Parameter points: how far down the rows go.
    mutating func scroll(by points: CGFloat) {
        top += points
        findFirst()
    }

    /// The same first row, with the others in a new order.
    func with(_ items: [DemoItem]) -> Self { Self(items: items, visibleItem: self.items[firstVisibleIndex].id, top: top, height: height) }

    // MARK: Where an item would land

    private func row(under y: CGFloat) -> Row? { seen.first { $0.top <= y && y < $0.bottom } }
    func id(under y: CGFloat) -> Int? { row(under: y)?.id }

    /// Before the row over its upper half, after it over the lower one.
    func line(at y: CGFloat) -> CGFloat? { row(under: y).map { y >= ($0.top + $0.bottom) / 2 ? $0.bottom : $0.top } }

    /// The item it would go before. `nil`: it would be the last one.
    func before(at y: CGFloat) -> Int? {
        guard let row = row(under: y), let index = items.firstIndex(where: { $0.id == row.id }) else { return nil }
        let place = y >= (row.top + row.bottom) / 2 ? index + 1 : index
        return place < items.count ? items[place].id : nil
    }

    // MARK: What is drawn

    /// The hues come again after so many rows.
    private static let hues = 24

    /// The color of each hue that is seen.
    /// - Parameter item: the marked one, which has another color.
    func colors(in snapshot: DemoListWindow.WindowSnapshot, but item: Int) -> [Int: DemoListWindow.PixelColor] {
        var all: [Int: DemoListWindow.PixelColor] = [:]
        for row in seen where row.id != item {
            let middle = Int((max(0, row.top) + min(height, row.bottom)) / 2)
            if snapshot.colors.all.indices.contains(middle) { all[row.id % Self.hues] = snapshot.colors.all[middle] }
        }
        return all
    }

    /// The first thing that is not where it belongs.
    /// - Parameters:
    ///   - colors: of the rows, by their hue. A row whose color is not known is not looked at.
    ///   - item: the marked one.
    ///   - pointer: where that is held, 20 points below its upper edge. `nil`: nothing is held.
    /// - Returns: `nil`: all is right, or off by one point at most. The list may stand between two pixels.
    func firstMismatch(in snapshot: DemoListWindow.WindowSnapshot, colors: [Int: DemoListWindow.PixelColor], item: Int, pointer: CGPoint? = nil) -> String? {
        let line = pointer.flatMap { self.line(at: $0.y) }
        if let line {
            guard let now = snapshot.line, abs(now - line) <= 2 else { return "the line at \(snapshot.line.map { "\($0)" } ?? "none"), not \(line)" }
        } else if snapshot.line != nil || !snapshot.emptyGroupBackgrounds.isEmpty { return "a line or a background that should be gone" }
        if let pointer, !DemoListWindow.isPicture(snapshot, at: pointer) { return "the picture not at \(pointer.y): \(snapshot.marked.map { "\($0.top) to \($0.bottom)" })" }
        let own = seen.filter { $0.id == item }.map { PixelRange(top: Int(max(0, $0.top)), bottom: Int(min(height, $0.bottom)) - 1) }
        func isLike(_ seen: [PixelRange]) -> Bool {
            seen.count == own.count && zip(seen, own).allSatisfy { abs($0.top - $1.top) <= 1 && abs($0.bottom - $1.bottom) <= 1 }
        }
        let isOwn = pointer == nil ? isLike(snapshot.marked) && snapshot.dimmed.isEmpty : isLike(snapshot.dimmed)
        guard isOwn else { return "the item at \((pointer == nil ? snapshot.marked : snapshot.dimmed).map { "\($0.top) to \($0.bottom)" }), not \(own.map { "\($0.top) to \($0.bottom)" })" }
        for row in seen where row.id != item {
            guard let color = colors[row.id % Self.hues] else { continue }
            // A row may lie between two pixels, so its first and its last one say nothing.
            let first = Int(max(0, row.top)) + 1, end = Int(min(height, row.bottom)) - 1
            for y in first..<max(first, end) {
                // The picture and the line are drawn above the rows.
                if let pointer, abs(CGFloat(y) - pointer.y) <= 22 { continue }
                if let line, abs(CGFloat(y) - line) <= 3 { continue }
                guard snapshot.colors.all.indices.contains(y), snapshot.colors.all[y].isLike(color) else { return "another row at \(y), where Item \(row.id) belongs, \(Int(row.top)) to \(Int(row.bottom) - 1)" }
            }
        }
        return nil
    }
}
