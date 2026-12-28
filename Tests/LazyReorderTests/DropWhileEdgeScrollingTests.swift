import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

extension HiddenWindowListTests {
    /// Drops at an edge while the list scrolls by itself, far down too. Apart from the other tests of such a list, as
    /// these two take as long as all of those.
    @Suite struct DropWhileEdgeScrollingTests {
        /// The lists and the steps are those of the other tests of a list that scrolls.
        private let lists = EdgeScrollInListTests()

        /// At the lower edge with the item's own row above the view, and at the upper one with it below. The first
        /// picture shows the item at the line, and the list is no further than it was right before, unless the item
        /// would be out of sight there.
        @Test(arguments: [true, false], [(false, 0), (true, 0), (true, 12)] as [(Bool, CGFloat)]) func aDropAtTheEdgeIsSeenAtOnce(isAtLowerEdge: Bool, rowsAre: (isMixed: Bool, spacing: CGFloat)) throws {
            let (isMixed, spacing) = rowsAre, height = isMixed ? lists.mixed : { _ in 40 }
            var dropsWithItemNotSeen: [String] = []
            for frames in stride(from: 130, through: 290, by: 10) {
                let list = HiddenWindowList(.twentyGroupsOf500(height: height), spacing: spacing)
                defer { list.close() }
                if !isAtLowerEdge { list.scroll(to: 6_000); list.waitUntilStill(20) }
                try lists.dropAtTheEdge(list, from: isAtLowerEdge ? lists.pointInItem5 : CGPoint(x: 40, y: 300), isAtLowerEdge: isAtLowerEdge, frames: frames, spacing: spacing, height: height, dropsWithItemNotSeen: &dropsWithItemNotSeen)
            }
            #expect(dropsWithItemNotSeen.isEmpty, "\(dropsWithItemNotSeen)")
        }

        /// The same far down in 10,000 rows from 28 to 1,600 high. There SwiftUI guesses the heights of most of them,
        /// and the offset may grow by thousands while the rows that are seen stand still. Every drop is checked by what a
        /// list that stands can give.
        @Test(arguments: [true, false], [(share: 200, seed: 4), (200, 8)]) func aDropBetweenRowsOfAllHeightsIsSeenAtOnce(isAtLowerEdge: Bool, rowsAre: (share: Int, seed: UInt64)) throws {
            var random = rowsAre.seed &* 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                random ^= random << 13
                random ^= random >> 7
                random ^= random << 17
                return Int(random % 1_000)
            }
            // So many of 1,000 are from 100 to 1,600 high, the others from 28 to 100.
            let heights = (0..<997).map { _ in next() < rowsAre.share ? CGFloat(100 + next() * 3 / 2) : CGFloat(28 + next() % 73) }
            let height: (Int) -> CGFloat = { heights[$0 % heights.count] }
            #expect((heights.min() ?? 0) == 28 && (1_500...1_600).contains(heights.max() ?? 0))
            let point = isAtLowerEdge ? lists.atLowerEdge : lists.atUpperEdge, count = 12
            var dropsWithItemNotSeen: [String] = [], marked: [Int] = [], dropped = 0
            for number in 0..<count {
                func farDown() -> (list: HiddenWindowList, start: CGPoint?) {
                    let list = HiddenWindowList(.twentyGroupsOf500(height: height))
                    list.scroll(to: 100_000 + CGFloat(number) * 30_333)
                    // One that is no taller than the list.
                    var row: CGRect?
                    for _ in 0..<20 where row == nil {
                        list.waitUntilStill(5)
                        let rows = list.state.rowRecords.values.compactMap { $0.row?.frame }.sorted { $0.minY < $1.minY }
                        row = rows.first { row in row.height <= 100 && row.minY > 80 && row.maxY < 320 }
                        if row == nil { list.scroll(to: lists.scrollOffset(list) + 100) }
                    }
                    return (list, row.map { CGPoint(x: 40, y: $0.midY) })
                }
                // Without a drop first: the app makes the same move by itself. Between such rows the first row that is seen
                // does not always stay where it was. Those drops are marked, and checked like the others.
                let (listWithoutDrag, from) = farDown(), frames = 150 + number * 9
                defer { listWithoutDrag.close() }
                guard let from else { continue }
                listWithoutDrag.hold(from: from, at: point)
                try lists.runEdgeScroll(listWithoutDrag, frames: frames)
                listWithoutDrag.hold(from: from, at: point)
                let item = try #require(listWithoutDrag.state.heldItemID), rows = listWithoutDrag.state.rowRecords.values.compactMap(\.row).sorted { $0.frame.minY < $1.frame.minY }
                let line = try #require(DropPlace.findIgnoringEmptyGroups(at: point, in: nil, rows: rows)), first = try #require(rows.first { $0.frame.maxY > 0 })
                let order = listWithoutDrag.model.groups.flatMap { $0.items.map(\.id) }, index = try #require(order.firstIndex(of: line.rowID))
                listWithoutDrag.state.cancel()
                let before = line.isAfter ? order[index + 1] : line.rowID
                LazyReorderMove(itemID: item, groupID: before / 500, nextItemID: before).apply(to: &listWithoutDrag.model.groups, items: \.items)
                listWithoutDrag.turn()
                let now = listWithoutDrag.state.rowRecords[first.id]?.row?.frame.minY
                if now.map({ abs($0 - first.frame.minY) >= 0.6 }) ?? true { marked.append(number) }

                let (list, _) = farDown()
                defer { list.close() }
                // A wide limit for a list that has lost its place, so that a slow Mac does not decide.
                list.state.searchTime = 10
                dropped += 1
                try lists.dropAtTheEdge(list, from: from, isAtLowerEdge: isAtLowerEdge, frames: frames, spacing: 0, height: height, isCounted: false, isEveryRowChecked: true, dropsWithItemNotSeen: &dropsWithItemNotSeen)
            }
            // Said also when all is well, so that none is left out in silence.
            let told = "seed \(rowsAre.seed), low \(isAtLowerEdge): \(dropped) of \(count) drops, with the first row moved without one in \(marked)"
            print(told)
            #expect(dropped >= count / 2 && dropsWithItemNotSeen.isEmpty, "\(told), not seen: \(dropsWithItemNotSeen)")
        }
    }
}
