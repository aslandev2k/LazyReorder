import CoreGraphics
import Testing
@testable import LazyReorder

/// Items as an app has them: nothing said of actors.
private struct PlainItem: Identifiable, Equatable { let id: Int }
private struct PlainGroup: Identifiable, Equatable { let id: String; var items: [PlainItem] }

private func plainGroups() -> [PlainGroup] {
    [PlainGroup(id: "a", items: [1, 2, 3].map(PlainItem.init)), PlainGroup(id: "b", items: [4].map(PlainItem.init)), PlainGroup(id: "c", items: [])]
}

struct MoveTests {
    private func flat(_ item: Int, _ before: Int?) -> [Int] {
        var items = [1, 2, 3, 4].map(PlainItem.init)
        MoveEnd(itemID: item, groupID: LazyReorderSingleGroup(), nextItemID: before).apply(to: &items)
        return items.map(\.id)
    }

    @Test func movesInAPlainList() {
        #expect(flat(1, 4) == [2, 3, 1, 4])
        #expect(flat(4, 1) == [4, 1, 2, 3])
        #expect(flat(2, nil) == [1, 3, 4, 2])
        #expect(flat(1, 2) == [1, 2, 3, 4])
    }

    @Test func changesNothingForWhatIsNotThere() {
        #expect(flat(9, 1) == [1, 2, 3, 4] && flat(1, 9) == [1, 2, 3, 4] && flat(2, 2) == [1, 2, 3, 4])
    }

    private func grouped(_ item: Int, _ group: String, _ before: Int?) -> [[Int]] {
        var all = plainGroups()
        MoveEnd(itemID: item, groupID: group, nextItemID: before).apply(to: &all, items: \.items)
        return all.map { $0.items.map(\.id) }
    }

    @Test func movesInAndBetweenGroups() {
        #expect(grouped(1, "a", nil) == [[2, 3, 1], [4], []])
        #expect(grouped(3, "a", 1) == [[3, 1, 2], [4], []])
        #expect(grouped(2, "b", 4) == [[1, 3], [2, 4], []])
        #expect(grouped(4, "c", nil) == [[1, 2, 3], [], [4]])
    }

    @Test func changesNoGroupForWhatIsNotThere() {
        let same = [[1, 2, 3], [4], []]
        #expect(grouped(9, "a", nil) == same && grouped(1, "z", nil) == same && grouped(1, "b", 3) == same && grouped(1, "a", 1) == same)
    }
}

struct DropPlaceTests {
    private typealias Place = DropPlace<Int, String>
    private typealias Row = RowFrame<Int, String>
    private let view = CGRect(x: 0, y: 0, width: 300, height: 400)

    /// Rows under each other, with a gap of 10 and, where the group changes, a heading of 30.
    private func rows(_ all: [(Int, String, CGFloat)], from top: CGFloat = 0) -> [Row] {
        var y = top, last = all.first?.1
        return all.map { id, group, height in
            if group != last { y += 30 }
            last = group
            defer { y += height + 10 }
            return Row(id: id, group: group, frame: CGRect(x: 20, y: y, width: 200, height: height), viewport: view)
        }
    }

    private func place(_ y: CGFloat, x: CGFloat = 50, _ rows: [Row]) -> Place? {
        guard case .beside(let place) = DropTarget.find(at: CGPoint(x: x, y: y), in: view, rows: rows, emptyGroups: []) else { return nil }
        return place
    }

    @Test func theUpperHalfIsBeforeTheLowerHalfAfter() throws {
        // 0-28, 38-198, 208-248
        let rows = rows([(1, "a", 28), (2, "a", 160), (3, "a", 40)])
        for (y, id, isAfter) in [(0.0, 1, false), (13.9, 1, false), (14, 1, true), (38, 2, false), (117.9, 2, false), (118.1, 2, true), (197, 2, true), (227, 3, false), (229, 3, true)] {
            let place = try #require(place(y, rows))
            #expect(place.rowID == id && place.isAfter == isAfter, "at \(y)")
        }
    }

    @Test func inAGapTheNearerRowCountsAndTheLineIsTheSame() throws {
        let rows = rows([(1, "a", 28), (2, "a", 160)])
        let upper = try #require(place(31, rows)), lower = try #require(place(36, rows))
        #expect(upper.rowID == 1 && upper.isAfter && lower.rowID == 2 && !lower.isAfter)
        #expect(upper.line == lower.line)
        #expect(upper.line == CGRect(x: 20, y: 32, width: 200, height: 2))
    }

    /// The edge two groups share: the lower one, whatever order the rows come in.
    @Test func onASharedEdgeTheLowerRowCounts() {
        let upper = Row(id: 1, group: "a", frame: CGRect(x: 0, y: 0, width: 200, height: 40), viewport: view)
        let lower = Row(id: 2, group: "b", frame: CGRect(x: 0, y: 40, width: 200, height: 40), viewport: view)
        #expect(place(40, [upper, lower])?.rowID == 2 && place(40, [lower, upper])?.rowID == 2)
        #expect(place(40, [upper, lower])?.isAfter == false)
    }

    @Test func aHeadingGoesToTheNearerGroup() throws {
        // a: 0-40, heading 50-80, b: 80-120
        let rows = rows([(1, "a", 40), (2, "b", 40)])
        let above = try #require(place(55, rows)), below = try #require(place(70, rows))
        #expect(above.group == "a" && above.isAfter && above.line.midY == 40)
        #expect(below.group == "b" && !below.isAfter && below.line.midY == 80)
    }

    @Test func belowTheLastRowIsAfterIt() throws {
        let place = try #require(place(390, rows([(1, "a", 40), (2, "a", 40)])))
        #expect(place.rowID == 2 && place.isAfter && place.line.midY == 90)
    }

    @Test func aRowTallerThanTheViewHasBothHalves() throws {
        let rows = rows([(1, "a", 900)], from: -300)
        #expect(try #require(place(100, rows)).isAfter == false)
        #expect(try #require(place(200, rows)).isAfter == true)
        // Its edges are out of sight: the line is kept inside.
        #expect(try #require(place(100, rows)).line.minY == 0 && #require(place(200, rows)).line.maxY == 400)
    }

    @Test func outsideThereIsNoPlace() {
        let rows = rows([(1, "a", 40)])
        #expect(place(-1, rows) == nil && place(401, rows) == nil && place(20, x: 301, rows) == nil && place(20, x: -1, rows) == nil)
        #expect(place(20, []) == nil)
        // Beside the row but in the list there is one.
        #expect(place(20, x: 290, rows)?.rowID == 1)
        // The list ends before the container does.
        let short = [Row(id: 1, group: "a", frame: CGRect(x: 0, y: 0, width: 200, height: 40), viewport: CGRect(x: 0, y: 0, width: 200, height: 100))]
        #expect(place(150, short) == nil && place(50, short)?.rowID == 1)
        // A list that does not scroll: the container is all there is.
        #expect(place(50, [Row(id: 1, group: "a", frame: CGRect(x: 0, y: 0, width: 200, height: 40), viewport: nil)])?.isAfter == true)
    }

    @Test func onlyTheSeenPartOfARowIsUnderThePointer() {
        let row = rows([(1, "a", 100)], from: -60)[0]
        #expect(row.visiblePart == CGRect(x: 20, y: 0, width: 200, height: 40))
        #expect(!row.isUnder(CGPoint(x: 50, y: -5)) && row.isUnder(CGPoint(x: 50, y: 5)))
    }

    // MARK: What the app is told

    /// The move of `held` to a place beside `row`, both in the order of the group `a`, or the row in another group.
    private func move(_ held: Int, _ row: Int, after: Bool, group: String = "a", order: [Int] = [1, 2, 3, 4]) -> LazyReorderMove<Int, String>? {
        guard let index = order.firstIndex(of: row) else { return nil }
        let ownIndex = order.firstIndex(of: held), insertionOffset = Place(rowID: row, group: group, isAfter: after, line: .zero).insertionOffset(besideRowAt: index)
        func place(_ groupID: String, _ offset: Int, _ ownIndex: Int?) -> LazyReorderPlace<Int, String> {
            LazyReorderPlace(groupID: groupID, insertionOffset: offset, ownIndex: ownIndex, itemCount: order.count, itemIDAt: { order[$0] })
        }
        // An item that is not in the order comes from another group, where it was alone.
        let source = LazyReorderPlace<Int, String>(groupID: ownIndex == nil ? "other" : "a", insertionOffset: ownIndex ?? 0, ownIndex: ownIndex ?? 0, itemCount: 1, itemIDAt: { _ in held })
        let inOwnGroup = group == "a" ? ownIndex : nil
        return LazyReorderMove(itemID: held, source: ownIndex.map { place("a", $0, $0) } ?? source, destination: place(group, insertionOffset, inOwnGroup))
    }

    @Test func saysWhichItemItGoesBefore() {
        #expect(move(1, 3, after: false)?.destination.nextItemID == 3 && move(1, 3, after: true)?.destination.nextItemID == 4)
        #expect(move(1, 4, after: true) == MoveEnd(itemID: 1, groupID: "a", nextItemID: nil))
        #expect(move(4, 1, after: false)?.destination.nextItemID == 1 && move(4, 1, after: true)?.destination.nextItemID == 2)
    }

    @Test func itsOwnPlaceIsNoMoveFromEitherSide() {
        #expect(move(2, 2, after: false) == nil && move(2, 2, after: true) == nil)
        #expect(move(2, 1, after: true) == nil && move(2, 3, after: false) == nil)
        #expect(move(4, 4, after: true) == nil && move(4, 3, after: true) == nil && move(1, 2, after: false) == nil)
        #expect(move(1, 1, after: true, order: [1]) == nil)
    }

    @Test func anotherGroupIsAlwaysAMove() {
        #expect(move(9, 1, after: false, group: "b")?.destination.nextItemID == 1 && move(9, 4, after: true, group: "b") != nil)
        #expect(move(9, 7, after: true) == nil)
    }
}
