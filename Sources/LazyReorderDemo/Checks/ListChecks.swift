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
    private static let grabOffset = CGSize(width: 30, height: 20)

    private func show(_ id: String, marked: Int, takesItems: Bool? = nil) async throws -> TwoListsWindow {
        guard let demoCase = DemoCase.all.first(where: { $0.id == id }) else { throw RunFailure("there is no case \(id)") }
        var look = demoCase.look, lists = demoCase.lists
        look.hasPulse = false
        if let takesItems { for index in lists.secondList.indices { lists.secondList[index].takesItems = takesItems } }
        let both = TwoListsWindow(try await show(lists, marked: marked, look: look, size: TwoListsWindow.size))
        guard both.frames.count == 2 else { throw RunFailure("there are \(both.frames.count) lists, not 2") }
        return both
    }

    /// Where a row of a list with one heading stands while the list is at its start.
    private func rowFrame(_ index: Int, _ list: Int, _ both: TwoListsWindow) -> CGRect {
        CGRect(x: both.frames[list].minX, y: DemoGroup.headingHeight + CGFloat(index) * 40, width: both.frames[list].width, height: 40)
    }

    private func grab(_ row: CGRect) -> CGPoint { CGPoint(x: row.minX + Self.grabOffset.width, y: row.minY + Self.grabOffset.height) }

    /// Waits for a snapshot that is as it should be, and says what the last one was.
    @discardableResult private func check(_ name: String, _ both: TwoListsWindow, wanted: String, _ isRight: (TwoListsWindow.TwoListsSnapshot) -> Bool) async throws -> Bool {
        let snapshot = try await both.snapshot(until: isRight)
        return check(name, isRight(snapshot), seen: snapshot.words, wanted: wanted)
    }

    // MARK: Across

    /// The narrow item from the right list slowly to the left one, and back.
    private func checkCrossing() async throws {
        let both = try await show("widths", marked: 102), firstFrame = both.frames[0], secondFrame = both.frames[1], mouse = both.list.mouse
        let start = rowFrame(2, 1, both), goal = CGPoint(x: 200, y: rowFrame(4, 0, both).minY + 8)
        try await mouse.pressAndDrag(from: grab(start), to: grab(start).applying(.init(translationX: 6, y: 90)))
        try await check("held in the right list: only that one has a line", both, wanted: "a line on the right") { $0.lines[1] != nil && $0.lines[0] == nil && $0.marked != nil }

        both.startRecording()
        try await mouse.continueDrag(to: goal)
        try await check("held in the left list: only that one has a line", both, wanted: "a line at \(rowFrame(4, 0, both).minY) on the left") {
            $0.lines[1] == nil && $0.lines[0].map { abs($0.midY - rowFrame(4, 0, both).minY) <= 1.5 && $0.width >= firstFrame.width - 4 } ?? false
        }
        checkFramesWhileCrossing("from the right list to the left one", both, size: start.size)
        let between = CGPoint(x: (firstFrame.maxX + secondFrame.minX) / 2, y: goal.y)
        try await mouse.continueDrag(to: between)
        try await check("between the lists there is no line", both, wanted: "no line, the picture at the pointer") {
            $0.lines == [nil, nil] && $0.marked.map { abs($0.minX + Self.grabOffset.width - between.x) <= 2 } ?? false
        }
        try await mouse.continueDrag(to: goal)
        try await check("back over the left list there is one", both, wanted: "a line on the left") { $0.lines[0] != nil && $0.lines[1] == nil }

        try await releaseAndCheck(both, 102, at: goal, group: 0, before: 4, "a drop in the left list", old: 1, new: rowFrame(4, 0, both))
        // And back, as wide as the left list by now.
        let wide = rowFrame(4, 0, both), back = CGPoint(x: secondFrame.minX + 100, y: rowFrame(1, 1, both).minY + 8)
        try await mouse.pressAndDrag(from: grab(wide), to: grab(wide).applying(.init(translationX: 6, y: 90)))
        try await check("held in the left list, as wide as that", both, wanted: "a line on the left") { both.isWhole($0, size: wide.size) && $0.lines[0] != nil && $0.lines[1] == nil }
        both.startRecording()
        try await mouse.continueDrag(to: back)
        try await check("held in the right list again", both, wanted: "a line on the right") { $0.lines[1] != nil && $0.lines[0] == nil }
        checkFramesWhileCrossing("from the left list to the right one", both, size: wide.size)
        try await releaseAndCheck(both, 102, at: back, group: 1, before: 101, "a drop in the right list", old: 0, new: rowFrame(1, 1, both))
    }

    /// What was recorded while an item went from one list to the other.
    private func checkFramesWhileCrossing(_ name: String, _ both: TwoListsWindow, size: CGSize) {
        let firstFrame = both.frames[0], secondFrame = both.frames[1]
        let snapshots = both.stopRecording(), held = snapshots.filter { $0.marked != nil }
        let over = held.filter { $0.marked.map { $0.minX < firstFrame.maxX - 5 && $0.maxX > secondFrame.minX + 5 } ?? false }
        let cut = held.filter { !both.isWhole($0, size: size) }
        check(
            "\(name) the picture is whole in every frame", held.count == snapshots.count && cut.isEmpty && over.count >= 8,
            seen: "\(cut.count) cut off of \(held.count) of \(snapshots.count), \(over.count) of them over both lists\(cut.first.map { ", the first: \($0.words)" } ?? "")",
            wanted: "none cut off, at least 8 over both lists"
        )
        // The pointer is where it holds the picture.
        let wrong = held.filter { snapshot in
            guard let x = snapshot.marked.map({ $0.minX + Self.grabOffset.width }) else { return true }
            // Too near to where the lists meet to say, with a picture on whole pixels.
            guard abs(x - firstFrame.maxX) > 3 else { return snapshot.lines.compactMap(\.self).count > 1 }
            return snapshot.lines[x < firstFrame.maxX ? 1 : 0] != nil
        }
        let sides = (0...1).map { side in held.filter { $0.lines[side] != nil }.count }
        check(
            "\(name) the line is in the list under the pointer in every frame", wrong.isEmpty && sides.allSatisfy { $0 >= 5 },
            seen: "\(wrong.count) wrong\(wrong.first.map { ", the first: \($0.words)" } ?? ""), a line on the left in \(sides[0]), on the right in \(sides[1])", wanted: "none wrong, at least 5 on each side"
        )
    }

    /// Lets go. In the frame before it the item is dimmed in its old list, in the first one after it whole in the new one and nowhere else.
    /// - Parameter new: where its row belongs. When the list scrolls until then: at its lower edge, or higher when all of it is in sight already.
    private func releaseAndCheck(
        _ both: TwoListsWindow, _ item: Int, at point: CGPoint, group: Int, before: Int?, _ name: String, old: Int, new: CGRect, isScrolled: Bool = false,
        beforeRelease: () -> Void = {}
    ) async throws {
        if !isScrolled {
            try await check("\(name): before it the item is in its old list, dimmed", both, wanted: "dimmed in \(TwoListsWindow.sides[old])") { $0.dimmed[old] != nil && $0.dimmed[1 - old] == nil }
        }
        both.forgetFirstFrameAfterDrop()
        let order = both.list.model.lists.secondList[0].items.map(\.id), listBottomY = both.frames[1 - old].maxY
        /// The first row below the line that belongs to this point, with the list scrolled so far.
        func rowIndex(atScrollOffset scrollOffset: CGFloat) -> Int { min(order.count, Int(((point.y + scrollOffset - DemoGroup.headingHeight) / 40).rounded())) }
        if isScrolled {
            both.startRecording()
            _ = try await both.snapshotAfterNextTurn()
        }
        _ = try await both.list.mouse.release(at: point, beforeRelease: beforeRelease)
        guard try await check("\(name): the app is told once", within: 2, wanted: "1", { both.list.model.movesSinceReset.count == 1 }, seen: { "\(both.list.model.movesSinceReset.count)" }) else { return }
        // The drop goes by the frame that was seen. A list that scrolls by itself may have gone on since, one step.
        guard let scrollOffsets = isScrolled ? both.lastRecordedScrollOffsets : both.scrollOffsetsAtMove else { throw RunFailure("\(name): no frame was read before the release") }
        let call = both.list.model.movesSinceReset[0], index = rowIndex(atScrollOffset: scrollOffsets[1 - old])
        let before = isScrolled ? (index < order.count ? order[index] : nil) : before
        check(
            "\(name): it goes there", call.item == item && call.group == group && call.before == before,
            seen: "Item \(call.item) to group \(call.group), before \(call.before.map(String.init) ?? "none")", wanted: "Item \(item) to group \(group), before \(before.map(String.init) ?? "none")"
        )
        try await RunApp.wait("the first frame after the drop is read", limit: 2) { both.firstFrameAfterDrop != nil }
        if isScrolled {
            // Each frame is compared with its own scroll offset.
            let snapshots = both.stopRecording().filter { $0.lines[1 - old] != nil }
            let wrong = snapshots.filter { snapshot in
                let scrollOffset = snapshot.scrollOffsets[1 - old], line = DemoGroup.headingHeight + CGFloat(rowIndex(atScrollOffset: scrollOffset)) * 40 - scrollOffset
                return snapshot.lines[1 - old].map { abs($0.midY - min(line, listBottomY - 1)) > 1.5 } ?? true
            }
            check(
                "\(name): until then the line is right above the row it goes before", !snapshots.isEmpty && wrong.isEmpty,
                seen: "\(wrong.count) wrong of \(snapshots.count)\(wrong.first.map { ", the first: \($0.words)" } ?? "")", wanted: "none wrong, at least 1"
            )
        }
        // Where the row of that place ends in all that the list holds, and where that is seen after the drop: at the lower edge,
        // or higher, when the step since that frame has brought all of it into sight. Then the list has no reason to move.
        let bottom = DemoGroup.headingHeight + CGFloat(index + 1) * 40, end = min(listBottomY, bottom - both.scrollOffsetsAtMove[1 - old])
        func isRight(_ snapshot: TwoListsWindow.TwoListsSnapshot?) -> Bool {
            guard let snapshot, let row = snapshot.marked, snapshot.lines == [nil, nil], snapshot.emptyGroupBackgrounds == [nil, nil], snapshot.dimmed == [nil, nil] else { return false }
            // A picture has whole points only.
            let isAtItsPlace = isScrolled ? abs(bottom - snapshot.scrollOffsets[1 - old] - end) <= 0.6 && abs(row.maxY - end) <= 1 : abs(row.minY - new.minY) <= 1
            return abs(row.minX - new.minX) <= 1 && abs(row.width - new.width) <= 2 && abs(row.height - 40) <= 1 && isAtItsPlace
        }
        let wanted = isScrolled ? "all of it in \(TwoListsWindow.sides[1 - old]), its end at \(end)" : "\(new)"
        check("\(name): the first frame shows it there and nowhere else", isRight(both.firstFrameAfterDrop), seen: both.firstFrameAfterDrop?.words ?? "nothing", wanted: wanted)
        let first = both.firstFrameAfterDrop, isStill = try await both.list.isStill(), last = try await both.snapshotAfterNextTurn()
        check("\(name): nothing changes after that", isStill && isRight(last) && last.marked == first?.marked && last.scrollOffsets == first?.scrollOffsets, seen: last.words, wanted: "as in the first frame")
    }

    // MARK: Scrolling

    /// - Parameter beforeRelease: for a test: runs right before the button goes up at the end.
    func checkScrollingAcross(beforeRelease: (TwoListsWindow) -> Void = { _ in }) async throws {
        let both = try await show("widths", marked: 1), mouse = both.list.mouse, bottomY = TwoListsWindow.size.height - 3
        let points = both.frames.map { CGPoint(x: $0.minX + 60, y: bottomY) }, frameFeed = startFeedingFrames(to: both.list)
        defer { frameFeed?.cancel() }
        try await mouse.pressAndDrag(from: grab(rowFrame(1, 0, both)), to: points[1])
        for (list, name) in [(1, "at the lower edge of the right list"), (0, "then of the left one"), (1, "and of the right one again")] {
            if list != 1 || both.scrollOffsets[1] > 0 { try await mouse.continueDrag(to: points[list]) }
            // From here on the other one must stand: the line tells that the pointer has come.
            guard try await check("\(name): the line is there", both, wanted: "a line in \(TwoListsWindow.sides[list])", { $0.lines[list] != nil && $0.lines[1 - list] == nil }) else { return await mouse.abort() }
            let from = both.scrollOffsets
            _ = try await check("\(name), that one scrolls", within: 4, wanted: "more than 200", { both.scrollOffsets[list] > from[list] + 200 }, seen: { "\(Int(both.scrollOffsets[list] - from[list]))" })
            // It could have: in its own turn it does.
            check("\(name), the other one stands", both.scrollOffsets[1 - list] == from[1 - list], seen: "\(both.scrollOffsets[1 - list] - from[1 - list])", wanted: "0")
        }
        try await releaseAndCheck(both, 1, at: points[1], group: 1, before: nil, "a drop at the edge of the other list", old: 0, new: both.frames[1], isScrolled: true) {
            beforeRelease(both)
        }
    }

    // MARK: Lists that are empty, or refuse

    private func checkEmptyList() async throws {
        let both = try await show("empty-list", marked: 3), whole = both.frames[1], mouse = both.list.mouse, point = CGPoint(x: whole.minX + 80, y: 400)
        try await mouse.pressAndDrag(from: grab(rowFrame(3, 0, both)), to: CGPoint(x: 100, y: 300))
        try await check("before the item comes to the empty list", both, wanted: "no background, a line on the left") { $0.emptyGroupBackgrounds == [nil, nil] && $0.lines[0] != nil }
        try await mouse.continueDrag(to: point)
        try await check("all of the empty list changes its background", both, wanted: "\(whole), no line") {
            $0.lines == [nil, nil] && $0.emptyGroupBackgrounds[0] == nil && $0.emptyGroupBackgrounds[1].map { abs($0.minX - whole.minX) <= 2 && abs($0.maxX - whole.maxX) <= 2 && $0.minY <= 1 && $0.maxY >= whole.maxY - 1 } ?? false
        }
        try await releaseAndCheck(both, 3, at: point, group: 1, before: nil, "a drop in the empty list", old: 0, new: CGRect(x: whole.minX, y: 0, width: whole.width, height: 40))
    }

    /// The same way into a list that takes the item, and into one that does not.
    private func checkRefusingList() async throws {
        for takesItems in [true, false] {
            let both = try await show("refusing-list", marked: 3, takesItems: takesItems), mouse = both.list.mouse
            let start = rowFrame(3, 0, both), point = CGPoint(x: both.frames[1].minX + 80, y: rowFrame(1, 1, both).minY + 8)
            let name = takesItems ? "a list that takes the item" : "a list that refuses it"
            try await mouse.pressAndDrag(from: grab(start), to: CGPoint(x: 100, y: 300))
            try await check("\(name): on the way there is a line on the left", both, wanted: "a line on the left") { $0.lines[0] != nil }
            try await mouse.continueDrag(to: point)
            func isHeld(_ snapshot: TwoListsWindow.TwoListsSnapshot) -> Bool { snapshot.marked.map { abs($0.minX + Self.grabOffset.width - point.x) <= 2 } ?? false }
            if takesItems {
                try await check("\(name) has a line", both, wanted: "a line on the right") { isHeld($0) && $0.lines[1] != nil }
                try await releaseAndCheck(both, 3, at: point, group: 1, before: 101, "a drop in \(name)", old: 0, new: rowFrame(1, 1, both))
                continue
            }
            try await check("\(name) shows nothing", both, wanted: "the picture at the pointer, no line, no background") { isHeld($0) && $0.lines == [nil, nil] && $0.emptyGroupBackgrounds == [nil, nil] }
            let lists = both.list.model.lists
            _ = try await mouse.release(at: point)
            try await check("a drop in \(name): the item is back in its place", both, wanted: "\(start)") {
                $0.dimmed == [nil, nil] && $0.marked.map { abs($0.minX - start.minX) <= 1 && abs($0.minY - start.minY) <= 1 && abs($0.height - 40) <= 1 } ?? false
            }
            _ = try await both.list.isStill()
            check("a drop in \(name): the app is not told", both.list.model.movesSinceReset.isEmpty && both.list.model.lists == lists, seen: "\(both.list.model.movesSinceReset.count) moves", wanted: "0")
        }
    }
}
