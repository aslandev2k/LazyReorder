import AppKit

/// Items that go from one list to another beside it.
extension CheckRun {
    func checkLists() async throws {
        try await checkCrossing()
        try await checkScrollingAcross()
        try await checkEmptyList()
        try await checkRefusingList()
    }

    /// A heading is 36 high, a row 40. An item is taken here, from the upper left corner of its row.
    private static let grip = CGSize(width: 30, height: 20)

    private func show(_ id: String, marked: Int, takesItems: Bool? = nil) async throws -> BothLists {
        guard let demoCase = DemoCase.all.first(where: { $0.id == id }) else { throw RunFailure("there is no case \(id)") }
        var look = demoCase.look, lists = demoCase.lists
        look.hasPulse = false
        if let takesItems { for index in lists.short.indices { lists.short[index].takesItems = takesItems } }
        let both = BothLists(try await show(lists, marked: marked, look: look, size: BothLists.size))
        guard both.frames.count == 2 else { throw RunFailure("there are \(both.frames.count) lists, not 2") }
        return both
    }

    /// Where a row of a list with one heading stands while the list is at its start.
    private func row(_ index: Int, _ list: Int, _ both: BothLists) -> CGRect {
        CGRect(x: both.frames[list].minX, y: DemoGroup.headingHeight + CGFloat(index) * 40, width: both.frames[list].width, height: 40)
    }

    private func grab(_ row: CGRect) -> CGPoint { CGPoint(x: row.minX + Self.grip.width, y: row.minY + Self.grip.height) }

    /// Waits for a look that is as it should be, and says what the last one was.
    @discardableResult private func check(_ name: String, _ both: BothLists, wanted: String, _ isRight: (BothLists.Look) -> Bool) async throws -> Bool {
        let look = try await both.look(until: isRight)
        return check(name, isRight(look), seen: look.words, wanted: wanted)
    }

    // MARK: Across

    /// The narrow item from the right list slowly to the left one, and back.
    private func checkCrossing() async throws {
        let both = try await show("widths", marked: 102), left = both.frames[0], right = both.frames[1], hand = both.list.hand
        let start = row(2, 1, both), goal = CGPoint(x: 200, y: row(4, 0, both).minY + 8)
        try await hand.drag(from: grab(start), to: grab(start).applying(.init(translationX: 6, y: 90)))
        try await check("held in the right list: only that one has a line", both, wanted: "a line on the right") { $0.lines[1] != nil && $0.lines[0] == nil && $0.marked != nil }

        both.startRecording()
        try await hand.move(to: goal)
        try await check("held in the left list: only that one has a line", both, wanted: "a line at \(row(4, 0, both).minY) on the left") {
            $0.lines[1] == nil && $0.lines[0].map { abs($0.midY - row(4, 0, both).minY) <= 1.5 && $0.width >= left.width - 4 } ?? false
        }
        checkWay("from the right list to the left one", both, size: start.size)
        let between = CGPoint(x: (left.maxX + right.minX) / 2, y: goal.y)
        try await hand.move(to: between)
        try await check("between the lists there is no line", both, wanted: "no line, the picture at the pointer") {
            $0.lines == [nil, nil] && $0.marked.map { abs($0.minX + Self.grip.width - between.x) <= 2 } ?? false
        }
        try await hand.move(to: goal)
        try await check("back over the left list there is one", both, wanted: "a line on the left") { $0.lines[0] != nil && $0.lines[1] == nil }

        try await letGo(both, 102, at: goal, group: 0, before: 4, "a drop in the left list", old: 1, new: row(4, 0, both))
        // And back, as wide as the left list by now.
        let wide = row(4, 0, both), back = CGPoint(x: right.minX + 100, y: row(1, 1, both).minY + 8)
        try await hand.drag(from: grab(wide), to: grab(wide).applying(.init(translationX: 6, y: 90)))
        try await check("held in the left list, as wide as that", both, wanted: "a line on the left") { both.isWhole($0, size: wide.size) && $0.lines[0] != nil && $0.lines[1] == nil }
        both.startRecording()
        try await hand.move(to: back)
        try await check("held in the right list again", both, wanted: "a line on the right") { $0.lines[1] != nil && $0.lines[0] == nil }
        checkWay("from the left list to the right one", both, size: wide.size)
        try await letGo(both, 102, at: back, group: 1, before: 101, "a drop in the right list", old: 0, new: row(1, 1, both))
    }

    /// What was recorded while an item went from one list to the other.
    private func checkWay(_ name: String, _ both: BothLists, size: CGSize) {
        let left = both.frames[0], right = both.frames[1]
        let looks = both.stopRecording(), held = looks.filter { $0.marked != nil }
        let over = held.filter { $0.marked.map { $0.minX < left.maxX - 5 && $0.maxX > right.minX + 5 } ?? false }
        let cut = held.filter { !both.isWhole($0, size: size) }
        check(
            "\(name) the picture is whole in every frame", held.count == looks.count && cut.isEmpty && over.count >= 8,
            seen: "\(cut.count) cut off of \(held.count) of \(looks.count), \(over.count) of them over both lists\(cut.first.map { ", the first: \($0.words)" } ?? "")",
            wanted: "none cut off, at least 8 over both lists"
        )
        // The pointer is where it holds the picture.
        let wrong = held.filter { look in
            guard let x = look.marked.map({ $0.minX + Self.grip.width }) else { return true }
            // Too near to where the lists meet to say, with a picture on whole pixels.
            guard abs(x - left.maxX) > 3 else { return look.lines.compactMap(\.self).count > 1 }
            return look.lines[x < left.maxX ? 1 : 0] != nil
        }
        let sides = (0...1).map { side in held.filter { $0.lines[side] != nil }.count }
        check(
            "\(name) the line is in the list under the pointer in every frame", wrong.isEmpty && sides.allSatisfy { $0 >= 5 },
            seen: "\(wrong.count) wrong\(wrong.first.map { ", the first: \($0.words)" } ?? ""), a line on the left in \(sides[0]), on the right in \(sides[1])", wanted: "none wrong, at least 5 on each side"
        )
    }

    /// Lets go. In the frame before it the item is dimmed in its old list, in the first one after it whole in the new one and nowhere else.
    /// - Parameter new: where its row belongs. When the list scrolls until then: at its lower edge, or higher when all of it is in sight already.
    private func letGo(
        _ both: BothLists, _ item: Int, at point: CGPoint, group: Int, before: Int?, _ name: String, old: Int, new: CGRect, isScrolled: Bool = false,
        beforeRelease: () -> Void = {}
    ) async throws {
        if !isScrolled {
            try await check("\(name): before it the item is in its old list, dimmed", both, wanted: "dimmed in \(BothLists.sides[old])") { $0.dimmed[old] != nil && $0.dimmed[1 - old] == nil }
        }
        both.forgetLanding()
        let order = both.list.model.lists.short[0].items.map(\.id), low = both.frames[1 - old].maxY
        /// The first row below the line that belongs to this point, with the list scrolled so far.
        func next(_ place: CGFloat) -> Int { min(order.count, Int(((point.y + place - DemoGroup.headingHeight) / 40).rounded())) }
        if isScrolled {
            both.startRecording()
            _ = try await both.next()
        }
        _ = try await both.list.hand.letGo(at: point, now: beforeRelease)
        guard try await check("\(name): the app is told once", within: 2, wanted: "1", { both.list.model.calls.count == 1 }, seen: { "\(both.list.model.calls.count)" }) else { return }
        // The drop goes by the frame that was seen. A list that scrolls by itself may have gone on since, one step.
        guard let places = isScrolled ? both.seenPlaces : both.dropPlaces else { throw RunFailure("\(name): no frame was read before the release") }
        let call = both.list.model.calls[0], index = next(places[1 - old])
        let before = isScrolled ? (index < order.count ? order[index] : nil) : before
        check(
            "\(name): it goes there", call.item == item && call.group == group && call.before == before,
            seen: "Item \(call.item) to group \(call.group), before \(call.before.map(String.init) ?? "none")", wanted: "Item \(item) to group \(group), before \(before.map(String.init) ?? "none")"
        )
        try await RunApp.wait("the first frame after the drop is read", limit: 2) { both.landing != nil }
        if isScrolled {
            // Each frame is compared with its own place.
            let looks = both.stopRecording().filter { $0.lines[1 - old] != nil }
            let wrong = looks.filter { look in
                let place = look.places[1 - old], line = DemoGroup.headingHeight + CGFloat(next(place)) * 40 - place
                return look.lines[1 - old].map { abs($0.midY - min(line, low - 1)) > 1.5 } ?? true
            }
            check(
                "\(name): until then the line is right above the row it goes before", !looks.isEmpty && wrong.isEmpty,
                seen: "\(wrong.count) wrong of \(looks.count)\(wrong.first.map { ", the first: \($0.words)" } ?? "")", wanted: "none wrong, at least 1"
            )
        }
        // Where the row of that place ends in all that the list holds, and where that is seen after the drop: at the lower edge,
        // or higher, when the step since that frame has brought all of it into sight. Then the list has no reason to move.
        let bottom = DemoGroup.headingHeight + CGFloat(index + 1) * 40, end = min(low, bottom - both.dropPlaces[1 - old])
        func isRight(_ look: BothLists.Look?) -> Bool {
            guard let look, let row = look.marked, look.lines == [nil, nil], look.areas == [nil, nil], look.dimmed == [nil, nil] else { return false }
            // A picture has whole points only.
            let isAtItsPlace = isScrolled ? abs(bottom - look.places[1 - old] - end) <= 0.6 && abs(row.maxY - end) <= 1 : abs(row.minY - new.minY) <= 1
            return abs(row.minX - new.minX) <= 1 && abs(row.width - new.width) <= 2 && abs(row.height - 40) <= 1 && isAtItsPlace
        }
        let wanted = isScrolled ? "all of it in \(BothLists.sides[1 - old]), its end at \(end)" : "\(new)"
        check("\(name): the first frame shows it there and nowhere else", isRight(both.landing), seen: both.landing?.words ?? "nothing", wanted: wanted)
        let first = both.landing, isStill = try await both.list.isStill(), last = try await both.next()
        check("\(name): nothing changes after that", isStill && isRight(last) && last.marked == first?.marked && last.places == first?.places, seen: last.words, wanted: "as in the first frame")
    }

    // MARK: Scrolling

    /// - Parameter beforeRelease: for a test: runs right before the button goes up at the end.
    func checkScrollingAcross(beforeRelease: (BothLists) -> Void = { _ in }) async throws {
        let both = try await show("widths", marked: 1), hand = both.list.hand, low = BothLists.size.height - 3
        let points = both.frames.map { CGPoint(x: $0.minX + 60, y: low) }, frames = frames(both.list)
        defer { frames?.cancel() }
        try await hand.drag(from: grab(row(1, 0, both)), to: points[1])
        for (list, name) in [(1, "at the lower edge of the right list"), (0, "then of the left one"), (1, "and of the right one again")] {
            if list != 1 || both.places[1] > 0 { try await hand.move(to: points[list]) }
            // From here on the other one must stand: the line tells that the pointer has come.
            guard try await check("\(name): the line is there", both, wanted: "a line in \(BothLists.sides[list])", { $0.lines[list] != nil && $0.lines[1 - list] == nil }) else { return await hand.abort() }
            let from = both.places
            _ = try await check("\(name), that one scrolls", within: 4, wanted: "more than 200", { both.places[list] > from[list] + 200 }, seen: { "\(Int(both.places[list] - from[list]))" })
            // It could have: in its own turn it does.
            check("\(name), the other one stands", both.places[1 - list] == from[1 - list], seen: "\(both.places[1 - list] - from[1 - list])", wanted: "0")
        }
        try await letGo(both, 1, at: points[1], group: 1, before: nil, "a drop at the edge of the other list", old: 0, new: both.frames[1], isScrolled: true) {
            beforeRelease(both)
        }
    }

    // MARK: Lists that are empty, or refuse

    private func checkEmptyList() async throws {
        let both = try await show("empty-list", marked: 3), whole = both.frames[1], hand = both.list.hand, point = CGPoint(x: whole.minX + 80, y: 400)
        try await hand.drag(from: grab(row(3, 0, both)), to: CGPoint(x: 100, y: 300))
        try await check("before the item comes to the empty list", both, wanted: "no background, a line on the left") { $0.areas == [nil, nil] && $0.lines[0] != nil }
        try await hand.move(to: point)
        try await check("all of the empty list changes its background", both, wanted: "\(whole), no line") {
            $0.lines == [nil, nil] && $0.areas[0] == nil && $0.areas[1].map { abs($0.minX - whole.minX) <= 2 && abs($0.maxX - whole.maxX) <= 2 && $0.minY <= 1 && $0.maxY >= whole.maxY - 1 } ?? false
        }
        try await letGo(both, 3, at: point, group: 1, before: nil, "a drop in the empty list", old: 0, new: CGRect(x: whole.minX, y: 0, width: whole.width, height: 40))
    }

    /// The same way into a list that takes the item, and into one that does not.
    private func checkRefusingList() async throws {
        for takesItems in [true, false] {
            let both = try await show("refusing-list", marked: 3, takesItems: takesItems), hand = both.list.hand
            let start = row(3, 0, both), point = CGPoint(x: both.frames[1].minX + 80, y: row(1, 1, both).minY + 8)
            let name = takesItems ? "a list that takes the item" : "a list that refuses it"
            try await hand.drag(from: grab(start), to: CGPoint(x: 100, y: 300))
            try await check("\(name): on the way there is a line on the left", both, wanted: "a line on the left") { $0.lines[0] != nil }
            try await hand.move(to: point)
            func isHeld(_ look: BothLists.Look) -> Bool { look.marked.map { abs($0.minX + Self.grip.width - point.x) <= 2 } ?? false }
            if takesItems {
                try await check("\(name) has a line", both, wanted: "a line on the right") { isHeld($0) && $0.lines[1] != nil }
                try await letGo(both, 3, at: point, group: 1, before: 101, "a drop in \(name)", old: 0, new: row(1, 1, both))
                continue
            }
            try await check("\(name) shows nothing", both, wanted: "the picture at the pointer, no line, no background") { isHeld($0) && $0.lines == [nil, nil] && $0.areas == [nil, nil] }
            let lists = both.list.model.lists
            _ = try await hand.letGo(at: point)
            try await check("a drop in \(name): the item is back in its place", both, wanted: "\(start)") {
                $0.dimmed == [nil, nil] && $0.marked.map { abs($0.minX - start.minX) <= 1 && abs($0.minY - start.minY) <= 1 && abs($0.height - 40) <= 1 } ?? false
            }
            _ = try await both.list.isStill()
            check("a drop in \(name): the app is not told", both.list.model.calls.isEmpty && both.list.model.lists == lists, seen: "\(both.list.model.calls.count) moves", wanted: "0")
        }
    }
}

/// Two lists side by side in one window, and what is seen in both at once. All points are counted from the top left corner.
final class BothLists {
    nonisolated static let size = CGSize(width: 820, height: 640)
    nonisolated static let sides = ["the left list", "the right list"]
    let list: CheckList
    /// Where the lists are seen, from the left.
    let frames: [CGRect]
    /// What was drawn in the turn in which the app was told of the last move.
    private(set) var landing: Look?
    /// How far the lists were scrolled when the app was told of the last move.
    private(set) var dropPlaces: [CGFloat] = [0, 0]
    /// The same in the last frame that was recorded before that. `nil`: none was.
    private(set) var seenPlaces: [CGFloat]?
    private var isRecording = false
    private(set) var recorded: [Look] = []
    private var waiting: CheckedContinuation<Look?, Never>?

    init(_ list: CheckList) {
        self.list = list
        frames = list.scrollers.map { list.frame(of: $0) }
        list.turnEnded = { [weak self] in self?.turnEnded() }
        list.model.called = { [weak self] in if let self { (dropPlaces, seenPlaces) = (places, isRecording ? recorded.last?.places : nil) } }
    }

    var places: [CGFloat] { list.scrollers.map { $0.contentView.bounds.minY } }

    func startRecording() { (isRecording, recorded) = (true, []) }
    func stopRecording() -> [Look] { isRecording = false; return recorded }
    func forgetLanding() { list.model.calls = []; landing = nil }

    private func turnEnded() {
        let hasLanded = landing == nil && !list.model.calls.isEmpty
        guard isRecording || hasLanded || waiting != nil else { return }
        let look = read()
        if hasLanded { landing = look }
        if isRecording, let look { recorded.append(look) }
        waiting?.resume(returning: look)
        waiting = nil
    }

    struct Look: Sendable {
        let places: [CGFloat]
        /// The marked item as it is, in its row or at the pointer.
        let marked: CGRect?
        /// How much of that is painted, from 0 to 1.
        let share: Double
        /// For each list from the left.
        let dimmed: [CGRect?], lines: [CGRect?], areas: [CGRect?]

        var words: String {
            func words(_ all: [CGRect?]) -> String { all.map { $0.map(self.words) ?? "none" }.joined(separator: " | ") }
            return "item \(marked.map(self.words) ?? "none"), dimmed \(words(dimmed)), line \(words(lines)), background \(words(areas)), scrolled \(places.map { "\(Int($0))" }.joined(separator: " | "))"
        }
        private func words(_ frame: CGRect) -> String { "\(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))" }
    }

    /// What is seen at the end of the next turn.
    func next() async throws -> Look {
        let look: Look? = await withCheckedContinuation { done in
            waiting = done
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        guard let look else { throw RunFailure("the window can't be read") }
        return look
    }

    /// Looks until it is right: a movement is only put in the queue of the app, so it may come later.
    /// - Returns: the last look, also when it was not right within the limit.
    func look(limit: Double = 2, until isRight: (Look) -> Bool) async throws -> Look {
        let end = CACurrentMediaTime() + limit
        var look = try await next()
        while !isRight(look), CACurrentMediaTime() < end {
            try await Task.sleep(for: .milliseconds(5))
            look = try await next()
        }
        return look
    }

    /// Whether a held picture has its full size, less what lies outside of the window.
    func isWhole(_ look: Look, size: CGSize) -> Bool {
        guard let seen = look.marked else { return false }
        let width = min(size.width, Self.size.width - seen.minX), height = min(size.height, Self.size.height - seen.minY)
        // The text lies over it, and the line may over its first or last three points.
        return abs(seen.width - width) <= 2 && (height - 3...height + 1).contains(seen.height) && look.share > 0.85
    }

    private struct Box {
        private(set) var count = 0
        private var left = Int.max, top = Int.max, right = -1, bottom = -1
        mutating func add(_ x: Int, _ y: Int) {
            count += 1
            if x < left { left = x }
            if x > right { right = x }
            if y < top { top = y }
            if y > bottom { bottom = y }
        }
        var frame: CGRect? { count == 0 ? nil : CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1) }
    }

    private func read() -> Look? {
        let view = list.view, width = Int(view.bounds.width), height = Int(view.bounds.height)
        guard let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32
        ) else { return nil }
        picture.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: picture)
        guard let data = picture.bitmapData else { return nil }
        let border = Int(frames[1].minX.rounded(.down))
        var marked = Box(), dimmed = [Box(), Box()], lines = [Box(), Box()], areas = [Box(), Box()], inside = 0
        // Every line and every column is looked at, but not each point: the edges are exact, and a turn stays short.
        var y = 0
        while y < height {
            var x = y % 4 == 0 ? 0 : (4 - y % 4)
            let step = y % 8 == 0 ? 1 : 4
            while x < width {
                let pixel = (y * width + x) * 4, red = Int(data[pixel]), green = Int(data[pixel + 1]), blue = Int(data[pixel + 2])
                let mark = min(red, blue) - green, tint = green - max(red, blue), side = x < border ? 0 : 1
                if mark >= 180 { marked.add(x, y); if step == 4 { inside += 1 } } else if mark > 60 { dimmed[side].add(x, y) } else if tint > 90 { lines[side].add(x, y) } else if tint >= 29 { areas[side].add(x, y) }
                x += step
            }
            y += 1
        }
        // A smooth edge of a letter or a line has a few points of another color.
        func frame(_ box: Box, atLeast count: Int) -> CGRect? { box.count >= count ? box.frame : nil }
        let frame = frame(marked, atLeast: 40), all = frame.map { Double($0.width * $0.height) * 7 / 8 / 4 } ?? 1
        return Look(
            places: places, marked: frame, share: min(1, Double(inside) / all),
            dimmed: dimmed.map { self.high($0, 5) }, lines: lines.map { $0.count >= 20 ? $0.frame : nil }, areas: areas.map { self.high($0, 5) }
        )
    }

    /// Only something that has a height: not the edge of a line.
    private func high(_ box: Box, _ height: CGFloat) -> CGRect? { box.count >= 100 ? box.frame.flatMap { $0.height >= height ? $0 : nil } : nil }
}
