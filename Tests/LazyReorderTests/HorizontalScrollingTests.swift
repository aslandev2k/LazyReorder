import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// A card as wide as its item is high in a list from top to bottom, and 100 high. It is red where its item is marked, as one
/// with a field is in the other lists, else white.
struct WideCard: View {
    let item: Item
    let model: ListModel

    var body: some View {
        let _ = model.rowEvaluationCount += 1
        (item.hasField ? Color(red: 1, green: 0, blue: 0) : Color.white).frame(width: item.height, height: 100)
    }
}

struct ScrollingCardList: View {
    let model: ListModel
    let state: DragState<Int, Int>
    var margin: CGFloat = 0
    var layoutDirection = LayoutDirection.leftToRight

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(model.groups) { group in
                    LazyReorderForEach(group.items, in: group.id) { WideCard(item: $0, model: model) }
                }
            }
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), listAxis: .horizontal, showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state
        ))
        .tint(Color(red: 0, green: 1, blue: 0))
        .environment(\.layoutDirection, layoutDirection)
    }
}

/// In the suite of the other lists, so that they take turns. Lists from left to right in a hidden window of 300 by 400,
/// with cards from 150 to 250 high. What the library knows of them is in list space: there `minY` is the left side of a
/// card, and the list is seen from 0 to 300. No display calls for a frame there, so each test makes its own steps.
extension HiddenWindowListTests {
    @Suite struct HorizontalScrollingTests {
        /// The steps at an edge are those of a list from top to bottom.
        private let steps = EdgeScrollInListTests()
        /// On card 5 where all cards are 40 wide.
        private let pointInItem5 = CGPoint(x: 220, y: 200), atRightEdge = CGPoint(x: 297, y: 240), atLeftEdge = CGPoint(x: 3, y: 240)
        private let mixed: (Int) -> CGFloat = { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] }

        private func list(_ count: Int, width: (Int) -> CGFloat = { _ in 40 }, margin: CGFloat = 0, redItemIDs: Set<Int> = [5, 30]) -> HiddenWindowList {
            let model = ListModel([ItemGroup(id: 0, items: (0..<count).map { Item(id: $0, height: width($0), hasField: redItemIDs.contains($0)) })])
            return HiddenWindowList(model) { ScrollingCardList(model: $0, state: $1, margin: margin) }
        }
        private func offset(_ list: HiddenWindowList) -> CGFloat { list.scrollView?.contentView.bounds.minX ?? -1 }
        private func contentWidth(_ list: HiddenWindowList) -> CGFloat { list.scrollView?.documentView?.frame.width ?? 0 }
        private func rows(_ list: HiddenWindowList) -> [Int: CGRect] { list.state.rowRecords.compactMapValues(\.row?.frame) }
        private func seen(_ row: CGRect?) -> CGFloat { row.map { min($0.maxY, 300) - max($0.minY, 0) } ?? -1 }
        private func edges(_ list: HiddenWindowList) throws -> EdgeScroller { try #require(list.state.overlay).edgeScroller }

        /// As a turn of the wheel moves it: with nothing said to the library.
        private func scroll(_ list: HiddenWindowList, to x: CGFloat, isWaitingUntilStill: Bool = true) throws {
            let view = try #require(list.scrollView)
            view.contentView.scroll(to: CGPoint(x: x, y: 0))
            view.reflectScrolledClipView(view.contentView)
            if isWaitingUntilStill { list.waitUntilStill() } else { list.turn() }
        }

        /// Scrolls until a card starts at a place across, also when SwiftUI has guessed the widths before it.
        private func scroll(_ list: HiddenWindowList, until id: Int, startsAt x: CGFloat) throws {
            for _ in 0..<20 where rows(list)[id].map({ abs($0.minY - x) > 0.5 }) ?? true {
                try scroll(list, to: offset(list) + (rows(list)[id].map { $0.minY - x } ?? -200))
            }
            #expect(rows(list)[id]?.minY == x, "card \(id) is at \(rows(list)[id] as Any)")
        }

        /// The red pixels from left to right, above a picture that is held at 240.
        private func redPixels(_ list: HiddenWindowList, of paint: HiddenWindowList.PixelColor = .red) -> [Int] {
            let picture = list.renderedImage()
            return (0..<picture.pixelsWide).filter { HiddenWindowList.color(x: $0, y: 170, of: picture) == paint }
        }

        /// The line the cards on screen ask for, worked out anew.
        private func line(_ list: HiddenWindowList, at point: CGPoint) -> CGRect? {
            DropPlace.findIgnoringEmptyGroups(
                at: ListDirection.rightward.toListSpace(point), in: list.state.containerBoundsInListSpace, rows: list.state.rowRecords.values.compactMap(\.row)
            )?.line
        }

        @Test(arguments: [false, true]) func scrollsToTheVeryEndAndStartUnderAStillPointer(isMixed: Bool) throws {
            let list = list(120, width: isMixed ? mixed : { _ in 40 })
            defer { list.close() }
            list.hold(from: CGPoint(x: isMixed ? 30 : 220, y: 200), at: atRightEdge)
            #expect(try edges(list).isRunning)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(offset(list) > 3_000 && abs(offset(list) - (contentWidth(list) - 300)) < 0.5, "at \(offset(list)) of \(contentWidth(list))")
            #expect(abs((rows(list)[119]?.maxY ?? 0) - 300) < 0.5)
            #expect(try !edges(list).isRunning)

            list.hold(from: pointInItem5, at: atLeftEdge)
            #expect(try edges(list).isRunning)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(offset(list) == 0 && list.state.heldItemID != nil && rows(list)[0]?.minY == 0)
            #expect(try !edges(list).isRunning)
            list.drop(atLeftEdge)
        }

        /// Far down in 10,000 cards, by the library's own scroll and then by one it is not told of, under a still pointer.
        @Test(arguments: [false, true]) func theLineIsRightAndOnlyNearCardsAreBuiltWhileTheListScrolls(isMixed: Bool) throws {
            let list = list(10_000, width: isMixed ? mixed : { _ in 40 })
            defer { list.close() }
            #expect(list.state.rowRecords.count <= 20 && list.model.rowEvaluationCount <= 30, "\(list.model.rowEvaluationCount) before")
            list.hold(from: CGPoint(x: 10, y: 200), at: CGPoint(x: 150, y: 240))
            try scroll(list, to: 90_000)
            list.waitUntilStill(20)
            #expect(list.state.line != nil && list.state.line == line(list, at: CGPoint(x: 150, y: 240)), "under a pointer that stands")
            for (point, sign) in [(atLeftEdge, -1.0), (atRightEdge, 1)] {
                list.hold(from: CGPoint(x: 10, y: 200), at: point)
                var wrong = 0, jumps = 0, most = 0, stepCount = 0, distance = 0.0
                var before = rows(list)
                try steps.runEdgeScroll(list, frames: 400) {
                    let now = rows(list)
                    if list.state.line == nil || list.state.line != line(list, at: point) { wrong += 1 }
                    // The cards that were seen have all moved by the same, and by no more than one step can be.
                    let moved = before.compactMap { id, old in seen(old) > 0 ? now[id].map { old.minY - $0.minY } : nil }
                    let step = moved.first ?? .infinity
                    if moved.contains(where: { abs($0 - step) > 0.6 }) || step * sign < 0 || abs(step) > 31 { jumps += 1 }
                    distance += step
                    most = max(most, list.state.rowRecords.count)
                    stepCount += 1
                    before = now
                }
                #expect(wrong == 0 && jumps == 0 && stepCount == 400, "\(sign): \(wrong) wrong, \(jumps) jumps, \(stepCount) steps")
                #expect(distance * sign > 2_000, "it did scroll: \(distance)")
                #expect(most <= 20, "only cards near the visible area are built: \(most)")
            }
            #expect(list.state.heldItemID == 0 && list.model.moves.isEmpty)
            list.model.rowEvaluationCount = 0
            list.drop(CGPoint(x: 150, y: 240))
            list.waitUntilStill(10)
            #expect(list.model.moves.count == 1)
            #expect(list.state.rowRecords.count <= 20 && list.model.rowEvaluationCount <= 40, "\(list.state.rowRecords.count) built, \(list.model.rowEvaluationCount) evaluated after the drop")
        }

        /// The pointer stands still, the card of the item is taken down and comes back.
        @Test func thePictureStaysAndTheCardComesBackDimmed() throws {
            let list = list(200)
            defer { list.close() }
            list.hold(from: pointInItem5, at: atRightEdge)
            let picture = try #require(list.state.overlay?.shownPictureLayer), corner = picture.frame.origin
            try steps.runEdgeScroll(list, frames: 240)
            #expect(list.state.rowRecords[5] == nil && list.state.heldItemID == 5 && offset(list) > 1_000)
            #expect(list.state.overlay?.shownPictureLayer === picture && picture.frame.origin == corner)
            list.hold(from: pointInItem5, at: atLeftEdge)
            try steps.runEdgeScroll(list, frames: 1_000)
            #expect(offset(list) == 0 && redPixels(list, of: .dimmedRed) == Array(200..<240) && redPixels(list).isEmpty)
            list.drop(atLeftEdge)
            list.waitUntilStill()
            #expect(redPixels(list) == Array(0..<40) && list.model.moves == [MoveEnd(itemID: 5, groupID: 0, nextItemID: 0)])
        }

        /// At the right edge with the item's own card left of the view, and at the left one with it right of it. The card that
        /// is taken is the red one: the first picture shows it. No card has gone further than by the item, unless it had to so that the item
        /// is seen.
        @Test(arguments: [true, false], [false, true]) func aDropAtTheEdgeIsSeenAtOnce(isAtRightEdge: Bool, isMixed: Bool) throws {
            let width = isMixed ? mixed : { _ in 40 }, point = isAtRightEdge ? atRightEdge : atLeftEdge
            var wrong: [String] = []
            for frames in stride(from: 130, through: 290, by: 20) {
                let list = list(10_000, width: width, redItemIDs: [])
                defer { list.close() }
                if !isAtRightEdge { try scroll(list, to: 6_000) }
                let taken = try #require(rows(list).filter { $0.value.minY > 100 }.min { $0.value.minY < $1.value.minY })
                list.model.groups[0].items[taken.key].hasField = true
                list.waitUntilStill()
                let from = CGPoint(x: taken.value.midY, y: 200)
                list.hold(from: from, at: point)
                let item = try #require(list.state.heldItemID)
                try steps.runEdgeScroll(list, frames: frames)
                list.hold(from: from, at: point)
                let before = rows(list).filter { seen($0.value) > 0 }
                #expect(rows(list)[item] == nil, "its own card is out of sight")
                list.drop(point)
                list.turn()
                let after = rows(list), row = after[item]
                if seen(row) < 8 { wrong.append("\(frames) frames: the item is at \(row as Any)") }
                let shifts = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
                let further = shifts.filter { shift in ![0, -width(item), width(item)].contains { abs(shift - $0) <= 1 } }
                let isAtEnd = row.map { abs($0.minY) <= 1 || abs($0.maxY - 300) <= 1 } ?? false
                if shifts.isEmpty || !further.isEmpty && !isAtEnd { wrong.append("\(frames) frames: item at \(row as Any), others by \(Set(further))") }
                if let row {
                    // A pixel that the card only partly covers may or may not count.
                    // Nothing of a card out of sight is expected: that it is not seen is said above.
                    let red = Set(redPixels(list)), from = max(row.minY, 0), to = max(from, min(row.maxY, 300)), first = Int(from.rounded(.up))
                    let whole = first ..< max(first, Int(to.rounded(.down))), touched = Int(from.rounded(.down)) ..< Int(to.rounded(.up))
                    #expect(red.isSuperset(of: whole) && red.isSubset(of: touched), "\(frames) frames: the card is at \(row), red at \(red.sorted())")
                }
                list.waitUntilStill(10)
                if rows(list)[item] != row { wrong.append("\(frames) frames: moves later") }
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }

        /// Every fourth cut of a card, with the item's own card in view, left of it or right of it. The list stands: also in
        /// a gap right at the edge, where SwiftUI would keep the item still and move the list by some cards.
        @Test(arguments: [true, false], [0, -1_200, 1_200] as [CGFloat]) func aDropBesideACutOffCardLeavesTheListWhereItStood(isAtRightEdge: Bool, ownCardAt: CGFloat) throws {
            let point = isAtRightEdge ? atRightEdge : atLeftEdge
            let list = list(10_000)
            defer { list.close() }
            var wrong: [String] = []
            for cut in stride(from: 1, through: 37, by: 4) as StrideThrough<CGFloat> {
                let dropOffset = 6_000 + cut
                try scroll(list, to: dropOffset + ownCardAt)
                let taken = try #require(rows(list).values.filter { $0.midY > 100 }.min { $0.minY < $1.minY })
                let from = CGPoint(x: taken.midY, y: 200)
                list.hold(from: from, at: point)
                let item = try #require(list.state.heldItemID)
                try scroll(list, to: dropOffset)
                list.hold(from: from, at: point)
                let before = rows(list).filter { $0.key != item && seen($0.value) > 0 }
                list.drop(point)
                list.turn()
                let after = rows(list), row = after[item]
                let shifts = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
                let further = shifts.filter { shift in ![0, -40, 40].contains { abs(shift - $0) <= 1 } }
                let isWhole = row.map { abs(isAtRightEdge ? $0.maxY - 300 : $0.minY) <= 1 } ?? false
                if seen(row) < 8 || shifts.isEmpty || !further.isEmpty && !isWhole { wrong.append("cut \(cut): \(row as Any), others by \(Set(further))") }
                list.waitUntilStill(10)
                if rows(list)[item] != row { wrong.append("cut \(cut): moves later") }
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }

        /// Card 10 is twice as wide as what is seen. The item goes right of it while its end is out of sight, or left of it
        /// while its start is: the list scrolls in that same frame, just far enough to show all of the item.
        @Test(arguments: [true, false]) func besideACardWiderThanTheViewTheListScrollsByTheLeastThatShowsTheItem(isAtRightEdge: Bool) throws {
            let list = list(40, width: { $0 == 10 ? 600 : 40 })
            defer { list.close() }
            let item = isAtRightEdge ? 5 : 30
            // In steps: SwiftUI guesses the width of a card it has not built.
            if !isAtRightEdge { for x in [400, 800, 1_200, 1_560] as [CGFloat] { try scroll(list, to: x) } }
            let taken = try #require(rows(list)[item])
            let from = CGPoint(x: taken.midY, y: 200), point = isAtRightEdge ? atRightEdge : atLeftEdge
            list.hold(from: from, at: CGPoint(x: 150, y: 240))
            #expect(list.state.heldItemID == item)
            // Card 10 from -250 to 350, or from -50 to 550.
            if isAtRightEdge { try scroll(list, to: 650) }
            try scroll(list, until: 10, startsAt: isAtRightEdge ? -250 : -50)
            list.hold(from: from, at: point)
            list.drop(point)
            list.turn()
            #expect(rows(list)[item] == CGRect(x: 150, y: isAtRightEdge ? 260 : 0, width: 100, height: 40))
            #expect(rows(list)[10]?.minY == (isAtRightEdge ? -340 : 40))
            #expect(redPixels(list) == Array(isAtRightEdge ? 260..<300 : 0..<40))
            list.waitUntilStill(10)
            #expect(rows(list)[item]?.minY == (isAtRightEdge ? 260 : 0))
        }

        /// A card twice as wide as what is seen is held while the list scrolls far, and dropped there.
        @Test func aCardWiderThanTheViewIsSeenWhereItIsDropped() throws {
            let list = list(200, width: { $0 == 5 ? 600 : 40 })
            defer { list.close() }
            list.hold(from: pointInItem5, at: atRightEdge)
            #expect(list.state.heldItemID == 5)
            try steps.runEdgeScroll(list, frames: 300)
            list.hold(from: pointInItem5, at: CGPoint(x: 150, y: 240))
            let before = rows(list).filter { seen($0.value) > 0 }, position = offset(list)
            #expect(position > 1_500 && list.state.line != nil)
            list.drop(CGPoint(x: 150, y: 240))
            list.turn()
            #expect(seen(rows(list)[5]) >= 8 && rows(list)[5]?.width == 100 && rows(list)[5]?.height == 600, "\(rows(list)[5] as Any)")
            #expect(before.contains { id, old in rows(list)[id].map { abs($0.minY - old.minY) <= 1 } ?? false }, "a card of the place stands")
        }

        /// Cards are seen in the margins too: a press takes one there, and held there it is as at the edge of the cards
        /// beside it.
        @Test func theMarginsAtTheSidesBelongToTheList() throws {
            let list = list(60, margin: 20)
            defer { list.close() }
            #expect(list.state.rowRecords[0]?.row?.viewport == CGRect(x: 0, y: 20, width: 400, height: 260))
            // Card 0 from -10 to 30.
            try scroll(list, to: 10)
            list.hold(from: CGPoint(x: 5, y: 200), at: CGPoint(x: 5, y: 240))
            #expect(list.state.heldItemID == 0, "taken in the margin")
            list.drop(CGPoint(x: 5, y: 240))
            list.waitUntilStill()
            try scroll(list, to: -20)
            let from = CGPoint(x: 240, y: 200), inRightMargin = CGPoint(x: 290, y: 240), inLeftMargin = CGPoint(x: 10, y: 240)
            list.hold(from: from, at: inRightMargin)
            #expect(try list.state.heldItemID == 5 && list.state.line != nil && edges(list).isRunning)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(abs((rows(list)[59]?.maxY ?? 0) - 280) < 0.6, "to the end: \(rows(list)[59] as Any)")
            #expect(try !edges(list).isRunning && abs((list.state.line?.maxY ?? 0) - 280) < 0.6)
            list.hold(from: from, at: inLeftMargin)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(try offset(list) == -20 && rows(list)[0]?.minY == 20 && !edges(list).isRunning, "to the start")
            list.drop(inLeftMargin)
            list.waitUntilStill()
            #expect(list.model.moves.last == MoveEnd(itemID: 5, groupID: 0, nextItemID: 0) && offset(list) == -20)
        }

        /// Of 997 widths 200 in 1,000 are from 100 to 1,600, the others from 28 to 100.
        private func widths(_ seed: UInt64) -> (Int) -> CGFloat {
            var random = seed &* 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                random ^= random << 13
                random ^= random >> 7
                random ^= random << 17
                return Int(random % 1_000)
            }
            let widths = (0..<997).map { _ in next() < 200 ? CGFloat(100 + next() * 3 / 2) : CGFloat(28 + next() % 73) }
            return { widths[$0 % widths.count] }
        }

        /// Takes a card in mid view far down, scrolls until it is left of the view, and is ready to drop it at a place across.
        private func holdCard(_ seed: UInt64, at x: CGFloat) throws -> (list: HiddenWindowList, item: Int, point: CGPoint)? {
            let list = list(10_000, width: widths(seed))
            try scroll(list, to: 60_000 + CGFloat(seed % 40) * 7_333 + x)
            var card: CGRect?
            for _ in 0..<20 where card == nil {
                list.waitUntilStill(5)
                card = rows(list).values.sorted { $0.minY < $1.minY }.first { $0.height <= 100 && $0.minY > 60 && $0.maxY < 240 }
                if card == nil { try scroll(list, to: offset(list) + 75) }
            }
            guard let card else { list.close(); return nil }
            let from = CGPoint(x: card.midY, y: 200), point = CGPoint(x: x, y: 240)
            list.hold(from: from, at: point)
            let item = try #require(list.state.heldItemID)
            for _ in 0..<40 { try scroll(list, to: offset(list) + 45, isWaitingUntilStill: false) }
            list.waitUntilStill(5)
            list.hold(from: from, at: point)
            return (list, item, point)
        }

        /// The seeds and places are some at which a list with no library jumps. The limit is wide here, so that a slow Mac
        /// does not decide: each drop whose place was found stands.
        @Test func aListThatLostItsPlaceAmongCardsOfAllWidthsIsPutWhereItStood() throws {
            var lost = 0, found = 0, searched = 0, skipped: [String] = [], late: [String] = [], wrong: [String] = []
            for seed: UInt64 in [14, 34, 37, 38, 62, 70] {
                for x: CGFloat in [3, 150, 297] {
                    let name = "seed \(seed) at \(x)"
                    guard let (list, item, point) = try holdCard(seed, at: x) else { skipped.append(name); continue }
                    defer { list.close() }
                    list.state.searchTime = 10
                    let width = widths(seed)(item), before = rows(list).filter { $0.key != item && seen($0.value) > 1 }
                    list.drop(point)
                    list.turn()
                    let after = rows(list), row = after[item]
                    // The same move with no drag, in a list that did the same until then: what SwiftUI alone shows.
                    let (alone, _, _) = try #require(try holdCard(seed, at: x))
                    defer { alone.close() }
                    alone.state.cancel()
                    alone.model.onMove(alone.model, try #require(list.model.moves.first, "\(name)"))
                    alone.turn()
                    let isJump = !before.contains { id, old in rows(alone)[id].map { new in [0, -width, width].contains { abs(new.minY - old.minY - $0) <= 1 } } ?? false }
                    if isJump { lost += 1 }
                    if list.state.searchStepCount > 0 { searched += 1 }
                    #expect(list.state.rowRecords.count <= 30, "\(name): only cards near the view stay built")
                    if list.state.failedSearchCount > 0 { late.append(name); continue }
                    if isJump { found += 1 }
                    let shifts = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
                    let further = shifts.filter { shift in ![0, -width, width].contains { abs(shift - $0) <= 1 } }
                    let isAtEnd = row.map { abs($0.minY) <= 1 || abs($0.maxY - 300) <= 1 } ?? false
                    if seen(row) < min(width, 8) - 0.01 { wrong.append("\(name): the item is at \(row as Any)") }
                    else if shifts.isEmpty || !further.isEmpty && !isAtEnd { wrong.append("\(name): item at \(row as Any), others by \(Set(further))") }
                    list.waitUntilStill(10)
                    if rows(list)[item] != row { wrong.append("\(name): moves later") }
                }
            }
            // Said also when all is well, so that none is left out in silence.
            let told = "\(lost) drops lost by SwiftUI itself, \(found) of them put back, \(searched) searched, not found: \(late), skipped with no card to take: \(skipped)"
            print(told)
            #expect(wrong.isEmpty && lost > 0 && searched > 0 && found * 4 >= lost * 3 && skipped.count < 4, "\(told), wrong: \(wrong)")
        }
    }
}
