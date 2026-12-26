import CoreGraphics
import Testing
@testable import LazyReorder

/// Items as an app has them: nothing said of actors.
private struct PlainItem: Identifiable, Equatable { let id: Int }
private struct PlainPart: Identifiable, Equatable { let id: String; var items: [PlainItem] }

private func parts() -> [PlainPart] {
    [PlainPart(id: "a", items: [1, 2, 3].map(PlainItem.init)), PlainPart(id: "b", items: [4].map(PlainItem.init)), PlainPart(id: "c", items: [])]
}

struct MoveTests {
    private func flat(_ item: Int, _ before: Int?) -> [Int] {
        var items = [1, 2, 3, 4].map(PlainItem.init)
        LazyReorderMove(item: item, group: LazyReorderSingleGroup(), before: before).apply(to: &items)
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
        var all = parts()
        LazyReorderMove(item: item, group: group, before: before).apply(to: &all, items: \.items)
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
            return Row(id: id, group: group, frame: CGRect(x: 20, y: y, width: 200, height: height), visible: view)
        }
    }

    private func place(_ y: CGFloat, x: CGFloat = 50, _ rows: [Row]) -> Place? {
        guard case .beside(let place) = DropTarget.find(at: CGPoint(x: x, y: y), in: view, rows: rows, spaces: []) else { return nil }
        return place
    }

    @Test func theUpperHalfIsBeforeTheLowerHalfAfter() throws {
        // 0-28, 38-198, 208-248
        let rows = rows([(1, "a", 28), (2, "a", 160), (3, "a", 40)])
        for (y, id, isAfter) in [(0.0, 1, false), (13.9, 1, false), (14, 1, true), (38, 2, false), (117.9, 2, false), (118.1, 2, true), (197, 2, true), (227, 3, false), (229, 3, true)] {
            let place = try #require(place(y, rows))
            #expect(place.row == id && place.isAfter == isAfter, "at \(y)")
        }
    }

    @Test func inAGapTheNearerRowCountsAndTheLineIsTheSame() throws {
        let rows = rows([(1, "a", 28), (2, "a", 160)])
        let upper = try #require(place(31, rows)), lower = try #require(place(36, rows))
        #expect(upper.row == 1 && upper.isAfter && lower.row == 2 && !lower.isAfter)
        #expect(upper.line == lower.line)
        #expect(upper.line == CGRect(x: 20, y: 32, width: 200, height: 2))
    }

    /// The edge two groups share: the lower one, whatever order the rows come in.
    @Test func onASharedEdgeTheLowerRowCounts() {
        let upper = Row(id: 1, group: "a", frame: CGRect(x: 0, y: 0, width: 200, height: 40), visible: view)
        let lower = Row(id: 2, group: "b", frame: CGRect(x: 0, y: 40, width: 200, height: 40), visible: view)
        #expect(place(40, [upper, lower])?.row == 2 && place(40, [lower, upper])?.row == 2)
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
        #expect(place.row == 2 && place.isAfter && place.line.midY == 90)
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
        #expect(place(20, x: 290, rows)?.row == 1)
        // The list ends before the container does.
        let short = [Row(id: 1, group: "a", frame: CGRect(x: 0, y: 0, width: 200, height: 40), visible: CGRect(x: 0, y: 0, width: 200, height: 100))]
        #expect(place(150, short) == nil && place(50, short)?.row == 1)
        // A list that does not scroll: the container is all there is.
        #expect(place(50, [Row(id: 1, group: "a", frame: CGRect(x: 0, y: 0, width: 200, height: 40), visible: nil)])?.isAfter == true)
    }

    @Test func onlyTheSeenPartOfARowIsUnderThePointer() {
        let row = rows([(1, "a", 100)], from: -60)[0]
        #expect(row.seen == CGRect(x: 20, y: 0, width: 200, height: 40))
        #expect(!row.isUnder(CGPoint(x: 50, y: -5)) && row.isUnder(CGPoint(x: 50, y: 5)))
    }

    // MARK: What the app is told

    private func move(_ held: Int, _ row: Int, after: Bool, group: String = "a", order: [Int] = [1, 2, 3, 4]) -> LazyReorderMove<Int, String>? {
        guard let index = order.firstIndex(of: row) else { return nil }
        return Place(row: row, group: group, isAfter: after, line: .zero)
            .move(of: held, last: index > 0 ? order[index - 1] : nil, next: index + 1 < order.count ? order[index + 1] : nil)
    }

    @Test func saysWhichItemItGoesBefore() {
        #expect(move(1, 3, after: false)?.before == 3 && move(1, 3, after: true)?.before == 4)
        #expect(move(1, 4, after: true) == .some(LazyReorderMove(item: 1, group: "a", before: nil)))
        #expect(move(4, 1, after: false)?.before == 1 && move(4, 1, after: true)?.before == 2)
    }

    @Test func itsOwnPlaceIsNoMoveFromEitherSide() {
        #expect(move(2, 2, after: false) == nil && move(2, 2, after: true) == nil)
        #expect(move(2, 1, after: true) == nil && move(2, 3, after: false) == nil)
        #expect(move(4, 4, after: true) == nil && move(4, 3, after: true) == nil && move(1, 2, after: false) == nil)
        #expect(move(1, 1, after: true, order: [1]) == nil)
    }

    @Test func anotherGroupIsAlwaysAMove() {
        #expect(move(9, 1, after: false, group: "b")?.before == 1 && move(9, 4, after: true, group: "b") != nil)
        #expect(move(9, 7, after: true) == nil)
    }
}
