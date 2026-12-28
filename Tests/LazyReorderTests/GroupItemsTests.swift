import SwiftUI
import Testing
@testable import LazyReorder

struct GroupItemsTests {
    private final class Reads { var count = 0 }
    /// Counts how often an id is asked for.
    private struct ReadCountingItem: Identifiable {
        let number: Int
        let reads: Reads
        var id: Int { reads.count += 1; return number }
    }

    private func items(_ count: Int, _ reads: Reads = Reads()) -> GroupItems<Int> { GroupItems((0..<count).map { ReadCountingItem(number: $0, reads: reads) }) }

    @Test func findsEveryItemFromEveryPlace() {
        let five = items(5)
        for hint in -3...8 { for wanted in 0..<5 { #expect(five.index(of: wanted, near: hint) == wanted) } }
        #expect(five.index(of: 9, near: 2) == nil && items(0).index(of: 0, near: 0) == nil)
        #expect(items(1).index(of: 0, near: 0) == 0)
    }

    /// The length of the group makes no difference beside the hint.
    @Test func aLongGroupIsNotReadThrough() {
        let reads = Reads(), long = items(10_000, reads)
        #expect(long.index(of: 9_000, near: 9_000) == 9_000 && reads.count == 1)
        reads.count = 0
        #expect(long.index(of: 9_020, near: 9_000) == 9_020 && reads.count <= 41)
    }

    @Test func severalHintsFindTheSameAsOne() {
        let nine = items(9)
        for one in -2...11 { for two in -2...11 { for three in [-1, 4, 20] { for wanted in 0..<9 {
            #expect(nine.index(of: wanted, near: one, two, or: [three]) == wanted, "\(one) \(two) \(three)")
        } } } }
    }

    /// Of several hints the best one counts, and what is between two of them is read once.
    @Test func aWrongHintCostsLittle() {
        let reads = Reads(), long = items(10_000, reads)
        #expect(long.index(of: 9_010, near: 3, or: [9_000, 40]) == 9_010 && reads.count <= 63, "\(reads.count)")
        reads.count = 0
        #expect(long.index(of: -1, near: 3, or: [9_000, 40, 3]) == nil && reads.count == 10_000, "\(reads.count)")
        reads.count = 0
        #expect(long.index(of: 9_005, near: 9_000, reach: 4) == nil && reads.count == 9)
        #expect(long.index(of: 9_004, near: 9_000, reach: 4) == 9_004)
    }

    /// `LazyReorderForEach($items)`: the items themselves, as they were, also when they are gone from the app's data.
    @Test func aBindingIsReadOnce() {
        var countingItems = (0..<1_000).map { ReadCountingItem(number: $0, reads: Reads()) }, gets = 0
        let group = GroupItems<Int>.read(from: Binding(get: { gets += 1; return countingItems }, set: { countingItems = $0 }))
        #expect(gets < 10, "\(gets): once for all of them, not for each")
        countingItems = []
        #expect(group.count == 1_000 && group.index(of: 4, near: 0) == 4 && (group.item(4) as? ReadCountingItem)?.number == 4)
    }

    /// Also a part of an array, whose places do not start at 0.
    @Test func countsFromTheStartOfAnyCollection() {
        let part = (0..<20).map { ReadCountingItem(number: $0, reads: Reads()) }[5..<10]
        let group = GroupItems(part)
        #expect(group.count == 5 && group.id(0) == 5 && group.index(of: 9, near: 0) == 4)
        #expect((group.item(1) as? ReadCountingItem)?.number == 6)
    }
}
