import SwiftUI

/// Heights that change, with nothing held and while an item is held: the rows in sight are where the new heights
/// put them from the first turn of the main thread on, and nothing else moves.
///
/// What is looked at is what the app has drawn at the end of each turn, not the frames of the screen: those are
/// recorded by `--measure`.
extension CheckRun {
    func checkHeights() async throws {
        try await checkFreeHeights()
        try await checkHeightsWhileHeld()
        try await checkHeightOfTheHeldItem()
        try await checkAnimatedHeightWhileHeld()
    }

    /// The first row that is seen, 14 points of it cut off, and the marked one, the third.
    private static let first = 999, item = first + 2
    /// Where the marked row is to be seen.
    private static let top: CGFloat = 66
    private static let low = DemoHeights.same.height(of: 0)
    /// Not by a whole row more: then the line would be at the same point for another place.
    private static let high: CGFloat = 90
    /// So little that no row comes into view or leaves it: nothing but the new places tells of it.
    private static let little: CGFloat = 48
    private static let far = first - 60

    /// One change for each way a row can lie to what is seen.
    private static let changes = [
        ("a row in sight", first + 4), ("the row that is cut off at the top", first), ("the row right above", first - 1),
        ("a row far above that was never built", far), ("a row far below", first + 4_000),
    ]

    /// A list of 10,000 plain rows, far down, and where its rows stand.
    private func shown() async throws -> (list: CheckList, rows: HeightRows, colors: [Int: CheckList.Paint]) {
        let list = try await show(DemoLists(long: DemoGroup.sample(items: 10_000, groups: 1, heights: .same), short: []), marked: Self.item)
        // Over all that is above in one leap: the list never builds it. It guesses its height then, so the rest of
        // the way is walked until the marked row is there.
        try scroll(list, by: CGFloat(Self.first) * Self.low - 1_000)
        var top: Int?
        for _ in 0..<40 where top == nil {
            top = try await list.look().marked.first { $0.height >= Int(Self.low) - 1 }?.top
            if top == nil { try scroll(list, by: 100) }
        }
        guard let top else { throw RunFailure("the marked row is not found") }
        try scroll(list, by: CGFloat(top) - Self.top)
        guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
        let look = try await list.look()
        guard let marked = look.marked.first, look.marked.count == 1, abs(marked.height - Int(Self.low)) <= 1 else { throw RunFailure("the marked row is not seen as a whole") }
        // SwiftUI guesses the heights of what it never built, so the marked row says where the others are.
        let rows = HeightRows(items: list.model.long[0].items, anchor: Self.item, top: CGFloat(marked.top))
        return (list, rows, rows.colors(in: look, but: Self.item))
    }

    private func scroll(_ list: CheckList, by points: CGFloat) throws {
        guard let scroller = list.scroller else { throw RunFailure("there is no list") }
        let clip = scroller.contentView
        clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + points))
        scroller.reflectScrolledClipView(clip)
    }

    // MARK: Nothing held

    private func checkFreeHeights() async throws {
        var (list, rows, colors) = try await shown()
        let look = try await list.look()
        let wrong = rows.wrong(in: look, colors: colors, item: Self.item)
        guard check("the rows are where their heights say", wrong == nil && colors.count >= 14, seen: wrong ?? "\(colors.count) colors known", wanted: "at least 14 colors known") else { return }
        try await change(Self.first + 4, "a row in sight by a little", list, &rows, colors, high: Self.little)
        for (name, id) in Self.changes { try await change(id, name, list, &rows, colors) }

        // Two that were out of sight are higher now. Up to them, point by point known where each row must be.
        for id in [Self.first - 1, Self.far] { try await change(id, to: Self.high, "a row out of sight, for good", list, &rows, colors) }
        var astray: String?, steps = 0
        while astray == nil, steps < 200, !rows.isWhollySeen(Self.far) {
            try scroll(list, by: -Self.low)
            rows.scroll(by: Self.low)
            astray = rows.wrong(in: try await list.look(), colors: colors, item: Self.item)
            steps += 1
        }
        check(
            "scrolled up to them no row jumps, and they are as high as they should be", astray == nil && rows.isWhollySeen(Self.far),
            seen: astray ?? "\(steps) steps, up to Item \(Self.far)", wanted: "every row 40 points further at each step"
        )
    }

    // MARK: Held

    private func checkHeightsWhileHeld() async throws {
        var (list, rows, colors) = try await shown()
        let pointer = try await hold(list, rows, colors)
        try await change(Self.first + 4, "held: a row in sight by a little", list, &rows, colors, pointer, high: Self.little)
        for (name, id) in Self.changes { try await change(id, "held: \(name)", list, &rows, colors, pointer) }
        // The place under the pointer is another one when it stays so.
        try await change(Self.first + 4, to: Self.high, "held: a row in sight, for good", list, &rows, colors, pointer)
        try await letGo(list, rows, colors, at: pointer, "a drop after that")
    }

    private func checkHeightOfTheHeldItem() async throws {
        var (list, rows, colors) = try await shown()
        let pointer = try await hold(list, rows, colors)
        try await change(Self.item, "held: its own row", list, &rows, colors, pointer)
        try await change(Self.item, to: Self.high, "held: its own row, for good", list, &rows, colors, pointer)
        try await letGo(list, rows, colors, at: pointer, "a drop of the item that is higher now")
    }

    /// The app animates the change. At the end of each turn there is one height between the two that explains all that
    /// is drawn: where each row is, and the line right between two of them.
    private func checkAnimatedHeightWhileHeld() async throws {
        var (list, rows, colors) = try await shown()
        let pointer = try await hold(list, rows, colors), id = Self.first + 4
        var looks: [CheckList.Look] = []
        list.turnEnded = { [weak list] in if let look = list?.read() { looks.append(look) } }
        defer { list.turnEnded = nil }
        let isThere = withAnimation(.linear(duration: 0.4)) { list.model.setHeight(Self.high, of: id) }
        guard isThere else { throw RunFailure("there is no item \(id)") }
        let isStill = try await list.isStill(for: 0.8)
        list.turnEnded = nil
        var height = Self.low, between: Set<CGFloat> = [], wrong: String?
        for (number, look) in looks.enumerated() where wrong == nil {
            // It only grows, and a look is right to a point.
            let found = stride(from: max(Self.low, height - 1), through: Self.high, by: 0.5).first { height in
                var drawn = rows
                drawn.setHeight(height, of: id)
                return drawn.wrong(in: look, colors: colors, item: Self.item, pointer: pointer) == nil
            }
            if let found {
                height = found
                if found > Self.low + 1, found < Self.high - 1 { between.insert(found) }
            } else {
                var drawn = rows
                drawn.setHeight(height, of: id)
                wrong = "turn \(number + 1) of \(looks.count), \(height) high in the one before: \(drawn.wrong(in: look, colors: colors, item: Self.item, pointer: pointer) ?? "")"
            }
        }
        rows.setHeight(Self.high, of: id)
        let last = looks.last.flatMap { rows.wrong(in: $0, colors: colors, item: Self.item, pointer: pointer) }
        check(
            "held: a row in sight grows in an animation", isStill && wrong == nil && last == nil && between.count >= 3,
            seen: wrong ?? last ?? "\(isStill ? "" : "the list still moves, ")right at the end of each of \(looks.count) turns, \(between.count) heights between",
            wanted: "in every turn the line right between two rows as they are drawn, 3 heights between at least"
        )
        try await letGo(list, rows, colors, at: pointer, "a drop after the animation")
    }

    /// Holds the marked item over the upper half of a row below it.
    private func hold(_ list: CheckList, _ rows: HeightRows, _ colors: [Int: CheckList.Paint]) async throws -> CGPoint {
        guard let own = rows.seen.first(where: { $0.id == Self.item }), let below = rows.seen.first(where: { $0.id == Self.item + 10 }) else { throw RunFailure("the rows are not in sight") }
        let pointer = CGPoint(x: 40, y: below.top + 4)
        list.model.calls = []
        try await list.hand.drag(from: CGPoint(x: 40, y: own.top + 20), to: pointer)
        let (look, count) = try await list.look(heldAt: pointer), wrong = rows.wrong(in: look, colors: colors, item: Self.item, pointer: pointer)
        check("held: every row stands where it stood", wrong == nil, seen: wrong ?? "all, in look \(count)", wanted: "the line at \(rows.line(at: pointer.y) ?? -1), nothing else changed")
        return pointer
    }

    private func letGo(_ list: CheckList, _ rows: HeightRows, _ colors: [Int: CheckList.Paint], at pointer: CGPoint, _ name: String) async throws {
        let before = rows.before(at: pointer.y), was = rows.id(under: pointer.y)
        var looks: [CheckList.Look] = []
        // From the turn in which the app is told of the move.
        list.turnEnded = { [weak list] in if let list, !list.model.calls.isEmpty, let look = list.read() { looks.append(look) } }
        defer { list.turnEnded = nil }
        _ = try await list.hand.letGo(at: pointer)
        guard try await check("\(name): the app is told once", within: 2, wanted: "1", { list.model.calls.count == 1 }, seen: { "\(list.model.calls.count)" }) else { return }
        let call = list.model.calls[0]
        check("\(name): it goes where the line was", call.item == Self.item && call.before == before, seen: "Item \(call.item) before \(call.before ?? -1)", wanted: "Item \(Self.item) before \(before ?? -1), at Item \(was ?? -1)")
        try await RunApp.wait("the turn of the drop is read", limit: 2) { !looks.isEmpty }
        // It was in sight, so what is above it stays.
        let new = rows.with(list.model.long[0].items)
        let first = new.wrong(in: looks[0], colors: colors, item: Self.item)
        check("\(name): in the turn in which the app is told every row is in its place", first == nil, seen: first ?? "all", wanted: "all, no line")
        let isStill = try await list.isStill(for: 0.5), wrong = firstWrong(in: looks, new, colors)
        check(
            "\(name): nothing changes in the 0.5 s after that", isStill && wrong == nil && list.model.calls.count == 1,
            seen: wrong ?? "\(isStill ? "nothing" : "the list still moves"), in \(looks.count) turns, \(list.model.calls.count) move", wanted: "nothing, 1 move"
        )
    }

    // MARK: One change

    /// Higher, and lower again.
    private func change(_ id: Int, _ name: String, _ list: CheckList, _ rows: inout HeightRows, _ colors: [Int: CheckList.Paint], _ pointer: CGPoint? = nil, high: CGFloat = high) async throws {
        try await change(id, to: high, "\(name) gets higher", list, &rows, colors, pointer)
        try await change(id, to: Self.low, "\(name) gets lower", list, &rows, colors, pointer)
    }

    /// Looks at what is drawn at the end of each turn of the main thread from the change on, until the list stood still
    /// for a while.
    private func change(_ id: Int, to height: CGFloat, _ name: String, _ list: CheckList, _ rows: inout HeightRows, _ colors: [Int: CheckList.Paint], _ pointer: CGPoint? = nil) async throws {
        rows.setHeight(height, of: id)
        var looks: [CheckList.Look] = []
        list.turnEnded = { [weak list] in if let look = list?.read() { looks.append(look) } }
        defer { list.turnEnded = nil }
        guard list.model.setHeight(height, of: id) else { throw RunFailure("there is no item \(id)") }
        let isStill = try await list.isStill()
        let wrong = firstWrong(in: looks, rows, colors, pointer)
        check(
            name, isStill && wrong == nil && !looks.isEmpty, seen: wrong ?? "\(isStill ? "" : "the list still moves, ")right at the end of each of \(looks.count) turns",
            wanted: "every row where the heights say, from the first turn on"
        )
    }

    private func firstWrong(in looks: [CheckList.Look], _ rows: HeightRows, _ colors: [Int: CheckList.Paint], _ pointer: CGPoint? = nil) -> String? {
        looks.lazy.enumerated().compactMap { number, look in
            rows.wrong(in: look, colors: colors, item: Self.item, pointer: pointer).map { "turn \(number + 1) of \(looks.count): \($0)" }
        }.first
    }
}

/// Where the rows of a list are seen, worked out from their heights and the place of one of them.
///
/// Rows out of sight may change as they like: what is seen stays. In sight the ones below move by the difference.
nonisolated struct HeightRows {
    struct Row: Equatable {
        let id: Int
        let top: CGFloat, bottom: CGFloat
    }

    private(set) var items: [DemoItem]
    /// The place in `items` of the first row that is seen, and its upper edge.
    private var anchor: Int
    private var top: CGFloat
    private let height: CGFloat

    /// - Parameters:
    ///   - anchor: an item that is seen.
    ///   - top: its upper edge.
    ///   - height: of the list.
    init(items: [DemoItem], anchor: Int, top: CGFloat, height: CGFloat = CheckList.size.height) {
        self.items = items
        self.anchor = items.firstIndex { $0.id == anchor } ?? 0
        self.top = top
        self.height = height
        findFirst()
    }

    private mutating func findFirst() {
        while anchor > 0, top > 0 { anchor -= 1; top -= items[anchor].height }
        while anchor + 1 < items.count, top + items[anchor].height <= 0 { top += items[anchor].height; anchor += 1 }
    }

    var seen: [Row] {
        var all: [Row] = [], y = top
        for item in items[anchor...] {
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
        if index == anchor, top + new <= 0 { top += items[index].height - new }
        items[index].height = new
        findFirst()
    }

    /// - Parameter points: how far down the rows go.
    mutating func scroll(by points: CGFloat) {
        top += points
        findFirst()
    }

    /// The same first row, with the others in a new order.
    func with(_ items: [DemoItem]) -> Self { Self(items: items, anchor: self.items[anchor].id, top: top, height: height) }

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
    func colors(in look: CheckList.Look, but item: Int) -> [Int: CheckList.Paint] {
        var all: [Int: CheckList.Paint] = [:]
        for row in seen where row.id != item {
            let middle = Int((max(0, row.top) + min(height, row.bottom)) / 2)
            if look.colors.all.indices.contains(middle) { all[row.id % Self.hues] = look.colors.all[middle] }
        }
        return all
    }

    /// The first thing that is not where it belongs.
    /// - Parameters:
    ///   - colors: of the rows, by their hue. A row whose color is not known is not looked at.
    ///   - item: the marked one.
    ///   - pointer: where that is held, 20 points below its upper edge. `nil`: nothing is held.
    /// - Returns: `nil`: all is right, or off by one point at most. The list may stand between two pixels.
    func wrong(in look: CheckList.Look, colors: [Int: CheckList.Paint], item: Int, pointer: CGPoint? = nil) -> String? {
        let line = pointer.flatMap { self.line(at: $0.y) }
        if let line {
            guard let now = look.line, abs(now - line) <= 2 else { return "the line at \(look.line.map { "\($0)" } ?? "none"), not \(line)" }
        } else if look.line != nil || !look.areas.isEmpty { return "a line or a background that should be gone" }
        if let pointer, !CheckList.isPicture(look, at: pointer) { return "the picture not at \(pointer.y): \(look.marked.map { "\($0.top) to \($0.bottom)" })" }
        let own = seen.filter { $0.id == item }.map { PixelRange(top: Int(max(0, $0.top)), bottom: Int(min(height, $0.bottom)) - 1) }
        func isLike(_ seen: [PixelRange]) -> Bool {
            seen.count == own.count && zip(seen, own).allSatisfy { abs($0.top - $1.top) <= 1 && abs($0.bottom - $1.bottom) <= 1 }
        }
        let isOwn = pointer == nil ? isLike(look.marked) && look.dimmed.isEmpty : isLike(look.dimmed)
        guard isOwn else { return "the item at \((pointer == nil ? look.marked : look.dimmed).map { "\($0.top) to \($0.bottom)" }), not \(own.map { "\($0.top) to \($0.bottom)" })" }
        for row in seen where row.id != item {
            guard let color = colors[row.id % Self.hues] else { continue }
            // A row may lie between two pixels, so its first and its last one say nothing.
            let first = Int(max(0, row.top)) + 1, end = Int(min(height, row.bottom)) - 1
            for y in first..<max(first, end) {
                // The picture and the line are drawn above the rows.
                if let pointer, abs(CGFloat(y) - pointer.y) <= 22 { continue }
                if let line, abs(CGFloat(y) - line) <= 3 { continue }
                guard look.colors.all.indices.contains(y), look.colors.all[y].isLike(color) else { return "another row at \(y), where Item \(row.id) belongs, \(Int(row.top)) to \(Int(row.bottom) - 1)" }
            }
        }
        return nil
    }
}
