import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

extension ShownListTests {
    /// Drops at an edge while the list scrolls by itself, far down too. Apart from the other tests of such a list, as
    /// these two take as long as all of those.
    @Suite struct EdgeListDropTests {
        /// The lists and the steps are those of the other tests of a list that scrolls.
        private let lists = EdgeListTests()

        /// At the lower edge with the item's own row above the view, and at the upper one with it below. The first
        /// picture shows the item at the line, and the list is no further than it was right before, unless the item
        /// would be out of sight there.
        @Test(arguments: [true, false], [(false, 0), (true, 0), (true, 12)] as [(Bool, CGFloat)]) func aDropAtTheEdgeIsSeenAtOnce(isLow: Bool, rowsAre: (isMixed: Bool, spacing: CGFloat)) throws {
            let (isMixed, spacing) = rowsAre, height = isMixed ? lists.mixed : { _ in 40 }
            var passedOver: [String] = []
            for frames in stride(from: 130, through: 290, by: 10) {
                let list = ShownList(.long(height), spacing: spacing)
                defer { list.close() }
                if !isLow { list.scroll(to: 6_000); list.settle(20) }
                try lists.dropAtTheEdge(list, from: isLow ? lists.five : CGPoint(x: 40, y: 300), isLow: isLow, frames: frames, spacing: spacing, height: height, passedOver: &passedOver)
            }
            #expect(passedOver.isEmpty, "\(passedOver)")
        }

        /// The same far down in 10,000 rows from 28 to 1,600 high. There SwiftUI guesses the heights of most of them,
        /// and the offset may grow by thousands while the rows that are seen stand still. Every drop is checked by what a
        /// list that stands can give.
        @Test(arguments: [true, false], [(share: 200, seed: 4), (200, 8)]) func aDropBetweenRowsOfAllHeightsIsSeenAtOnce(isLow: Bool, rowsAre: (share: Int, seed: UInt64)) throws {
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
            let point = isLow ? lists.low : lists.high, count = 12
            var passedOver: [String] = [], marked: [Int] = [], dropped = 0
            for number in 0..<count {
                func farDown() -> (list: ShownList, start: CGPoint?) {
                    let list = ShownList(.long(height))
                    list.scroll(to: 100_000 + CGFloat(number) * 30_333)
                    // One that is no taller than the list.
                    var row: CGRect?
                    for _ in 0..<20 where row == nil {
                        list.settle(5)
                        let rows = list.state.links.values.compactMap { $0.row?.frame }.sorted { $0.minY < $1.minY }
                        row = rows.first { row in row.height <= 100 && row.minY > 80 && row.maxY < 320 }
                        if row == nil { list.scroll(to: lists.place(list) + 100) }
                    }
                    return (list, row.map { CGPoint(x: 40, y: $0.midY) })
                }
                // Without a drop first: the app makes the same move by itself. Between such rows the first row that is seen
                // does not always stay where it was. Those drops are marked, and checked like the others.
                let (plain, from) = farDown(), frames = 150 + number * 9
                defer { plain.close() }
                guard let from else { continue }
                plain.drag(from, point)
                try lists.scroll(plain, frames: frames)
                plain.drag(from, point)
                let item = try #require(plain.state.held), rows = plain.state.links.values.compactMap(\.row).sorted { $0.frame.minY < $1.frame.minY }
                let line = try #require(DropPlace.find(at: point, in: nil, rows: rows)), first = try #require(rows.first { $0.frame.maxY > 0 })
                let order = plain.model.parts.flatMap { $0.items.map(\.id) }, index = try #require(order.firstIndex(of: line.row))
                plain.state.cancel()
                let before = line.isAfter ? order[index + 1] : line.row
                LazyReorderMove(item: item, group: before / 500, before: before).apply(to: &plain.model.parts, items: \.items)
                plain.turn()
                let now = plain.state.links[first.id]?.row?.frame.minY
                if now.map({ abs($0 - first.frame.minY) >= 0.6 }) ?? true { marked.append(number) }

                let (list, _) = farDown()
                defer { list.close() }
                // A wide limit for a list that has lost its place, so that a slow Mac does not decide.
                list.state.searchTime = 10
                dropped += 1
                try lists.dropAtTheEdge(list, from: from, isLow: isLow, frames: frames, spacing: 0, height: height, isCounted: false, isEveryRowChecked: true, passedOver: &passedOver)
            }
            // Said also when all is well, so that none is left out in silence.
            let told = "seed \(rowsAre.seed), low \(isLow): \(dropped) of \(count) drops, with the first row moved without one in \(marked)"
            print(told)
            #expect(dropped >= count / 2 && passedOver.isEmpty, "\(told), not seen: \(passedOver)")
        }
    }
}
