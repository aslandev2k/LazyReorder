import CoreGraphics
import Testing
@testable import LazyReorder

nonisolated private struct PlainItem: Identifiable, Equatable { let id: Int }
nonisolated private struct PlainGroup<ID: Hashable & Sendable>: Identifiable { let id: ID; var items: [PlainItem] }

/// A place as the data says it, counted here and not by the library.
nonisolated private struct ExpectedPlace<GroupID: Hashable & Sendable>: Equatable, Sendable {
    let groupID: GroupID
    let indexInGroup: Int
    let previousItemID: Int?
    let nextItemID: Int?

    init(_ groupID: GroupID, _ indexInGroup: Int, _ previousItemID: Int?, _ nextItemID: Int?) {
        self.groupID = groupID
        self.indexInGroup = indexInGroup
        self.previousItemID = previousItemID
        self.nextItemID = nextItemID
    }

    init(_ place: LazyReorderPlace<Int, GroupID>) {
        self.init(place.groupID, place.indexInGroup, place.previousItemID, place.nextItemID)
    }

    /// Where an item stands in these groups.
    init?(of itemID: Int, in groups: [PlainGroup<GroupID>]) {
        for group in groups {
            guard let index = group.items.firstIndex(where: { $0.id == itemID }) else { continue }
            self.init(group.id, index, index > 0 ? group.items[index - 1].id : nil, index + 1 < group.items.count ? group.items[index + 1].id : nil)
            return
        }
        return nil
    }
}

/// A drag without any view, in a container of 200 by 400. The list on the left has the group a with rows 1, 2, 3 from 0,
/// the group b with the row 4 at 130, the empty group c at 180 to 212 and the closed group d, with 7 and 8, whose heading
/// is at 230 to 266. The list on the right has the group e with rows 5 and 6 from 0.
private final class Board {
    let state = DragState<Int, String>()
    var groups = [
        PlainGroup(id: "a", items: [1, 2, 3].map(PlainItem.init)), PlainGroup(id: "b", items: [4].map(PlainItem.init)),
        PlainGroup(id: "c", items: []), PlainGroup(id: "d", items: [7, 8].map(PlainItem.init)), PlainGroup(id: "e", items: [5, 6].map(PlainItem.init)),
    ]
    var moves: [LazyReorderMove<Int, String>] = []
    private let leftList = CGRect(x: 0, y: 0, width: 100, height: 400), rightList = CGRect(x: 100, y: 0, width: 100, height: 400)

    init() {
        state.containerBounds = CGRect(x: 0, y: 0, width: 200, height: 400)
        state.updateGroupOrder(groups.map(\.id))
        for group in groups {
            let record = GroupRecord(GroupItems(group.items))
            record.isOpen = group.id == "d" ? false : nil
            state.updateItems(record, for: group.id)
        }
        for (id, group, y) in [(1, "a", 0), (2, "a", 40), (3, "a", 80), (4, "b", 130), (5, "e", 0), (6, "e", 40)] as [(Int, String, CGFloat)] {
            let record = RowRecord<Int, String>(), list = group == "e" ? rightList : leftList
            state.appeared(id, record)
            state.placed(RowFrame(id: id, group: group, frame: CGRect(x: list.minX, y: y, width: 100, height: 40), viewport: list), record)
        }
        let empty = EmptyGroupRecord<Int, String>()
        state.appeared("c", empty)
        state.placed(EmptyGroupFrame(group: "c", frame: CGRect(x: 0, y: 180, width: 100, height: 32), viewport: leftList), empty)
        let heading = HeadingRecord<String>()
        heading.groupID = "d"
        state.headings.appeared(heading)
        state.headings.placed(HeadingFrame(frame: CGRect(x: 0, y: 230, width: 100, height: 36), viewport: leftList), heading, isInWindow: false)
    }

    /// The app's data changes and the list is told of it.
    func tell(_ groupID: String, _ itemIDs: [Int]) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].items = itemIDs.map(PlainItem.init)
        state.updateItems(GroupItems(groups[index].items), for: groupID)
    }

    /// Takes the row that is at `start` and lets it go at `end`.
    func drag(from start: CGPoint, to end: CGPoint) {
        for _ in 0..<2 { state.drag(from: start, to: end, takesPicture: true) }
        state.drop(at: end) { self.moves.append($0) }
    }
}

nonisolated struct DropCase: CustomTestStringConvertible, Sendable {
    let testDescription: String
    let itemID: Int
    let from: CGPoint, to: CGPoint
    let groupID: String
    let indexInGroup: Int
    let previousItemID: Int?, nextItemID: Int?

    init(_ name: String, _ itemID: Int, from: (CGFloat, CGFloat), to: (CGFloat, CGFloat), _ groupID: String, _ indexInGroup: Int, _ previousItemID: Int?, _ nextItemID: Int?) {
        testDescription = name
        self.itemID = itemID
        self.from = CGPoint(x: from.0, y: from.1)
        self.to = CGPoint(x: to.0, y: to.1)
        self.groupID = groupID
        self.indexInGroup = indexInGroup
        self.previousItemID = previousItemID
        self.nextItemID = nextItemID
    }

    static let all = [
        DropCase("down in its group", 1, from: (10, 20), to: (10, 70), "a", 1, 2, 3),
        DropCase("up in its group", 3, from: (10, 100), to: (10, 50), "a", 1, 1, 2),
        DropCase("to the start", 3, from: (10, 100), to: (10, 5), "a", 0, nil, 1),
        DropCase("to the end", 1, from: (10, 20), to: (10, 110), "a", 2, 3, nil),
        DropCase("to another group", 1, from: (10, 20), to: (10, 135), "b", 0, nil, 4),
        DropCase("the only item of its group", 4, from: (10, 150), to: (10, 50), "a", 1, 1, 2),
        DropCase("into an empty group", 1, from: (10, 20), to: (10, 196), "c", 0, nil, nil),
        DropCase("on a heading", 1, from: (10, 20), to: (10, 248), "d", 2, 8, nil),
        DropCase("to another list", 2, from: (10, 60), to: (150, 45), "e", 1, 5, 6),
    ]
}

struct MovePlaceTests {
    @Test(arguments: DropCase.all) func aDropSaysWhereTheItemWasAndWhereItStandsAfterApply(_ drop: DropCase) throws {
        let board = Board()
        let before = board.groups
        board.drag(from: drop.from, to: drop.to)
        let move = try #require(board.moves.first)
        #expect(board.moves.count == 1 && move.itemID == drop.itemID && move.wasDroppedOnHeading == (drop.groupID == "d"))
        #expect(ExpectedPlace(move.source) == ExpectedPlace(of: drop.itemID, in: before))
        #expect(ExpectedPlace(move.destination) == ExpectedPlace(drop.groupID, drop.indexInGroup, drop.previousItemID, drop.nextItemID))
        var after = before
        let handedBack = move.apply(to: &after, items: \.items)
        #expect(handedBack == move)
        #expect(ExpectedPlace(move.destination) == ExpectedPlace(of: drop.itemID, in: after))
    }

    @Test func aDropInAListWithoutGroupsSaysBothPlaces() throws {
        let state = DragState<Int, LazyReorderSingleGroup>(), list = CGRect(x: 0, y: 0, width: 100, height: 400)
        var items = [1, 2, 3].map(PlainItem.init)
        state.containerBounds = list
        state.updateGroupOrder([LazyReorderSingleGroup()])
        state.updateItems(GroupItems(items), for: LazyReorderSingleGroup())
        for (index, item) in items.enumerated() {
            let record = RowRecord<Int, LazyReorderSingleGroup>()
            state.appeared(item.id, record)
            state.placed(RowFrame(id: item.id, group: LazyReorderSingleGroup(), frame: CGRect(x: 0, y: CGFloat(index) * 40, width: 100, height: 40), viewport: list), record)
        }
        var moves: [LazyReorderMove<Int, LazyReorderSingleGroup>] = []
        for _ in 0..<2 { state.drag(from: CGPoint(x: 10, y: 20), to: CGPoint(x: 10, y: 110), takesPicture: true) }
        state.drop(at: CGPoint(x: 10, y: 110)) { moves.append($0) }
        let move = try #require(moves.first)
        #expect(ExpectedPlace(move.source) == ExpectedPlace(LazyReorderSingleGroup(), 0, nil, 2))
        #expect(ExpectedPlace(move.destination) == ExpectedPlace(LazyReorderSingleGroup(), 2, 3, nil))
        // The app makes the same one itself.
        let start = items
        #expect(LazyReorderMove(itemID: 1, beforeItemID: nil, in: start) == move && LazyReorderMove(itemID: 1, stepsForward: 2, in: start) == move)
        let handedBack = move.apply(to: &items)
        #expect(handedBack == move && items.map(\.id) == [2, 3, 1])
    }

    /// To the same place: the same source and destination.
    @Test(arguments: DropCase.all) func aMoveMadeByTheAppIsThatOfADrop(_ drop: DropCase) throws {
        let board = Board()
        let before = board.groups
        board.drag(from: drop.from, to: drop.to)
        let dropped = try #require(board.moves.first)
        let made = try #require(LazyReorderMove(
            itemID: drop.itemID, toGroupID: drop.groupID, beforeItemID: drop.nextItemID, in: before, items: \.items
        ))
        #expect(made.itemID == dropped.itemID && made.source == dropped.source && made.destination == dropped.destination)
        // No place was chosen by a drop on a heading only, which a move of the app never is.
        #expect(!made.wasDroppedOnHeading)
        if dropped.source.groupID == dropped.destination.groupID {
            let steps = dropped.destination.indexInGroup - dropped.source.indexInGroup
            #expect(LazyReorderMove(itemID: drop.itemID, stepsForwardInGroup: steps, in: before, items: \.items) == made)
        }
        var after = before
        let applied = made.apply(to: &after, items: \.items)
        #expect(applied == made)
    }

    /// Every item of five to every place among them: the rule against what `apply` makes of the data.
    @Test func theDestinationIsWhereTheItemStandsAfterApply() throws {
        let start = [PlainGroup(id: "a", items: (1...5).map(PlainItem.init))]
        var moveCount = 0
        for itemID in 1...5 {
            for insertionOffset in 0...5 {
                let ownIndex = itemID - 1
                let destination = LazyReorderPlace<Int, String>(
                    groupID: "a", insertionOffset: insertionOffset, ownIndex: ownIndex, itemCount: 5, itemIDAt: { start[0].items[$0].id }
                )
                var groups = start
                groups[0].items.move(itemID: itemID, toOffset: insertionOffset)
                #expect(ExpectedPlace(destination) == ExpectedPlace(of: itemID, in: groups), "item \(itemID) before offset \(insertionOffset)")
                var applied = start
                let made = LazyReorderMove(itemID: itemID, toGroupID: "a", beforeItemID: insertionOffset < 5 ? insertionOffset + 1 : nil, in: start, items: \.items)?
                    .apply(to: &applied, items: \.items)
                guard let made else { continue }
                moveCount += 1
                #expect(applied[0].items == groups[0].items && ExpectedPlace(made.destination) == ExpectedPlace(of: itemID, in: applied))
                #expect(ExpectedPlace(made.source) == ExpectedPlace(of: itemID, in: start))
            }
        }
        // Each item has four other places.
        #expect(moveCount == 20)
    }

    /// Item 2 is held, and before it is let go the data changes: the place it has then is the source.
    @Test(arguments: [
        ([9, 1, 2, 3], 110.0, ExpectedPlace("a", 2, 1, 3), ExpectedPlace("a", 3, 3, nil)),
        ([2, 3], 110.0, ExpectedPlace("a", 0, nil, 3), ExpectedPlace("a", 1, 3, nil)),
        ([1, 3, 2], 5.0, ExpectedPlace("a", 2, 3, nil), ExpectedPlace("a", 0, nil, 1)),
    ]) private func theSourceIsCountedAtTheRelease(itemIDs: [Int], y: Double, source: ExpectedPlace<String>, destination: ExpectedPlace<String>) throws {
        let board = Board()
        for _ in 0..<2 { board.state.drag(from: CGPoint(x: 10, y: 60), to: CGPoint(x: 10, y: 130), takesPicture: true) }
        board.tell("a", itemIDs)
        board.state.drop(at: CGPoint(x: 10, y: y)) { board.moves.append($0) }
        let move = try #require(board.moves.first)
        #expect(ExpectedPlace(move.source) == source && ExpectedPlace(move.destination) == destination)
    }

    /// The space of a group that has just got an item may still be there: the end of it is not 0 then.
    @Test func anEmptyGroupThatHasJustGotAnItemTakesAtItsEnd() throws {
        let board = Board()
        board.tell("c", [9])
        board.drag(from: CGPoint(x: 10, y: 20), to: CGPoint(x: 10, y: 196))
        let move = try #require(board.moves.first)
        #expect(ExpectedPlace(move.destination) == ExpectedPlace("c", 1, 9, nil))
    }

    @Test func aDropInItsOwnPlaceIsNoMove() {
        for y in [25.0, 45, 75, 85] {
            let board = Board()
            board.drag(from: CGPoint(x: 10, y: 60), to: CGPoint(x: 10, y: y))
            #expect(board.moves.isEmpty, "at \(y)")
        }
    }

    /// An item that is put beside itself in another group, as an app whose groups list it twice would have it.
    @Test func anItemIsNeverItsOwnNeighbor() {
        let groups = [PlainGroup(id: "a", items: [1, 2].map(PlainItem.init)), PlainGroup(id: "b", items: [1, 3].map(PlainItem.init))]
        #expect(LazyReorderMove(itemID: 1, toGroupID: "b", beforeItemID: 3, in: groups, items: \.items) == nil)
    }

    /// Four ids beside the two places, and what it takes to find the item and the row: not more in a long group.
    @Test func aPlaceReadsFewIDsHoweverLongTheGroup() throws {
        let state = DragState<Int, String>(), list = CGRect(x: 0, y: 0, width: 100, height: 400), reads = ReadCounter()
        state.containerBounds = list
        state.updateGroupOrder(["a"])
        state.updateItems(GroupItems(CountedItems(reads: reads, count: 10_000)), for: "a")
        for index in 5_000..<5_008 {
            let record = RowRecord<Int, String>()
            state.appeared(index, record)
            state.placed(RowFrame(id: index, group: "a", frame: CGRect(x: 0, y: CGFloat(index - 5_000) * 40, width: 100, height: 40), viewport: list), record)
        }
        var moves: [LazyReorderMove<Int, String>] = []
        // With the third movement the drag has found its item, as any drag has by the release.
        for _ in 0..<3 { state.drag(from: CGPoint(x: 10, y: 20), to: CGPoint(x: 10, y: 190), takesPicture: true) }
        reads.count = 0
        state.drop(at: CGPoint(x: 10, y: 190)) { moves.append($0) }
        let move = try #require(moves.first)
        #expect(move.source.indexInGroup == 5_000 && move.destination.indexInGroup == 5_004)
        #expect(reads.count < 40, "\(reads.count) ids read")
    }

    /// The app changed its data right before the release, and the list was not evaluated yet.
    @Test func applyHandsBackThePlacesOfTheAppsData() throws {
        let board = Board()
        var data = board.groups
        data[0].items.insert(PlainItem(id: 9), at: 0)
        board.drag(from: CGPoint(x: 10, y: 60), to: CGPoint(x: 10, y: 5))
        let move = try #require(board.moves.first)
        #expect(move.source.indexInGroup == 1, "as the list knew it")
        let before = data
        let handedBack = try #require(move.apply(to: &data, items: \.items))
        #expect(ExpectedPlace(handedBack.source) == ExpectedPlace(of: 2, in: before) && handedBack.source.indexInGroup == 2)
        #expect(ExpectedPlace(handedBack.destination) == ExpectedPlace(of: 2, in: data) && handedBack.destination.indexInGroup == 1)
        // Done already, and the item gone.
        let twice = move.apply(to: &data, items: \.items)
        #expect(twice == nil)
        data[0].items.removeAll { $0.id == 2 }
        let gone = move.apply(to: &data, items: \.items)
        #expect(gone == nil)
    }

    @Test func reversedMovePutsTheItemBack() throws {
        let start = [PlainGroup(id: "a", items: [1, 2, 3].map(PlainItem.init)), PlainGroup(id: "b", items: [4].map(PlainItem.init)), PlainGroup(id: "c", items: [])]
        for itemID in 1...4 {
            for group in start {
                for beforeItemID in [nil] + group.items.map(\.id) {
                    var groups = start
                    let made = LazyReorderMove(itemID: itemID, toGroupID: group.id, beforeItemID: beforeItemID, in: start, items: \.items)?.apply(to: &groups, items: \.items)
                    guard let made else { continue }
                    let undone = made.reversedMove.apply(to: &groups, items: \.items)
                    #expect(undone?.destination == made.source && groups.map(\.items) == start.map(\.items), "\(made)")
                }
            }
        }
        var items = [1, 2, 3].map(PlainItem.init)
        let made = try #require(LazyReorderMove(itemID: 1, beforeItemID: 3, in: items)?.apply(to: &items))
        // The item that followed it is gone.
        items.removeAll { $0.id == 2 }
        let undone = made.reversedMove.apply(to: &items)
        #expect(undone == nil && items.map(\.id) == [1, 3])
    }
}

extension HiddenWindowGroupsTests {
    /// A group far out of view is still told of its changes, so what the move says of the source is right.
    @Test func aGroupOutOfViewTellsOfItsChanges() async throws {
        let model = ListModel((0..<20).map { groupID in ItemGroup(id: groupID, items: (groupID * 100..<groupID * 100 + 50).map { Item(id: $0) }) })
        let list = HiddenWindowList(model)
        defer { list.close() }
        // Item 5 of group 0, below a heading of 36.
        let start = CGPoint(x: 40, y: 256)
        list.hold(from: start, at: CGPoint(x: 40, y: 300))
        let clip = try #require(list.scrollView).contentView
        for _ in 0..<80 {
            clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + 250))
            list.view.layoutSubtreeIfNeeded()
        }
        list.waitUntilStill()
        #expect(list.state.rowRecords[0]?.row == nil || list.state.rowRecords[0]?.isFrameOutdated == true, "group 0 is far out of view")
        model.groups[0].items.insert(Item(id: 9_999), at: 0)
        list.waitUntilStill()
        let target = try #require(list.state.rowRecords.values.compactMap(\.row).filter { $0.frame.minY > 100 && $0.frame.maxY < 300 }.min { $0.frame.minY < $1.frame.minY })
        let point = CGPoint(x: 40, y: target.frame.minY + 5)
        list.hold(from: start, at: point)
        list.drop(point)
        let move = try #require(model.moves.first)
        #expect(move.source.groupID == 0 && move.source.indexInGroup == 6 && move.source.previousItemID == 4 && move.source.nextItemID == 6)
        #expect(move.destination.nextItemID == target.id)
    }
}

private extension Array where Element == PlainItem {
    /// The plain way to do it, with the standard library's offsets.
    mutating func move(itemID: Int, toOffset: Int) {
        guard let from = firstIndex(where: { $0.id == itemID }) else { return }
        let moved = remove(at: from)
        insert(moved, at: from < toOffset ? toOffset - 1 : toOffset)
    }
}

nonisolated private final class ReadCounter { var count = 0 }

/// Items with their index as their id, which counts how often one is read.
nonisolated private struct CountedItems: RandomAccessCollection {
    let reads: ReadCounter
    let count: Int
    var startIndex: Int { 0 }
    var endIndex: Int { count }

    subscript(position: Int) -> PlainItem {
        reads.count += 1
        return PlainItem(id: position)
    }
}
