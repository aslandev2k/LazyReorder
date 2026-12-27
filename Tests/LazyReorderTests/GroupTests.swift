import AppKit
import SwiftUI
import Synchronization
import Testing
@testable import LazyReorder

/// Which place the pointer means, from plain values: rows of 40, headings of 36, empty groups of 32.
struct DropTargetTests {
    private typealias Target = DropTarget<Int, String>
    private let view = CGRect(x: 0, y: 0, width: 300, height: 400)

    private struct Shown {
        var rows: [RowFrame<Int, String>] = []
        var spaces: [SpaceFrame<String>] = []
    }

    /// Groups under each other, named a, b, c and so on.
    private func shown(_ groups: [[Int]], heading: CGFloat = 36, from top: CGFloat = 0) -> Shown {
        var shown = Shown(), y = top
        for (group, items) in zip("abcdefgh".map(String.init), groups) {
            y += heading
            func frame(_ height: CGFloat) -> CGRect { defer { y += height }; return CGRect(x: 20, y: y, width: 200, height: height) }
            for id in items { shown.rows.append(RowFrame(id: id, group: group, frame: frame(40), visible: view)) }
            if items.isEmpty { shown.spaces.append(SpaceFrame(group: group, frame: frame(32), visible: view)) }
        }
        return shown
    }

    private func target(_ y: CGFloat, x: CGFloat = 50, _ shown: Shown) -> Target? {
        let target = Target.find(at: CGPoint(x: x, y: y), in: view, rows: shown.rows, spaces: shown.spaces)
        #expect(target == Target.find(at: CGPoint(x: x, y: y), in: view, rows: shown.rows.reversed(), spaces: shown.spaces.reversed()), "whatever order they come in")
        return target
    }

    private func words(_ target: Target?) -> String {
        switch target {
        case .beside(let place): "\(place.isAfter ? "after" : "before") \(place.row) in \(place.group)"
        case .emptyGroup(let group, _): "into \(group)"
        case .heading(let group, _): "onto \(group)"
        case nil: "nowhere"
        }
    }

    /// a: 36-68, b: 104-144
    @Test(arguments: [(0.0, "into a"), (36, "into a"), (51, "into a"), (67, "into a"), (85, "into a"), (87, "before 1 in b"), (123, "before 1 in b"), (125, "after 1 in b")])
    func theFirstGroupIsEmpty(y: CGFloat, expected: String) { #expect(words(target(y, shown([[], [1]]))) == expected) }

    /// a: 36-76, b: 112-144, and nothing below
    @Test(arguments: [(75.0, "after 1 in a"), (93, "after 1 in a"), (95, "into b"), (113, "into b"), (143, "into b"), (399, "into b")])
    func theLastGroupIsEmpty(y: CGFloat, expected: String) { #expect(words(target(y, shown([[1], []]))) == expected) }

    /// a: 36-76, b: 112-144, c: 180-212, d: 248-288
    @Test(arguments: [(95.0, "into b"), (161, "into b"), (163, "into c"), (229, "into c"), (231, "before 2 in d")])
    func twoAreEmptyInARow(y: CGFloat, expected: String) { #expect(words(target(y, shown([[1], [], [], [2]]))) == expected) }

    @Test func anEmptyGroupHasAnAreaAndNoLine() throws {
        let all = shown([[1], [], [2]])
        // One place, whatever half of it: nothing is before or after.
        let upper = try #require(target(113, all)), lower = try #require(target(143, all))
        #expect(upper == lower && upper.line == nil && upper.area == CGRect(x: 20, y: 112, width: 200, height: 32) && upper.group == "b")
        let beside = try #require(target(50, all))
        #expect(beside.line != nil && beside.area == nil && beside.group == "a")
    }

    /// The end of the group above and the start of the one below: the height of the heading apart.
    @Test func theLineIsOnTheSideOfTheHeadingItMeans() throws {
        let all = shown([[1, 2], [3]])
        let end = try #require(target(130, all)), start = try #require(target(138, all))
        #expect(words(end) == "after 2 in a" && words(start) == "before 3 in b")
        #expect(end.line?.midY == 116 && start.line?.midY == 152)
    }

    /// With no heading both are at the same height: the half of the row says which.
    @Test func withNoHeadingTheHalfOfTheRowSaysWhichGroup() throws {
        let all = shown([[1], [2]], heading: 0)
        let end = try #require(target(38, all)), start = try #require(target(42, all))
        #expect(words(end) == "after 1 in a" && words(start) == "before 2 in b" && end.line == start.line)
    }

    @Test func onlyTheSeenPartOfASpaceIsPainted() {
        #expect(target(5, shown([[], [1]], from: -50))?.area == CGRect(x: 20, y: 0, width: 200, height: 18))
    }

    /// Nothing that can't be seen takes an item. The pointer is in the last heading, nearer to the space than to the row.
    @Test(arguments: [(0.0, false), (1, false), (7, false), (8, true), (20, true)]) func aSpaceCountsWhenEightPointsOfItAreSeen(seen: CGFloat, counts: Bool) throws {
        // At the bottom: the row at 292-332, the space from 400 - seen on.
        let row = RowFrame(id: 1, group: "a", frame: CGRect(x: 20, y: 292, width: 200, height: 40), visible: view)
        let below = SpaceFrame(group: "b", frame: CGRect(x: 20, y: 400 - seen, width: 200, height: 32), visible: view)
        // At the top: the space up to seen, the row at 68-108.
        let under = RowFrame(id: 1, group: "a", frame: CGRect(x: 20, y: 68, width: 200, height: 40), visible: view)
        let above = SpaceFrame(group: "b", frame: CGRect(x: 20, y: seen - 32, width: 200, height: 32), visible: view)
        for (y, row, space, words) in [(399.0, row, below, "after 1 in a"), (1, under, above, "before 1 in a")] {
            let target = target(y, Shown(rows: [row], spaces: [space]))
            #expect(self.words(target) == (counts ? "into b" : words), "\(seen) seen, at \(y)")
            #expect(counts ? target?.area?.height == seen : target?.line != nil && target?.area == nil)
            // With no row to go beside there is no place at all.
            #expect(self.words(self.target(y, Shown(spaces: [space]))) == (counts ? "into b" : "nowhere"))
        }
    }

    /// Lower than that, all of it has to be seen. With no height, or none of its width, it never counts.
    @Test func aLowSpaceCountsWhenAllOfItIsSeen() {
        func words(_ frame: CGRect) -> String { self.words(target(399, Shown(spaces: [SpaceFrame(group: "a", frame: frame, visible: view)]))) }
        #expect(words(CGRect(x: 20, y: 395, width: 200, height: 5)) == "into a" && words(CGRect(x: 20, y: 396, width: 200, height: 5)) == "nowhere")
        #expect(words(CGRect(x: 20, y: 380, width: 200, height: 0)) == "nowhere" && words(CGRect(x: 320, y: 360, width: 200, height: 32)) == "nowhere")
    }

    @Test func outsideThereIsNoTarget() {
        let all = shown([[1], []])
        #expect(target(-1, all) == nil && target(401, all) == nil && target(120, x: 301, all) == nil && target(20, Shown()) == nil)
        // The list with the empty group ends before the container does.
        let short = CGRect(x: 0, y: 0, width: 300, height: 100)
        #expect(target(150, Shown(spaces: [SpaceFrame(group: "a", frame: CGRect(x: 0, y: 36, width: 300, height: 32), visible: short)])) == nil)
        // It does not scroll.
        #expect(target(150, Shown(spaces: [SpaceFrame(group: "a", frame: CGRect(x: 0, y: 36, width: 300, height: 32), visible: nil)]))?.group == "a")
    }

    /// The list is told its new size later in the turn: until then the heights the space had count as well, and no other.
    @Test func aSpaceThatChangesIsAllOfItsListBeforeThatKnowsItsSize() {
        func space(_ height: CGFloat) -> SpaceFrame<String> {
            SpaceFrame(group: "a", frame: CGRect(x: 0, y: 0, width: 300, height: height), visible: CGRect(x: 0, y: 0, width: 300, height: 400))
        }
        func isWhole(_ space: SpaceFrame<String>, _ content: CGFloat) -> Bool { space.holding(CGSize(width: 300, height: content)).isWholeList }
        var last = space(100).following(space(70).following(space(40)))
        for content in [40, 70, 100] as [CGFloat] { #expect(isWhole(last, content), "\(content)") }
        for content in [30, 140] as [CGFloat] { #expect(!isWhole(last, content), "\(content)") }
        // Only moved: it is still not known to the list.
        #expect(isWhole(space(100).following(last), 40) && space(100).following(space(100)).old == nil)
        last.old = nil
        #expect(isWhole(last, 100) && !isWhole(last, 40))
    }

    /// The space may be told to be gone a little after the first row is there.
    @Test func whereARowHasComeTheSpaceNoLongerCounts() {
        var all = shown([[1]])
        all.spaces = [SpaceFrame(group: "a", frame: CGRect(x: 20, y: 36, width: 200, height: 32), visible: view)]
        #expect(words(target(40, all)) == "before 1 in a" && words(target(65, all)) == "after 1 in a")
    }
}

/// A group id that counts how often one is looked at.
private nonisolated struct CountedID: Hashable, Sendable {
    static let looks = Mutex(0)
    let number: Int
    static func == (one: Self, other: Self) -> Bool {
        looks.withLock { $0 += 1 }
        return one.number == other.number
    }
    func hash(into hasher: inout Hasher) {
        Self.looks.withLock { $0 += 1 }
        hasher.combine(number)
    }
    /// The number itself: no two of them fall together by chance, so the count is the same in every run.
    func _rawHashValue(seed: Int) -> Int {
        Self.looks.withLock { $0 += 1 }
        return number
    }
}

/// The drag without any view: a has 1 and 2 at 36-116, b is empty at 152-184, c has 3 at 220-260.
struct GroupStateTests {
    private struct Thing: Identifiable { let id: Int }

    private final class List<GroupID: Hashable & Sendable> {
        let state = DragState<Int, GroupID>()
        var moves: [LazyReorderMove<Int, GroupID>] = []
        private(set) var links: [Int: RowLink<Int, GroupID>] = [:]
        private(set) var spaces: [GroupID: SpaceLink<Int, GroupID>] = [:]
        let area = CGRect(x: 0, y: 0, width: 100, height: 400)

        init(_ order: [GroupID], a: GroupID, b: GroupID, c: GroupID) {
            state.bounds = area
            state.note(order: order)
            items([1, 2], in: a)
            items([], in: b)
            items([3], in: c)
            row(1, a, 36)
            row(2, a, 76)
            space(b, 152)
            row(3, c, 220)
        }

        func items(_ ids: [Int], in group: GroupID) { state.note(GroupItems(ids.map(Thing.init)), for: group) }

        func row(_ id: Int, _ group: GroupID, _ y: CGFloat) {
            let link = RowLink<Int, GroupID>()
            links[id] = link
            state.appeared(id, link)
            state.placed(RowFrame(id: id, group: group, frame: CGRect(x: 0, y: y, width: 100, height: 40), visible: area), link)
        }

        func space(_ group: GroupID, _ y: CGFloat) {
            let link = spaces[group] ?? SpaceLink()
            spaces[group] = link
            state.appeared(group, link)
            state.placed(SpaceFrame(group: group, frame: CGRect(x: 0, y: y, width: 100, height: 32), visible: area), link)
        }

        func takeDown(_ id: Int) { if let link = links[id] { state.disappeared(id, link) } }
        func takeDown(space group: GroupID) { if let link = spaces[group] { state.disappeared(group, link) } }
        func drag(_ from: CGFloat, _ to: CGFloat) { for _ in 0..<2 { state.drag(from: CGPoint(x: 10, y: from), to: CGPoint(x: 10, y: to), takesPicture: true) } }
        func drop(_ y: CGFloat) { state.drop(at: CGPoint(x: 10, y: y)) { self.moves.append($0) } }
        var isClean: Bool { state.held == nil && state.line == nil && state.area == nil && state.picture == nil && links.values.allSatisfy { $0.isDimmed != true } }
    }

    private let list = List(["a", "b", "c"], a: "a", b: "b", c: "c")

    @Test func anEmptyGroupTakesAnItemOnce() {
        list.drag(50, 160)
        #expect(list.state.area == CGRect(x: 0, y: 152, width: 100, height: 32) && list.state.line == nil && list.moves.isEmpty)
        // On to a row, and back.
        list.drag(50, 225)
        #expect(list.state.area == nil && list.state.line?.midY == 220)
        list.drag(50, 160)
        #expect(list.state.area != nil && list.state.line == nil)
        list.drop(160)
        #expect(list.moves == [LazyReorderMove(item: 1, group: "b", before: nil)] && list.isClean)
    }

    @Test(arguments: [(225.0, 3), (255, nil)] as [(CGFloat, Int?)]) func aGroupTakesAnItemAtItsStartAndEnd(y: CGFloat, before: Int?) {
        list.drag(50, y)
        list.drop(y)
        #expect(list.moves == [LazyReorderMove(item: 1, group: "c", before: before)])
    }

    /// Down to nothing but itself, a group is no empty one.
    @Test(arguments: [225.0, 255, 390]) func aloneInItsGroupItsOwnPlaceIsNoMove(y: CGFloat) {
        list.drag(230, y)
        list.drop(y)
        #expect(list.moves.isEmpty && list.isClean)
    }

    @Test func aCancelOverAnEmptyGroupLeavesNothing() {
        list.drag(50, 160)
        #expect(list.state.area != nil)
        list.state.cancel()
        #expect(list.isClean && list.moves.isEmpty)
    }

    @Test func theHeldItemsGroupIsDeleted() async throws {
        list.drag(50, 160)
        list.state.note(order: ["b", "c"])
        try await sleepUntil("the item of the deleted group is let go", every: .milliseconds(5), seen: { list.state.held }, isSo: { list.state.held == nil })
        #expect(list.isClean)
        list.drop(160)
        #expect(list.moves.isEmpty)
    }

    /// What was known of a deleted group is not kept. It may come back, by undo for example.
    @Test func aGroupThatIsGoneIsForgottenAndCanComeBack() async throws {
        list.drag(50, 225)
        list.state.note(order: ["b", "c"])
        #expect(Set(list.state.groups.keys) == ["b", "c"])
        try await sleepUntil("the item of the deleted group is let go", every: .milliseconds(5), seen: { list.state.held }, isSo: { list.state.held == nil })
        #expect(list.isClean)
        list.drop(225)
        #expect(list.moves.isEmpty)
        list.state.note(order: ["a", "b", "c"])
        list.items([1, 2], in: "a")
        list.drag(50, 225)
        list.drop(225)
        list.drag(230, 50)
        list.drop(50)
        #expect(list.moves == [LazyReorderMove(item: 1, group: "c", before: 3), LazyReorderMove(item: 3, group: "a", before: 1)])
    }

    /// The release comes right after it, before anything else had its turn.
    @Test func theHeldItemsGroupIsDeletedJustBeforeTheRelease() {
        list.drag(50, 160)
        list.state.note(order: ["b", "c"])
        list.drop(160)
        #expect(list.moves.isEmpty && list.isClean)
    }

    /// Its space goes, or only its id does: the place is worked out again with the pointer standing still.
    @Test func theGroupUnderThePointerIsDeleted() async throws {
        list.drag(50, 160)
        list.takeDown(space: "b")
        #expect(list.state.area == nil && list.state.line?.midY == 116)
        list.space("b", 152)
        #expect(list.state.area != nil)
        list.state.note(order: ["a", "c"])
        try await sleepUntil("the background of the deleted group is gone", every: .milliseconds(5), seen: { list.state.area }, isSo: { list.state.area == nil })
        #expect(list.state.area == nil && list.state.line == nil && list.state.held == 1)
        list.drop(160)
        #expect(list.moves.isEmpty && list.isClean)
    }

    /// In the list, but not among the ids.
    @Test func anUnknownGroupTakesNoneAndGivesNoneAway() async throws {
        #expect(!list.state.isToldOfUnknown)
        let list = List(["a"], a: "a", b: "b", c: "c")
        for y in [160.0, 225, 255] {
            list.drag(50, y)
            #expect(list.state.held == 1 && list.state.line == nil && list.state.area == nil)
            list.drop(y)
        }
        list.drag(230, 50)
        #expect(list.state.held == nil)
        list.drop(50)
        #expect(list.moves.isEmpty && list.isClean)
        // The group that is known still works.
        list.drag(50, 110)
        list.drop(110)
        #expect(list.moves.count == 1)
        try await sleepUntil("the app is told of the unknown group", every: .milliseconds(5), seen: { list.state.isToldOfUnknown }, isSo: { list.state.isToldOfUnknown })
        #expect(list.state.isToldOfUnknown)
    }

    /// The rows of a new group may be told of before its id is.
    @Test func aGroupThatIsNamedInTheSameTurnIsNoMistake() async throws {
        list.items([7], in: "d")
        list.state.note(order: ["a", "b", "c", "d"])
        // Another list, whose new group is never named, is told of it later: so this one has had its turn to be told too.
        let other = List(["a", "b", "c"], a: "a", b: "b", c: "c")
        other.items([7], in: "d")
        try await sleepUntil("the other list is told of its unknown group", every: .milliseconds(5), seen: { other.state.isToldOfUnknown }, isSo: { other.state.isToldOfUnknown })
        #expect(!list.state.isToldOfUnknown)
    }

    /// SwiftUI makes a row ready before it is in view, and tells its place then, but not that it is there.
    @Test func aRowThatWasReadyBeforeItWasInViewFollowsItsItem() {
        let state = list.state, link = RowLink<Int, String>()
        guard let old = state.groups["a"] else { Issue.record("the group is not known"); return }
        link.enter("a", old)
        state.placed(RowFrame(id: 9, group: "a", frame: CGRect(x: 0, y: 400, width: 100, height: 40), visible: list.area), link)
        #expect(state.links[9] == nil)
        list.items([1, 2], in: "a")
        list.items([3, 9], in: "c")
        // Told while the row is not known yet.
        state.follow()
        state.appeared(9, link)
        #expect(link.group == "c" && link.items !== old && link.items === state.groups["c"])
    }

    /// With 1,000 groups a pointer move looks at as many ids as with three.
    @Test func aPointerMoveDoesNotLookThroughTheIDs() {
        func looks(_ count: Int) -> (move: Int, sameIDs: Int) {
            let ids = (0..<count).map(CountedID.init), list = List(ids, a: ids[count - 3], b: ids[count - 2], c: ids[count - 1])
            list.drag(50, 160)
            func looks(_ work: () -> Void) -> Int {
                CountedID.looks.withLock { $0 = 0 }
                work()
                return CountedID.looks.withLock { $0 }
            }
            let move = looks { for y in stride(from: 40.0, through: 380, by: 10) { list.state.drag(from: CGPoint(x: 10, y: 50), to: CGPoint(x: 10, y: y), takesPicture: true) } }
            #expect(list.state.held == 1)
            return (move, looks { list.state.note(order: ids.map { CountedID(number: $0.number) }) })
        }
        let few = looks(3), many = looks(1_000)
        #expect(few.move > 0 && many.move < few.move + 100, "\(few.move) and \(many.move) in 35 moves")
        #expect(many.sameIDs >= 1_000, "the count can see a look through all of them")
    }
}

/// Real lists in a window that is never shown. A heading is 36 high, a row 40, an empty group 32.
@Suite(.serialized) struct ShownGroupsTests {
    /// Item 5 is the red one.
    private func list(_ groups: [[Int]]) -> ShownList {
        ShownList(Model(groups.enumerated().map { group, items in Part(id: group, items: items.map { Item(id: $0) }) }))
    }

    private func order(_ list: ShownList) -> [[Int]] { list.model.parts.map { $0.items.map(\.id) } }

    /// How strong the color of the area is there: 0 is none.
    private func tint(_ list: ShownList, _ y: Int, x: Int = 290) -> CGFloat {
        guard let color = list.picture().colorAt(x: x, y: y) else { return -1 }
        return color.greenComponent > color.redComponent + 0.3 ? color.alphaComponent : 0
    }

    @Test func onlyTheEmptyGroupsNearTheVisibleAreaAreBuilt() {
        let list = list([[5]] + Array(repeating: [], count: 1_000))
        defer { list.close() }
        // 400 points, 68 for each group.
        #expect((4...12).contains(list.state.spaces.count), "\(list.state.spaces.count)")
        list.drag(CGPoint(x: 40, y: 50), CGPoint(x: 40, y: 200))
        for y in stride(from: 0.0, through: 60_000, by: 400) { list.scroll(to: y) }
        list.settle()
        #expect((4...12).contains(list.state.spaces.count), "\(list.state.spaces.count)")
        #expect((list.scroller?.contentView.bounds.minY ?? 0) > 50_000 && list.state.held == 5)
        #expect(list.state.spaces.values.allSatisfy { ($0.space?.frame.maxY ?? -999) > -100 && ($0.space?.frame.minY ?? 999) < 500 })
        list.drop(CGPoint(x: 40, y: 200))
        #expect(list.model.moves.count == 1 && list.model.moves[0].group > 700)
    }

    struct Way: Sendable { let groups: [[Int]], from: CGFloat, to: CGFloat, after: [[Int]], top: Int }

    /// Every place in another group, and the empty ones first, last and two in a row. The picture after one turn is right.
    @Test(arguments: [
        // Item 5 at 36, b at 112 to 232: start, middle, end.
        Way(groups: [[5, 1], [2, 3, 4]], from: 50, to: 160, after: [[1], [5, 2, 3, 4]], top: 112),
        Way(groups: [[5, 1], [2, 3, 4]], from: 50, to: 185, after: [[1], [2, 5, 3, 4]], top: 152),
        Way(groups: [[5, 1], [2, 3, 4]], from: 50, to: 265, after: [[1], [2, 3, 4, 5]], top: 232),
        // Up, to the end of the group above, over the upper half of the heading.
        Way(groups: [[1], [2, 5]], from: 160, to: 85, after: [[1, 5], [2]], top: 76),
        // First, last, two in a row: the first and the second one.
        Way(groups: [[], [1, 5]], from: 150, to: 50, after: [[5], [1]], top: 36),
        Way(groups: [[1, 5], []], from: 90, to: 160, after: [[1], [5]], top: 112),
        Way(groups: [[1, 5], [], [], [2]], from: 90, to: 160, after: [[1], [5], [], [2]], top: 112),
        Way(groups: [[1, 5], [], [], [2]], from: 90, to: 235, after: [[1], [], [5], [2]], top: 180),
        // The last item leaves its group: that one has its empty space at once.
        Way(groups: [[5], [1]], from: 50, to: 140, after: [[], [1, 5]], top: 144),
    ]) func theFirstPictureAfterADropIsRight(way: Way) {
        let list = list(way.groups)
        defer { list.close() }
        let start = CGPoint(x: 40, y: way.from), end = CGPoint(x: 40, y: way.to), before = list.state.links.compactMapValues(\.row?.frame)
        list.drag(start, end)
        list.settle(2)
        #expect(list.state.held == 5 && list.model.moves.isEmpty && list.state.links.compactMapValues(\.row?.frame) == before)
        #expect((list.state.line == nil) != (list.state.area == nil))
        list.model.rowsEvaluated = 0
        list.drop(end)
        list.turn()
        #expect(order(list) == way.after && list.model.moves.count == 1)
        #expect(list.rows(.red) == way.top...way.top + 39 && list.column(290).count { $0 == .red } == 40)
        #expect(list.rows(.green, x: 200) == nil && list.rows(.pale) == nil && list.state.area == nil)
        // Its new row, twice at most: with its first state and with the one it sets itself.
        #expect(list.model.rowsEvaluated <= 2, "\(list.model.rowsEvaluated)")
        list.settle()
        #expect(Set(list.state.spaces.keys) == Set(way.after.indices.filter { way.after[$0].isEmpty }))
        // The next drag, of the same item: back over its own place.
        list.drag(CGPoint(x: 40, y: way.top + 10), CGPoint(x: 40, y: way.top + 15))
        #expect(list.state.held == 5)
        list.drop(CGPoint(x: 40, y: way.top + 15))
        #expect(list.model.moves.count == 1)
    }

    /// Only the one under the pointer is painted, under the picture, and nothing moves for it.
    @Test func theBackgroundOfTheEmptyGroupChanges() {
        // b: 152-184, c: 220-252
        let list = list([[1, 5], [], [], [2]])
        defer { list.close() }
        #expect(tint(list, 170) == 0 && tint(list, 235) == 0)
        list.drag(CGPoint(x: 40, y: 90), CGPoint(x: 40, y: 145))
        list.settle(2)
        // The picture is at 131 to 170, the rest of the area is seen under it.
        #expect(abs(tint(list, 180) - 0.15) < 0.03 && tint(list, 235) == 0 && list.column(290)[160] == .red)
        list.drag(CGPoint(x: 40, y: 90), CGPoint(x: 40, y: 205))
        list.settle(2)
        #expect(tint(list, 180) == 0 && abs(tint(list, 245) - 0.15) < 0.03)
        // No line anywhere.
        #expect(list.rows(.green, x: 200) == nil)
        list.drop(.init(x: -1, y: -1))
        list.settle(2)
        #expect(tint(list, 180) == 0 && tint(list, 245) == 0 && list.model.moves.isEmpty)
    }

    @Test func overAnEmptyGroupNoRowIsEvaluatedAgain() {
        let list = list([[1, 5], [], [], [2]])
        defer { list.close() }
        list.drag(CGPoint(x: 40, y: 90), CGPoint(x: 40, y: 90))
        list.settle()
        #expect(list.model.rowsEvaluated > 0 && list.state.rowsChecked > 0, "both counts go up in this list")
        list.model.rowsEvaluated = 0
        list.state.rowsChecked = 0
        for y in stride(from: 90.0, through: 300, by: 5) { list.drag(CGPoint(x: 40, y: 90), CGPoint(x: 40, y: y)); list.settle(1) }
        #expect(list.model.rowsEvaluated == 0 && list.state.rowsChecked == 0 && list.state.held == 5)
        list.drop(.init(x: -1, y: -1))
    }

    /// The control is the row under it, taken in the same way.
    @Test func aHeadingCantBeDragged() {
        let list = list([[1], [5]])
        defer { list.close() }
        for (y, held) in [(20.0, nil), (95, nil), (120, 5)] as [(CGFloat, Int?)] {
            list.drag(CGPoint(x: 40, y: y), CGPoint(x: 40, y: 200))
            #expect(list.state.held == held, "at \(y)")
            list.drop(.init(x: -1, y: -1))
        }
    }

    /// The first and the last picture of a group deleted by the app, with its item held or under the pointer.
    @Test func aDeletedGroupTakesItsItemOrItsPlaceWithIt() async throws {
        let list = list([[5], [], [1]])
        defer { list.close() }
        list.drag(CGPoint(x: 40, y: 50), CGPoint(x: 40, y: 125))
        list.settle(2)
        #expect(list.state.area?.minY == 112)
        list.model.parts.remove(at: 1)
        list.settle()
        try await list.waitForLater("the line is where the row of c now stands") { list.state.area == nil && list.state.line?.midY == 112 }
        // The row of c stands at 112 now.
        #expect(list.state.area == nil && list.state.line?.midY == 112 && list.state.held == 5)
        list.model.parts.remove(at: 0)
        list.settle()
        try await list.waitForLater("the drag is over, as the group of the held item is gone") { list.state.held == nil }
        #expect(list.state.held == nil && list.state.picture == nil && list.state.line == nil && list.state.area == nil)
        list.drop(CGPoint(x: 40, y: 125))
        #expect(list.model.moves.isEmpty)
    }

    /// Again and again, from group to group: each time it is known to be in the one it was dropped into.
    @Test func anItemThatWasMovedCanBeMovedOn() {
        let list = list([[5, 1], [2], [], [3]])
        defer { list.close() }
        // 5 at 36: into the second, the empty and the last group, and back to the first.
        for (from, to, after) in [
            (50.0, 160.0, [[1], [5, 2], [], [3]]), (125, 240, [[1], [2], [5], [3]]), (200, 270, [[1], [2], [], [5, 3]]), (260, 45, [[5, 1], [2], [], [3]]),
        ] {
            list.drag(CGPoint(x: 40, y: from), CGPoint(x: 40, y: to))
            #expect(list.state.held == 5)
            list.drop(CGPoint(x: 40, y: to))
            list.settle()
            #expect(order(list) == after, "from \(from) to \(to)")
            for row in list.state.links.values.compactMap(\.row) { #expect(after[row.group].contains(row.id), "\(row)") }
        }
        // SwiftUI alone would leave the row as it was in the first group, whatever the app changes.
        list.drag(CGPoint(x: 40, y: 50), CGPoint(x: 40, y: 160))
        list.drop(CGPoint(x: 40, y: 160))
        list.settle()
        list.model.parts[1].items[0].height = 80
        list.settle()
        #expect(list.state.links[5]?.row?.frame == CGRect(x: 0, y: 112, width: 300, height: 80) && list.rows(.red) == 112...191)
    }

    /// Out of sight when it goes and when it comes back.
    @Test(arguments: [0.0, 2_000]) func aGroupThatComesBackWorks(scrolled: CGFloat) async throws {
        let list = list([[5, 1], [2], [], Array(100..<200)])
        defer { list.close() }
        let first = list.model.parts[0]
        list.scroll(to: scrolled)
        list.model.parts.removeFirst()
        list.settle()
        #expect(Set(list.state.groups.keys).isSubset(of: [1, 2, 3]))
        list.model.parts.insert(first, at: 0)
        list.settle()
        list.scroll(to: 0)
        list.settle()
        // Out of it, and into it: 5 at 36, 1 at 76, 2 at 152.
        list.drag(CGPoint(x: 40, y: 50), CGPoint(x: 40, y: 160))
        list.drop(CGPoint(x: 40, y: 160))
        list.settle()
        #expect(order(list).prefix(2) == [[1], [5, 2]])
        list.drag(CGPoint(x: 40, y: 125), CGPoint(x: 40, y: 45))
        list.drop(CGPoint(x: 40, y: 45))
        #expect(order(list).prefix(2) == [[5, 1], [2]])
    }

    // MARK: A section that stays while its id changes

    /// Sections by their place, as with `ForEach(groups.indices, id: \.self)`: another group comes into the same views.
    private struct ByPlace: View {
        let model: Model
        let state: DragState<Int, Int>

        var body: some View {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.parts.indices, id: \.self) { place in
                        Color.white.frame(height: 36)
                        LazyReorderForEach(model.parts[place].items, in: model.parts[place].id) { TestRow(item: $0, model: model) }
                    }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groups: model.parts.map(\.id), pulse: false, move: { model.moves.append($0); $0.apply(to: &model.parts, items: \.items) }, picture: nil, state: state
            ))
        }
    }

    /// 5 at 36, 1 at 76, then an empty group at 152 and one at 220.
    private func byPlace() -> (model: Model, state: DragState<Int, Int>, window: NSWindow) {
        let model = Model([Part(id: 0, items: [Item(id: 5), Item(id: 1)]), Part(id: 1, items: []), Part(id: 2, items: [])]), state = DragState<Int, Int>()
        return (model, state, window(ByPlace(model: model, state: state), state))
    }

    private func drop(_ from: CGFloat, _ to: CGFloat, _ model: Model, _ state: DragState<Int, Int>) {
        for _ in 0..<2 { state.drag(from: CGPoint(x: 40, y: from), to: CGPoint(x: 40, y: to), takesPicture: true) }
        state.drop(at: CGPoint(x: 40, y: to)) { model.moves.append($0) }
    }

    @Test func anEmptyGroupWhoseIDChangesInPlaceIsTheNewOne() {
        let (model, state, window) = byPlace()
        defer { window.contentView = nil }
        #expect(Set(state.spaces.keys) == [1, 2])
        model.parts[1] = Part(id: 7, items: [])
        settle(window, state)
        #expect(Set(state.spaces.keys) == [2, 7] && state.spaces[7]?.space?.frame.minY == 152)
        drop(50, 160, model, state)
        #expect(model.moves == [LazyReorderMove(item: 5, group: 7, before: nil)])
    }

    @Test func twoEmptyGroupsThatAreSwappedAreToldApart() {
        let (model, state, window) = byPlace()
        defer { window.contentView = nil }
        model.parts.swapAt(1, 2)
        settle(window, state)
        #expect(state.spaces.mapValues { $0.space?.frame.minY } == [2: 152, 1: 220] && state.spaces.allSatisfy { $0.key == $0.value.space?.group })
        drop(50, 160, model, state)
        drop(50, 230, model, state)
        #expect(model.moves.map(\.group) == [2, 1])
    }

    @Test func rowsWhoseGroupChangesItsIDAreInTheNewOne() {
        let (model, state, window) = byPlace()
        defer { window.contentView = nil }
        model.parts[0] = Part(id: 9, items: model.parts[0].items)
        settle(window, state)
        #expect(state.links.values.allSatisfy { $0.row?.group == 9 } && state.links.count == 2)
        drop(50, 110, model, state)
        #expect(model.moves == [LazyReorderMove(item: 5, group: 9, before: nil)])
    }

    @Observable final class Goal { var item: Int? }

    /// The row's id says its group too. An app still scrolls to an item by the item's own id, also to one never built.
    @Test func anAppCanScrollToAnItemByItsID() throws {
        struct Scrolled: View {
            let goal: Goal
            let content: AnyView
            var body: some View {
                ScrollViewReader { reader in
                    content.onChange(of: goal.item) { if let item = $1 { reader.scrollTo(item, anchor: .top) } }
                }
            }
        }
        let model = Model.long(), state = DragState<Int, Int>(), goal = Goal()
        let window = window(Scrolled(goal: goal, content: AnyView(TestList<EmptyView>(model: model, state: state, picture: nil))), state)
        defer { window.contentView = nil }
        for item in [3, 260, 7_777] {
            #expect(item == 3 || state.links[item] == nil)
            goal.item = item
            settle(window, state, 20)
            #expect(abs(try #require(state.links[item]?.row?.frame.minY)) < 1, "item \(item)")
        }
    }

    // MARK: What the app shows in an empty group

    private func settle(_ window: NSWindow, _ state: DragState<Int, Int>, _ turns: Int = 6) {
        turnUntil(still: turns, seen: { Seen(state) }) { window.contentView?.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
    }

    /// Never put on screen.
    private func window(_ view: some View, _ state: DragState<Int, Int>) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        window.contentView = host
        settle(window, state, 20)
        return window
    }

    /// Item 5 in group 0, at 0 to 40, then nothing but empty groups.
    private struct OwnEmpty<Empty: View>: View {
        let model: Model
        let state: DragState<Int, Int>
        let empty: () -> Empty

        var body: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(model.parts) { part in
                        LazyReorderForEach(part.items, in: part.id) { TestRow(item: $0, model: model) } empty: { empty() }
                    }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groups: model.parts.map(\.id), pulse: false, move: { model.moves.append($0) }, picture: nil, state: state
            ))
        }
    }

    private func own(_ groups: Int, @ViewBuilder empty: @escaping () -> some View) -> (model: Model, state: DragState<Int, Int>, window: NSWindow) {
        let model = Model([Part(id: 0, items: [Item(id: 5)])] + (1..<groups).map { Part(id: $0, items: []) }), state = DragState<Int, Int>()
        return (model, state, window(OwnEmpty(model: model, state: state, empty: empty), state))
    }

    /// Its own size and place, as in any stack: the area is as wide as it is.
    @Test func theAppsOwnViewIsShownAndTakesTheItem() {
        let (model, state, window) = own(3) { Color.blue.frame(width: 120, height: 50) }
        defer { window.contentView = nil }
        #expect(state.spaces.mapValues { $0.space?.frame } == [1: CGRect(x: 0, y: 40, width: 120, height: 50), 2: CGRect(x: 0, y: 90, width: 120, height: 50)])
        #expect(state.spaces[1]?.space?.visible == CGRect(x: 0, y: 0, width: 300, height: 400) && !state.isToldOfUnknown)
        // Beside it, but at its height.
        for _ in 0..<2 { state.drag(from: CGPoint(x: 200, y: 20), to: CGPoint(x: 200, y: 100), takesPicture: true) }
        #expect(state.held == 5 && state.area == CGRect(x: 0, y: 90, width: 120, height: 50) && state.line == nil)
        state.drop(at: CGPoint(x: 200, y: 100)) { model.moves.append($0) }
        #expect(model.moves == [LazyReorderMove(item: 5, group: 2, before: nil)] && state.area == nil)
    }

    @Test func wideTextGivesAWideArea() {
        let (_, state, window) = own(2) { Text("No items").frame(maxWidth: .infinity, alignment: .leading) }
        defer { window.contentView = nil }
        #expect(state.spaces[1]?.space?.frame.width == 300)
    }

    @Observable final class Hint { var isShown = false }

    /// Nothing given, or nothing inside what is given: 32 points of nothing, as wide as the list. It follows what the app shows.
    @Test func withNothingToShowThereIsStillASpace() {
        let hint = Hint()
        let (model, state, window) = own(3) { if hint.isShown { Color.blue.frame(width: 120, height: 50) } }
        defer { window.contentView = nil }
        #expect(state.spaces.mapValues { $0.space?.frame } == [1: CGRect(x: 0, y: 40, width: 300, height: 32), 2: CGRect(x: 0, y: 72, width: 300, height: 32)])
        drop(20, 80, model, state)
        #expect(model.moves.map(\.group) == [2])
        hint.isShown = true
        settle(window, state)
        #expect(state.spaces.mapValues { $0.space?.frame } == [1: CGRect(x: 0, y: 40, width: 120, height: 50), 2: CGRect(x: 0, y: 90, width: 120, height: 50)])
        hint.isShown = false
        settle(window, state)
        #expect(state.spaces[2]?.space?.frame == CGRect(x: 0, y: 72, width: 300, height: 32))
        let (_, plain, other) = own(2) { EmptyView() }
        defer { other.contentView = nil }
        #expect(plain.spaces[1]?.space?.frame == CGRect(x: 0, y: 40, width: 300, height: 32))
    }

    /// Of 1,000 empty groups only those near the visible area are asked for anything.
    @Test(arguments: [true, false]) func groupsOutOfSightAreNotAsked(isShown: Bool) {
        final class Asked { var count = 0 }
        let asked = Asked()
        let (_, state, window) = own(1_000) {
            let _ = asked.count += 1
            if isShown { Color.blue.frame(height: 32) }
        }
        defer { window.contentView = nil }
        // 400 points, 32 for each group.
        #expect((12...40).contains(state.groups.count) && (12...20).contains(state.spaces.count), "\(state.groups.count) told, \(state.spaces.count) built")
        #expect((12...60).contains(asked.count), "\(asked.count) asked")
    }
}
