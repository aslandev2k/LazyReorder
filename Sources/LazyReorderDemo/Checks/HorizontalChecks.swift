import AppKit
import LazyReorder
import SwiftUI

/// Horizontal lists: the edges, groups, two lists, what cancels a drag and the wheel.
///
/// All places along a list are counted from its start, see `DemoListWindow`: from the left, or from the right.
extension CheckRun {
    func checkHorizontal() async throws {
        try await checkHorizontalShortList()
        try await checkHorizontalFromRightToLeft()
        try await checkHorizontalCutOffCards()
        try await checkHorizontalGroups()
        try await checkHorizontalTwoLists()
        try await checkTrayAndList()
        try await checkHorizontalCancel()
        try await checkHorizontalWheel()
    }

    private static let windowSize = CGSize(width: 640, height: 240)
    private static let cardWidth = DemoHeights.same.height(of: 0)
    private static let item = 5
    private static let nearEnd = windowSize.width - 4, nearStart: CGFloat = 4, pastMiddle: CGFloat = 450
    /// The middle of the first list, from the top.
    private static let firstListMiddle = DemoItem.cardHeight / 2
    /// An empty group with no view of the app's own, as the library shows it.
    private static let emptyGroupLength: CGFloat = 32

    // MARK: Lists and places

    private func cards(_ count: Int, width: CGFloat = cardWidth) -> DemoLists {
        var groups = DemoGroup.sample(items: count, groups: 1, heights: .same)
        for index in groups[0].items.indices { groups[0].items[index].height = width }
        return DemoLists(firstList: groups, secondList: [])
    }

    private func showHorizontal(_ lists: DemoLists, marked: Int = item, isRightToLeft: Bool = false, hasSecondList: Bool = false, hasPinnedHeadings: Bool = false, foldsGroups: Bool = false) async throws -> DemoListWindow {
        let look = DemoLook(
            listAxis: .horizontal, isRightToLeft: isRightToLeft, hasSecondList: hasSecondList, hasPulse: false,
            hasPinnedHeadings: hasPinnedHeadings, foldsGroups: foldsGroups
        )
        return try await show(lists, marked: marked, look: look, size: Self.windowSize)
    }

    /// The point of a list that is so far from its start.
    private func point(_ along: CGFloat, in list: DemoListWindow, fromTop y: CGFloat = firstListMiddle) -> CGPoint {
        CGPoint(x: list.model.look.isRightToLeft ? Self.windowSize.width - along : along, y: y)
    }

    /// The middle of a card of the first group while its list is at its start.
    private func cardMiddle(_ index: Int, width: CGFloat = cardWidth) -> CGFloat { DemoGroup.headingWidth + (CGFloat(index) + 0.5) * width }

    /// Where each heading and card of a list begins, with nothing of it scrolled away.
    private struct CardPlaces {
        var headings: [Int: CGFloat] = [:]
        /// Where the cards of a group begin, or its empty space.
        var cardStarts: [Int: CGFloat] = [:]
        var cards: [Int: CGFloat] = [:]
    }

    /// - Parameter isFolding: a group that can be closed keeps no space while it is empty: its heading takes the item.
    private static func places(of groups: [DemoGroup], isFolding: Bool = false) -> CardPlaces {
        var places = CardPlaces(), x: CGFloat = 0
        for group in groups {
            places.headings[group.id] = x
            x += DemoGroup.headingWidth
            places.cardStarts[group.id] = x
            guard group.isOpen else { continue }
            if group.items.isEmpty, !isFolding { x += emptyGroupLength }
            for item in group.items {
                places.cards[item.id] = x
                x += item.cardWidth
            }
        }
        return places
    }

    /// Where the card of an item is seen. `nil`: out of sight, or in a closed group.
    private func seenCard(_ item: Int, in groups: [DemoGroup], scrollOffset: CGFloat, isFolding: Bool = false) -> PixelRange? {
        guard let x = Self.places(of: groups, isFolding: isFolding).cards[item], let width = groups.flatMap(\.items).first(where: { $0.id == item })?.cardWidth else { return nil }
        let first = Int(max(0, (x - scrollOffset).rounded())), last = Int(min(Self.windowSize.width, (x + width - scrollOffset).rounded())) - 1
        return first <= last ? PixelRange(top: first, bottom: last) : nil
    }

    private func isAbout(_ seen: [PixelRange], _ wanted: PixelRange?) -> Bool {
        guard let wanted else { return seen.isEmpty }
        return seen.count == 1 && abs(seen[0].top - wanted.top) <= 1 && abs(seen[0].bottom - wanted.bottom) <= 1
    }

    /// How many cards of a list of one group come before an item dropped so far from the start of what is seen.
    private func cardsBefore(_ along: CGFloat, scrollOffset: CGFloat, count: Int, width: CGFloat = cardWidth) -> Int {
        min(count, max(0, Int(((along + scrollOffset - DemoGroup.headingWidth) / width + 0.5).rounded(.down))))
    }

    /// Whether the line of a list of one group is where an item dropped there would land.
    private func isLineAcrossRight(_ snapshot: DemoListWindow.WindowSnapshot, at along: CGFloat, count: Int, width: CGFloat = cardWidth) -> Bool {
        let cards = cardsBefore(along, scrollOffset: snapshot.scrollOffset, count: count, width: width)
        let x = DemoGroup.headingWidth + CGFloat(cards) * width - snapshot.scrollOffset
        return snapshot.line.map { abs($0 - min(max(x, 1), Self.windowSize.width - 1)) <= 1.5 } ?? false
    }

    /// Whether the picture of a card taken in its middle is held so far from the start.
    private func isCard(_ snapshot: DemoListWindow.WindowSnapshot, heldAt along: CGFloat, width: CGFloat = cardWidth) -> Bool {
        DemoListWindow.isPicture(snapshot, from: along - width / 2, length: width, within: Self.windowSize.width)
    }

    private func words(_ snapshot: DemoListWindow.WindowSnapshot) -> String {
        "line \(snapshot.line.map { "\($0)" } ?? "none"), marked \(snapshot.marked), dimmed \(snapshot.dimmed)"
    }

    // MARK: Every frame of a drop

    /// Lets go, and reads every frame from then until half a second after: all that are drawn once the release is handled.
    /// - Parameter rows: how far from the top each list is read.
    private func framesAfterRelease(_ list: DemoListWindow, at point: CGPoint, rows: [CGFloat]) async throws -> [[DemoListWindow.WindowSnapshot]] {
        var frames: [[DemoListWindow.WindowSnapshot]] = []
        list.turnEnded = { [weak list] in
            // Until the release is handled the item is still held.
            guard let list, !list.model.isHeld || !list.model.movesSinceReset.isEmpty else { return }
            frames.append(rows.compactMap { list.takeSnapshot(across: $0) })
        }
        defer { list.turnEnded = nil }
        _ = try await list.mouse.release(at: point)
        try await Task.sleep(for: .seconds(DropFrames.observedSeconds))
        _ = try await list.snapshotAfterNextTurn()
        return frames
    }

    /// Lets go and looks at every frame of the drop in a list that is all the window shows: the card of `item` is where
    /// the lists say it is now, and nowhere else, with no line and nothing dimmed, and the list stands still.
    /// - Parameters:
    ///   - wanted: the item the card has to be told before. `.some(nil)`: the end of a group. `nil`: any, for a list that
    ///     scrolled under the pointer.
    ///   - along: where the pointer is, from the start of what is seen. Given: the card has to be seen within its width.
    private func checkDrop(_ name: String, of item: Int, in list: DemoListWindow, at point: CGPoint, before wanted: Int??, group: Int = 0, near along: CGFloat? = nil) async throws {
        let frames = try await framesAfterRelease(list, at: point, rows: [list.sampledY]).compactMap(\.first)
        let moves = list.model.movesSinceReset
        check(
            "\(name): the app is told once, of that card and group", moves.count == 1 && moves.first?.item == item && moves.first?.group == group && (wanted == nil || moves.first?.before == wanted!),
            seen: "told \(moves.count) times, Item \(moves.first?.item ?? -1) into group \(moves.first?.group ?? -1) before \(moves.first?.before ?? -1)",
            wanted: "once, Item \(item) into group \(group) before \((wanted ?? nil) ?? -1)"
        )
        let scrollOffset = frames.first?.scrollOffset ?? 0
        func place(_ scrollOffset: CGFloat) -> PixelRange? { seenCard(item, in: list.model.firstList, scrollOffset: scrollOffset, isFolding: list.model.look.foldsGroups) }
        // Only a closed group hides the card it was given.
        let isHidden = list.model.firstList.first { $0.id == group }?.isOpen == false
        let width = list.model.firstList.flatMap(\.items).first { $0.id == item }?.cardWidth ?? Self.cardWidth
        func isAtPointer(_ seen: [PixelRange]) -> Bool {
            guard let along else { return true }
            return seen.first.map { abs(CGFloat($0.top + $0.bottom + 1) / 2 - along) <= width } ?? false
        }
        let wrong = frames.first {
            let wanted = place($0.scrollOffset)
            return (wanted == nil) != isHidden || !isAbout($0.marked, wanted) || !isAtPointer($0.marked) || $0.line != nil || !$0.dimmed.isEmpty
                || !$0.emptyGroupBackgrounds.isEmpty || abs($0.scrollOffset - scrollOffset) > 0.6
        }
        check(
            "\(name): every frame for half a second shows the card at its new place and nothing else", !frames.isEmpty && wrong == nil,
            seen: wrong.map { "\(words($0)) at \($0.scrollOffset)" } ?? "\(frames.isEmpty ? "no" : "every") frame",
            wanted: "\(String(describing: place(wrong?.scrollOffset ?? scrollOffset))), no line, the list still at \(scrollOffset)"
        )
    }

    // MARK: To both ends of a short list

    func checkHorizontalShortList() async throws {
        let count = 60, list = try await showHorizontal(cards(count)), mouse = list.mouse, order = list.model.firstList[0].items.map(\.id)
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        func at() -> String { "at \(scrollOffset()) of \(list.maxScrollOffset)" }
        func isAtEnd() -> Bool { list.maxScrollOffset > 600 && abs(scrollOffset() - list.maxScrollOffset) < 0.6 }
        let frames = startFeedingFrames(to: list)
        defer { frames?.cancel() }

        try await mouse.pressAndDrag(from: point(cardMiddle(Self.item), in: list), to: point(Self.nearEnd, in: list))
        try await checkWhileItScrolls(list, at: Self.nearEnd, count: count, name: "near the right end")
        guard try await check("held near the right end the list scrolls to its very end", within: 15, wanted: "the end", isAtEnd, seen: at) else { return await mouse.abort() }
        let (end, _) = try await list.snapshot { self.isCard($0, heldAt: Self.nearEnd) && self.isLineAcrossRight($0, at: Self.nearEnd, count: count) }
        check("there the line is after the last card", isLineAcrossRight(end, at: Self.nearEnd, count: count), seen: words(end), wanted: "a line after \(count) cards")

        try await mouse.continueDrag(to: point(Self.nearStart, in: list))
        try await checkWhileItScrolls(list, at: Self.nearStart, count: count, name: "near the left end", isTowardStart: true)
        try await check("and back to its very start", within: 15, wanted: "0", { abs(scrollOffset()) < 0.6 }, seen: at)
        let (start, _) = try await list.snapshot { self.isCard($0, heldAt: Self.nearStart) && self.isLineAcrossRight($0, at: Self.nearStart, count: count) }
        check("there the line is before the first card", isLineAcrossRight(start, at: Self.nearStart, count: count), seen: words(start), wanted: "a line at \(DemoGroup.headingWidth)")
        let own = seenCard(order[Self.item], in: list.model.firstList, scrollOffset: 0)
        check("the card left behind is dimmed when it is back", isAbout(start.dimmed, own), seen: "\(start.dimmed)", wanted: "\(String(describing: own))")

        try await mouse.continueDrag(to: point(Self.nearEnd, in: list))
        try await check("to the end once more", within: 15, wanted: "the end", isAtEnd, seen: at)
        _ = try await list.snapshot { self.isLineAcrossRight($0, at: Self.nearEnd, count: count) }
        try await checkDrop("a drop at the right end", of: order[Self.item], in: list, at: point(Self.nearEnd, in: list), before: .some(nil))

        list.model.movesSinceReset = []
        try await mouse.pressAndDrag(from: point(Self.windowSize.width - Self.cardWidth / 2, in: list), to: point(Self.nearStart, in: list))
        try await check("the last card is taken to the start", within: 15, wanted: "0", { abs(scrollOffset()) < 0.6 }, seen: at)
        _ = try await list.snapshot { self.isLineAcrossRight($0, at: Self.nearStart, count: count) }
        try await checkDrop("a drop at the left end", of: order[Self.item], in: list, at: point(Self.nearStart, in: list), before: order[0])
    }

    /// The pointer stands still, the list does not.
    private func checkWhileItScrolls(_ list: DemoListWindow, at along: CGFloat, count: Int, width: CGFloat = cardWidth, name: String, isTowardStart: Bool = false) async throws {
        let ownCardEnd = DemoGroup.headingWidth + CGFloat(Self.item + 1) * width
        // Toward the end until the card left behind is out of sight, and back until it has left the end well behind.
        try await RunApp.wait("the list scrolls by itself", limit: 5) {
            guard let scrollOffset = list.scrollOffset else { return false }
            return isTowardStart ? scrollOffset < list.maxScrollOffset - 100 : scrollOffset > ownCardEnd + 40
        }
        var snapshots: [DemoListWindow.WindowSnapshot] = []
        for _ in 0..<12 {
            snapshots.append(try await list.snapshotAfterNextTurn())
            try await Task.sleep(for: .milliseconds(40))
        }
        let scrollOffsets = snapshots.map(\.scrollOffset)
        check("held \(name) the list goes on under a pointer that stands still", zip(scrollOffsets, scrollOffsets.dropFirst()).allSatisfy { isTowardStart ? $0 > $1 : $0 < $1 }, seen: "\(scrollOffsets)", wanted: "12 places, each further")
        let wrong = snapshots.first { !isLineAcrossRight($0, at: along, count: count, width: width) }
        check("while it scrolls the line is always where the card would land, \(name)", wrong == nil, seen: wrong.map(words) ?? "12 of 12", wanted: "the line between the cards at \(along)")
        let astray = snapshots.first { !isCard($0, heldAt: along, width: width) || !$0.dimmed.isEmpty }
        check("and the picture stays at the pointer, \(name)", astray == nil, seen: astray.map(words) ?? "12 of 12", wanted: "the picture at \(along)")
        let built = snapshots.map(\.builtRows).max() ?? 0
        let fill = Int(Self.windowSize.width / width)
        check("only cards near the visible area are built, \(name)", (fill - 2...40).contains(built), seen: "\(built) of \(list.model.lists.itemCount)", wanted: "\(fill - 2) to 40")
    }

    // MARK: 10,000 cards from right to left

    func checkHorizontalFromRightToLeft() async throws {
        // As wide as the heading. From right to left SwiftUI goes to the start of a list whose items change among views
        // of different widths, also with no library.
        let count = 10_000, width = DemoGroup.headingWidth
        let list = try await showHorizontal(cards(count, width: width), isRightToLeft: true), mouse = list.mouse, order = list.model.firstList[0].items.map(\.id)
        let frames = startFeedingFrames(to: list)
        defer { frames?.cancel() }

        try await mouse.pressAndDrag(from: point(cardMiddle(Self.item, width: width), in: list), to: point(Self.nearEnd, in: list))
        try await checkWhileItScrolls(list, at: Self.nearEnd, count: count, width: width, name: "near the left end, from right to left")
        // The list moves until the button goes up, so no item is named: the card has to be seen at the pointer.
        try await checkDrop("a drop while the list scrolls from right to left", of: order[Self.item], in: list, at: point(Self.nearEnd, in: list), before: nil, near: Self.nearEnd)
        let isStill = try await list.isStill(), scrollOffset = list.scrollOffset ?? -1
        check("after it the list stands still, far from its start", isStill && scrollOffset > width * 6, seen: "at \(scrollOffset)", wanted: "a list that stands still past \(width * 6)")
    }

    // MARK: Drops beside a card that is cut off

    /// At each end: the card is seen, and the list stands about where it did. The button goes up there with no movement
    /// before, so that the list does not scroll by itself and the card is cut off by just this much.
    func checkHorizontalCutOffCards() async throws {
        let cut: CGFloat = 10, index = 106
        let ends = [("left", -cut, Self.nearStart, -8, 0), ("right", Self.windowSize.width - Self.cardWidth + cut, Self.nearEnd, 8, 1)]
        for (name, cutFrom, along, cards, after) in ends {
            let list = try await showHorizontal(self.cards(10_000)), mouse = list.mouse, order = list.model.firstList[0].items.map(\.id)
            let from = cutFrom - CGFloat(cards) * Self.cardWidth
            list.model.markedItem = order[index]
            func scroll(to offset: CGFloat) async throws {
                list.scroll(to: offset)
                guard try await list.isStill() else { throw RunFailure("the list does not stand still") }
            }
            // SwiftUI guesses the widths of what it never built, so the marked card says where the list is.
            try await scroll(to: DemoGroup.headingWidth + CGFloat(index) * Self.cardWidth - from)
            guard let found = try await list.snapshotAfterNextTurn().marked.first else { throw RunFailure("the marked card is not found") }
            try await scroll(to: (list.scrollOffset ?? 0) + CGFloat(found.top) - from)
            let marked = try await list.snapshotAfterNextTurn().marked, scrollOffset = list.scrollOffset ?? -1
            guard marked.count == 1, let card = marked.first, abs(CGFloat(card.top) - from) <= 1 else { throw RunFailure("the marked card is at \(marked), not at \(from)") }
            try await mouse.pressAndDrag(from: point(from + Self.cardWidth / 2, in: list), to: point(from - Self.cardWidth / 2, in: list))
            let frames = try await framesAfterRelease(list, at: point(along, in: list), rows: [list.sampledY]).compactMap(\.first)
            let moves = list.model.movesSinceReset, wanted = order[index + cards + after]
            check("a drop beside a cut off card at the \(name) end goes beside it", moves.count == 1 && moves.first?.before == wanted, seen: "told \(moves.count) times, before \(moves.first?.before ?? -1)", wanted: "once, before \(wanted)")
            let now = list.scrollOffset ?? -1
            check("the list did not jump, at the \(name) end", abs(now - scrollOffset) <= Self.cardWidth + 0.5, seen: "from \(scrollOffset) to \(now)", wanted: "at most \(Self.cardWidth) points")
            let wrong = frames.first { $0.marked.count != 1 || $0.marked[0].height < 8 || $0.marked != frames[0].marked || $0.line != nil || !$0.dimmed.isEmpty }
            check(
                "every frame for half a second shows the card in one place, at the \(name) end", !frames.isEmpty && wrong == nil,
                seen: wrong.map(words) ?? "\(frames.isEmpty ? "no" : "every") frame", wanted: "8 points of it or more at \(frames.first?.marked ?? []), no line, nothing dimmed"
            )
        }
    }

    // MARK: Groups

    /// A group of three cards, an empty one, a closed one and another of three, all in sight.
    private static func groupedCards(_ ids: [Range<Int>], closed: Int? = nil) -> DemoLists {
        DemoLists(firstList: ids.enumerated().map { id, ids in
            DemoGroup(id: id, name: "Group \(id + 1)", items: ids.map { DemoItem(id: $0, height: cardWidth, hue: DemoItem.hue(of: $0)) }, isOpen: id != closed)
        }, secondList: [])
    }

    func checkHorizontalGroups() async throws {
        // Headings that stay in view, and an empty group with a space of its own.
        let open = try await showHorizontal(Self.groupedCards([0..<3, 3..<3, 3..<6]), marked: 1, hasPinnedHeadings: true)
        var places = Self.places(of: open.model.firstList)
        // Over the left half of the second card of the last group.
        let second = (places.cards[4] ?? 0) + 10
        let held = try await hold(in: open, at: second) { $0.line != nil }
        let line = places.cards[4] ?? 0
        check("over a card of another group the line is before it", held.line.map { abs($0 - line) <= 1.5 } == true, seen: words(held), wanted: "a line at \(line)")
        try await checkDrop("a drop into another group", of: 1, in: open, at: point(second, in: open), before: 4, group: 2)

        open.model.markedItem = 2
        places = Self.places(of: open.model.firstList)
        // At its start: held in its middle the picture would hide all of its 32 points.
        let empty = (places.cardStarts[1] ?? 0) + 4
        let overEmpty = try await hold(in: open, at: empty) { !$0.emptyGroupBackgrounds.isEmpty && $0.line == nil }
        check("over an empty group its background changes and there is no line", !overEmpty.emptyGroupBackgrounds.isEmpty && overEmpty.line == nil, seen: "\(words(overEmpty)), \(overEmpty.emptyGroupBackgrounds)", wanted: "a background, no line")
        try await checkDrop("a drop into an empty group", of: 2, in: open, at: point(empty, in: open), before: .some(nil), group: 1)

        // Groups that can be closed: one is, and one is empty. Each takes by its heading.
        let folding = try await showHorizontal(Self.groupedCards([0..<3, 3..<3, 3..<6], closed: 2), marked: 0, hasPinnedHeadings: true, foldsGroups: true)
        for (name, card, group) in [("closed", 0, 2), ("empty", 1, 1)] {
            folding.model.markedItem = card
            places = Self.places(of: folding.model.firstList, isFolding: true)
            let start = places.headings[group] ?? 0, heading = start + DemoGroup.headingWidth - 12
            func isOnHeading(_ range: PixelRange) -> Bool { CGFloat(range.bottom) > start && CGFloat(range.top) < start + DemoGroup.headingWidth }
            let over = try await hold(in: folding, at: heading) { $0.emptyGroupBackgrounds.contains(where: isOnHeading) && $0.line == nil }
            check(
                "over the heading of the \(name) group its background changes and there is no line", over.emptyGroupBackgrounds.contains(where: isOnHeading) && over.line == nil,
                seen: "\(words(over)), \(over.emptyGroupBackgrounds)", wanted: "a background on the heading, no line"
            )
            try await checkDrop("a drop on the heading of the \(name) group", of: card, in: folding, at: point(heading, in: folding), before: .some(nil), group: group)
        }
        let closed = folding.model.firstList[2]
        check("the closed group has its card and is closed again", closed.items.last?.id == 0 && !closed.isOpen, seen: "\(closed.items.map(\.id)), open: \(closed.isOpen)", wanted: "0 last, closed")
    }

    /// Takes the marked card of an open group and holds it so far from the start.
    private func hold(in list: DemoListWindow, at along: CGFloat, until isThere: (DemoListWindow.WindowSnapshot) -> Bool) async throws -> DemoListWindow.WindowSnapshot {
        let places = Self.places(of: list.model.firstList, isFolding: list.model.look.foldsGroups)
        guard let from = places.cards[list.model.markedItem ?? -1] else { throw RunFailure("the card is in no open group") }
        list.model.movesSinceReset = []
        try await list.mouse.pressAndDrag(from: point(from + Self.cardWidth / 2, in: list), to: point(along, in: list))
        return try await list.snapshot { self.isCard($0, heldAt: along) && isThere($0) }.snapshot
    }

    // MARK: Two lists

    func checkHorizontalTwoLists() async throws {
        let lists = DemoLists(
            firstList: DemoGroup.sample(items: 3, groups: 1, heights: .same),
            secondList: DemoGroup.sample(items: 20, groups: 1, heights: .same, firstID: 100_000)
        )
        let list = try await showHorizontal(lists, marked: 1, hasSecondList: true), mouse = list.mouse
        let secondList = DemoItem.cardHeight + 1
        let rows = [list.sampledY, secondList + list.sampledY], along: CGFloat = 410
        // The pointer on the line between the two lists: half of the picture is in each.
        let between = point(along, in: list, fromTop: DemoItem.cardHeight), inSecond = point(along, in: list, fromTop: secondList + Self.firstListMiddle)
        try await mouse.pressAndDrag(from: point(cardMiddle(1), in: list), to: between)
        let whole = PixelRange(top: Int(between.y - Self.firstListMiddle), bottom: Int(between.y + Self.firstListMiddle) - 1)
        // Beside the middle of the picture: a line could cross it there.
        let x = between.x + 15
        try await check("between the two lists the picture is cut off nowhere", within: 2, wanted: "all of it, \(whole)", { self.isAbout(list.marked(inColumn: x), whole) }, seen: { "\(list.marked(inColumn: x))" })

        try await mouse.continueDrag(to: inSecond)
        let order = lists.secondList[0].items.map(\.id), cards = cardsBefore(along, scrollOffset: 0, count: order.count)
        let wanted = DemoGroup.headingWidth + CGFloat(cards) * Self.cardWidth
        list.sampledY = rows[1]
        let (held, _) = try await list.snapshot { self.isCard($0, heldAt: along) && $0.line != nil }
        check("over the other list the line is in that one, at the pointer", isCard(held, heldAt: along) && held.line.map { abs($0 - wanted) <= 1.5 } == true, seen: words(held), wanted: "the picture at \(along), a line at \(wanted)")

        list.model.movesSinceReset = []
        let frames = try await framesAfterRelease(list, at: inSecond, rows: rows)
        let moves = list.model.movesSinceReset
        check("a drop into the other list is told once, of the place the line showed", moves.count == 1 && moves.first?.before == order[cards], seen: "told \(moves.count) times, before \(moves.first?.before ?? -1)", wanted: "once, before \(order[cards])")
        let place = seenCard(1, in: list.model.secondList, scrollOffset: 0)
        let wrong = frames.first { $0.count != 2 || !$0[0].marked.isEmpty || !isAbout($0[1].marked, place) || $0.contains { $0.line != nil || !$0.dimmed.isEmpty } }
        check(
            "every frame for half a second shows the card in the other list and nowhere else", !frames.isEmpty && wrong == nil,
            seen: wrong.map { $0.map(words).joined(separator: "; ") } ?? "\(frames.isEmpty ? "no" : "every") frame", wanted: "\(String(describing: place)) in the second list"
        )
    }

    // MARK: A tray above a list

    /// One container with a row of cards above a vertical list.
    func checkTrayAndList() async throws {
        let lists = DemoLists(
            firstList: DemoGroup.sample(items: 6, groups: 1, heights: .same),
            secondList: DemoGroup.sample(items: 20, groups: 1, heights: .same, firstID: 100_000)
        )
        let look = DemoLook(hasTray: true, hasPulse: false)
        let list = try await show(lists, marked: 1, look: look), mouse = list.mouse, model = list.model
        let cards = lists.firstList[0].items, rows = lists.secondList[0].items
        // The tray, a line between the two, then the list.
        let listStart = DemoItem.cardHeight + 1, rowHeight = rows[0].height, cardWidth = cards[0].cardWidth
        let card = CGPoint(x: 1.5 * cardWidth, y: Self.firstListMiddle)
        // The upper half of the third row, and the left half of the third card once the second one is gone.
        let inList = CGPoint(x: list.sampledX, y: listStart + 2 * rowHeight + 10), inTray = CGPoint(x: 2 * cardWidth + 8, y: Self.firstListMiddle)

        model.movesSinceReset = []
        try await mouse.pressAndDrag(from: card, to: inList)
        let line = listStart + 2 * rowHeight
        let (held, _) = try await list.snapshot { $0.line != nil }
        check("over the list below the tray the line lies between two rows", held.line.map { abs($0 - line) <= 1.5 } == true, seen: words(held), wanted: "a line at \(line)")
        func told() -> String { "told \(model.movesSinceReset.count) times, before \(model.movesSinceReset.first?.before ?? -1)" }
        _ = try await mouse.release(at: inList)
        try await check(
            "a card of the tray goes into the list, before the row the line was at", within: 2, wanted: "once, before \(rows[2].id)",
            { model.movesSinceReset.count == 1 && model.movesSinceReset.first?.before == rows[2].id }, seen: told
        )

        // The second row of the list, which stayed where it was.
        model.movesSinceReset = []
        try await mouse.pressAndDrag(from: CGPoint(x: list.sampledX, y: listStart + 1.5 * rowHeight), to: inTray)
        _ = try await mouse.release(at: inTray)
        try await check(
            "and a row of the list into the tray, before the card it was let go on", within: 2, wanted: "once, before \(cards[3].id)",
            { model.movesSinceReset.count == 1 && model.movesSinceReset.first?.before == cards[3].id }, seen: told
        )
        let inTrayNow = model.firstList[0].items.map(\.id)
        check("the row is a card of the tray then", inTrayNow.firstIndex(of: rows[1].id) == 2 && inTrayNow.count == cards.count, seen: "\(inTrayNow)", wanted: "third in the tray")
    }

    // MARK: What cancels a drag

    func checkHorizontalCancel() async throws {
        let list = try await showHorizontal(cards(60)), mouse = list.mouse, model = list.model, order = model.firstList[0].items.map(\.id)
        let keys = AppKeyCounter()
        defer { keys.stop() }
        let from = point(cardMiddle(Self.item), in: list), away = point(Self.pastMiddle, in: list)
        func own() -> PixelRange? { seenCard(order[Self.item], in: model.firstList, scrollOffset: 0) }
        func isAsBefore(_ snapshot: DemoListWindow.WindowSnapshot) -> Bool { snapshot.line == nil && snapshot.dimmed.isEmpty && isAbout(snapshot.marked, own()) }
        func hold() async throws -> Bool {
            model.movesSinceReset = []
            try await mouse.pressAndDrag(from: from, to: away)
            let (held, _) = try await list.snapshot { self.isCard($0, heldAt: Self.pastMiddle) && $0.line != nil }
            return check("the card is held before the drag is ended", isCard(held, heldAt: Self.pastMiddle) && held.line != nil && !held.dimmed.isEmpty, seen: words(held), wanted: "the picture, a line and the card dimmed")
        }

        guard try await hold() else { return await mouse.abort() }
        try AppKeyCounter.sendEscape(.keyDown, in: list.window)
        let cancelled = try await list.snapshotAfterNextTurn()
        check("Esc: the next frame shows the list as before", isAsBefore(cancelled), seen: words(cancelled), wanted: "the card at its place, no line, nothing dimmed")
        try AppKeyCounter.sendEscape(.keyUp, in: list.window)
        _ = try await mouse.release(at: away)
        check("and the app is not told of a move", model.movesSinceReset.isEmpty && model.firstList[0].items.map(\.id) == order, seen: "told \(model.movesSinceReset.count) times", wanted: "0")

        guard try await hold() else { return await mouse.abort() }
        let outside = point(Self.pastMiddle, in: list, fromTop: Self.windowSize.height + 30)
        try await mouse.continueDrag(to: outside)
        let frames = try await framesAfterRelease(list, at: outside, rows: [list.sampledY]).compactMap(\.first)
        let wrong = frames.first { !isAsBefore($0) }
        check("a drop outside the window: every frame shows the list as before", !frames.isEmpty && wrong == nil, seen: wrong.map(words) ?? "\(frames.isEmpty ? "no" : "every") frame", wanted: "the card at its place, no line")
        check("and the app is not told of a move either", model.movesSinceReset.isEmpty, seen: "told \(model.movesSinceReset.count) times", wanted: "0")
    }

    // MARK: The wheel

    /// A window beside every screen is scrolled by no wheel event, so a test can't run this one.
    func checkHorizontalWheel() async throws {
        let count = 60, list = try await showHorizontal(cards(count)), mouse = list.mouse, order = list.model.firstList[0].items.map(\.id)
        let over = point(Self.pastMiddle, in: list)
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        func at() -> String { "at \(scrollOffset())" }

        try mouse.wheel(by: 100, at: over, axis: .horizontal)
        guard try await check("with nothing held the wheel scrolls the list", within: 3, wanted: "further than 0", { scrollOffset() > 0 }, seen: at) else { return }
        try mouse.wheel(by: -10_000, at: over, axis: .horizontal)
        try await RunApp.wait("the list is back at its start", limit: 5) { scrollOffset() == 0 }
        guard try await list.isStill() else { throw RunFailure("the list does not stand still after the wheel") }

        try await mouse.pressAndDrag(from: point(cardMiddle(Self.item), in: list), to: over)
        try mouse.wheel(by: 400, at: over, axis: .horizontal)
        guard try await check("the wheel scrolls while a card is held", within: 3, wanted: "past 100", { scrollOffset() > 100 }, seen: at) else { return await mouse.abort() }
        _ = try await list.isStill()
        let (held, _) = try await list.snapshot { self.isCard($0, heldAt: Self.pastMiddle) && self.isLineAcrossRight($0, at: Self.pastMiddle, count: count) }
        check("the line and the picture are at the pointer then", isCard(held, heldAt: Self.pastMiddle) && isLineAcrossRight(held, at: Self.pastMiddle, count: count), seen: words(held), wanted: "both at \(Self.pastMiddle)")
        list.model.movesSinceReset = []
        try await checkDrop("a drop after the wheel", of: order[Self.item], in: list, at: over, before: order[cardsBefore(Self.pastMiddle, scrollOffset: held.scrollOffset, count: count)])
    }
}
