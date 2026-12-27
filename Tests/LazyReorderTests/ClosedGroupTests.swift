import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private typealias Move = LazyReorderMove<Int, Int>

/// What the app says of its groups, and what their headings were told.
@Observable private final class Folds {
    /// The groups the app has open.
    var open: Set<Int>
    var openAfter: Duration? = .milliseconds(120)
    var close = LazyReorderClosing.atEnd
    var takesDrop = true
    /// Without it no group opts in.
    @ObservationIgnored var isOptedIn = true
    @ObservationIgnored var refusing: Set<Int> = []
    /// The groups the app gives no heading.
    @ObservationIgnored var headless: Set<Int> = []
    @ObservationIgnored var told: [Int: LazyReorderHeadingState] = [:]
    /// How often each heading was evaluated.
    @ObservationIgnored var headingsEvaluated: [Int: Int] = [:]
    init(_ open: Set<Int>) { self.open = open }
}

private struct FoldList: View {
    let model: Model, state: DragState<Int, Int>, folds: Folds
    var pulse = false
    var isSideBySide = false

    var body: some View {
        Group {
            if isSideBySide {
                HStack(spacing: 0) { ForEach(model.parts) { list([$0]) } }
            } else {
                list(model.parts)
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groups: model.parts.map(\.id), pulse: pulse, move: { model.moves.append($0); model.onMove(model, $0) }, picture: nil, state: state
        ))
        .lazyReorderHeadings(openAfter: folds.openAfter, close: folds.close, takesDrop: folds.takesDrop)
        .tint(Color(red: 0, green: 1, blue: 0))
        .environment(\._accessibilityReduceMotion, false)
    }

    private func list(_ parts: [Part]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(parts) { part in
                    if !folds.headless.contains(part.id) {
                        LazyReorderHeading(of: part.id) { heading in
                            let _ = folds.told[part.id] = heading
                            let _ = folds.headingsEvaluated[part.id, default: 0] += 1
                            Color(red: 0, green: 0, blue: 1).frame(height: 36)
                        }
                    }
                    LazyReorderForEach(
                        part.items, in: part.id, isOpen: folds.isOptedIn ? folds.open.contains(part.id) : nil,
                        canDrop: folds.refusing.contains(part.id) ? { _ in false } : nil
                    ) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
    }
}

/// Groups that are closed, or have nothing. A heading is 36 high and a row 40, so with `Self.model` the heading of
/// group 1 is at 156 to 192, that of group 2, which is empty, right below it, then those of groups 3 and 4.
@Suite(.serialized) struct ClosedGroupTests {
    /// Groups 1 and 4 are closed, group 2 is empty.
    private static func model(_ closed: Int = 5) -> Model {
        func part(_ id: Int, _ count: Int) -> Part { Part(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        return Model([part(0, 3), part(1, closed), part(2, 0), part(3, 1), part(4, 2)])
    }

    private static func folds() -> Folds { Folds([0, 2, 3]) }

    private func shown(_ model: Model, _ folds: Folds, pulse: Bool = false, isSideBySide: Bool = false) -> ShownList {
        let list = ShownList(model) { FoldList(model: $0, state: $1, folds: folds, pulse: pulse, isSideBySide: isSideBySide) }
        list.wait("the headings are there") { !list.state.headings.places.isEmpty }
        return list
    }

    private func heading(_ group: Int, in list: ShownList) -> CGRect? {
        list.state.headings.links.values.first { $0.group == group }?.place?.frame
    }

    private func row(_ item: Int, in list: ShownList) -> CGRect? { list.state.links[item]?.row?.frame }

    /// Item 1 of group 0, at 76 to 116, is held at this point.
    private func hold(_ point: CGPoint, in list: ShownList) {
        list.drag(CGPoint(x: 40, y: 96), point)
        // The headings are told in the next update.
        list.settle(2)
    }

    private func middle(of group: Int, in list: ShownList) throws -> CGPoint {
        let frame = try #require(heading(group, in: list))
        return CGPoint(x: 40, y: frame.midY)
    }

    private func opens(_ group: Int, in list: ShownList, _ folds: Folds) async throws {
        try await list.waitForLater("group \(group) opens") { folds.told[group]?.isOpenedByDrag == true && (list.state.links.values.contains { $0.row?.group == group } || list.state.spaces[group]?.space != nil) }
        list.settle()
    }

    private func letGo(_ list: ShownList) {
        list.state.cancel()
        list.state.ended(press: list.state.press)
        list.settle()
    }

    private func drop(_ point: CGPoint, in list: ShownList) {
        list.drop(point)
        list.turn()
        list.settle()
    }

    private func items(_ group: Int, _ model: Model) -> [Int] { model.parts[group].items.map(\.id) }

    // MARK: A drop on the heading

    @Test func aDropOnAClosedHeadingGoesToTheEnd() throws {
        let model = Self.model(), folds = Self.folds(), list = shown(model, folds)
        defer { list.close() }
        folds.openAfter = nil
        list.settle()
        #expect(row(100_000, in: list) == nil && heading(1, in: list) == CGRect(x: 0, y: 156, width: 300, height: 36))
        // All of the heading counts, its upper and its lower half.
        for y in [157, 191] as [CGFloat] {
            hold(CGPoint(x: 40, y: y), in: list)
            #expect(list.state.line == nil && list.state.area == heading(1, in: list), "at \(y): \(String(describing: list.state.area))")
            #expect(folds.told[1]?.isTargeted == true)
        }
        drop(CGPoint(x: 40, y: 174), in: list)
        #expect(model.moves == [Move(item: 1, group: 1, before: nil, isOnHeading: true)])
        #expect(items(1, model) == [100_000, 100_001, 100_002, 100_003, 100_004, 1])
        #expect(row(100_000, in: list) == nil && row(1, in: list) == nil, "the group stays closed")
        #expect(folds.told[1]?.isTargeted == false && list.state.area == nil)
    }

    /// Without it `before` is `nil` too, and `apply` puts the item at the end either way.
    @Test func aDropAfterTheLastRowIsNotOnAHeading() {
        let model = Self.model(), folds = Self.folds(), list = shown(model, folds)
        defer { list.close() }
        list.drag(CGPoint(x: 40, y: 56), CGPoint(x: 40, y: 150))
        drop(CGPoint(x: 40, y: 150), in: list)
        #expect(model.moves == [Move(item: 0, group: 0, before: nil, isOnHeading: false)])
        #expect(items(0, model) == [1, 2, 0])
    }

    /// The group of the item itself, which the app closes while it is held: the drag goes on, and a drop on its heading
    /// moves nothing.
    @Test func aDropOnTheHeadingOfItsOwnGroupIsNoMove() throws {
        let model = Self.model(), folds = Self.folds(), list = shown(model, folds)
        defer { list.close() }
        folds.openAfter = nil
        hold(CGPoint(x: 40, y: 140), in: list)
        folds.open.remove(0)
        list.wait("group 0 is closed") { list.state.links[0] == nil }
        #expect(list.state.held == 1 && list.state.picture != nil)
        let point = try middle(of: 0, in: list)
        hold(point, in: list)
        #expect(list.state.area == heading(0, in: list))
        drop(point, in: list)
        #expect(model.moves.isEmpty && items(0, model) == [0, 1, 2])
    }

    /// A list that holds only a closed group is found by its heading.
    @Test func aListWithNothingButAClosedGroupTakesTheItem() throws {
        let model = Model([Part(id: 0, items: (0..<3).map { Item(id: $0) }), Part(id: 1, items: [Item(id: 100)])])
        let folds = Folds([0]), list = shown(model, folds, isSideBySide: true)
        defer { list.close() }
        folds.openAfter = nil
        list.wait("both headings are there") { list.state.headings.places.count == 2 }
        let frame = try #require(heading(1, in: list))
        list.drag(CGPoint(x: 40, y: 96), CGPoint(x: frame.midX, y: 200))
        #expect(list.state.area == frame, "below the heading it is the nearest thing in that list: \(String(describing: list.state.area))")
        drop(CGPoint(x: frame.midX, y: frame.midY), in: list)
        #expect(model.moves == [Move(item: 1, group: 1, before: nil, isOnHeading: true)])
    }

    @Test func dropAndOpeningCanBeTurnedOff() async throws {
        let model = Self.model(), folds = Self.folds(), list = shown(model, folds)
        defer { list.close() }
        folds.takesDrop = false
        folds.openAfter = .milliseconds(30)
        list.settle()
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        #expect(list.state.area == nil && list.state.line == nil && folds.told[1]?.isTargeted == true, "told, and no background")
        // It opens all the same, which also shows that it can.
        try await opens(1, in: list, folds)
        letGo(list)
        hold(point, in: list)
        drop(point, in: list)
        #expect(model.moves.isEmpty, "not to a row beside it either")
        folds.takesDrop = true
        folds.openAfter = nil
        list.settle()
        hold(point, in: list)
        #expect(list.state.area == heading(1, in: list))
        try await Task.sleep(for: .milliseconds(150))
        try await list.rest()
        #expect(folds.told[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil)
        drop(point, in: list)
        #expect(model.moves == [Move(item: 1, group: 1, before: nil, isOnHeading: true)])
    }

    @Test func aRefusingGroupNeitherChangesNorOpens() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.refusing = [1]
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        #expect(list.state.area == nil && list.state.line == nil && folds.told[1]?.isTargeted == false)
        try await Task.sleep(for: .milliseconds(150))
        try await list.rest()
        #expect(folds.told[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil)
        // One that does not refuse opens in far less.
        hold(try middle(of: 4, in: list), in: list)
        try await opens(4, in: list, folds)
        letGo(list)
    }

    @Test func withoutIsOpenAllIsAsBefore() async throws {
        let model = Self.model(2), folds = Self.folds()
        folds.isOptedIn = false
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        // Every group shows its rows, and the empty one its 32 points, below the heading of group 2 at 272 to 308.
        #expect(row(100_000, in: list)?.minY == 192)
        list.wait("the space is there") { list.state.spaces[2]?.space != nil }
        #expect(list.state.spaces[2]?.space?.frame == CGRect(x: 0, y: 308, width: 300, height: 32))
        hold(CGPoint(x: 40, y: 165), in: list)
        #expect(list.state.line != nil && list.state.area == nil, "the upper half of a heading means the group above")
        #expect(folds.told[1]?.isTargeted == false)
        try await Task.sleep(for: .milliseconds(150))
        try await list.rest()
        #expect(folds.told.values.allSatisfy { !$0.isOpenedByDrag && !$0.isTargeted })
        letGo(list)
    }

    /// The rule alone: a heading that takes, at 100 to 136, with a row above it at 60 to 100 and one below the next
    /// heading at 172 to 212.
    @Test(arguments: [(80.0, "row"), (99, "row"), (100, "heading"), (118, "heading"), (135, "heading"), (150, "heading"), (160, "row"), (190, "row")])
    func aHeadingTakesAllOfItselfAndElseOnlyWhereItIsNearest(y: CGFloat, expected: String) {
        let view = CGRect(x: 0, y: 0, width: 300, height: 400)
        let rows = [(1, 60.0), (2, 172.0)].map { RowFrame(id: $0.0, group: 0, frame: CGRect(x: 0, y: $0.1, width: 300, height: 40), visible: view) }
        let taking = [(group: 1, heading: HeadingFrame(frame: CGRect(x: 0, y: 100, width: 300, height: 36), visible: view))]
        let target = DropTarget<Int, Int>.find(at: CGPoint(x: 40, y: y), in: view, rows: rows, spaces: [], headings: taking.map(\.heading), taking: taking)
        if case .heading = target { #expect(expected == "heading") } else { #expect(expected == "row", "\(String(describing: target))") }
    }

    /// A closed group between two headings has none of its own.
    @Test func aClosedGroupWithNoHeadingIsTold() {
        for headless in [false, true] {
            let model = Self.model(), folds = Self.folds()
            folds.headless = headless ? [1] : []
            let list = shown(model, folds)
            defer { list.close() }
            hold(CGPoint(x: 40, y: 50), in: list)
            #expect(list.state.isToldOfNoHeading == headless)
            letGo(list)
        }
    }

    // MARK: A hold on the heading

    @Test func theHoldOpensOnlyAfterAllItsTime() {
        var hold = HeadingHold<Int>()
        let start = ContinuousClock.now, wait = Duration.seconds(1)
        #expect(hold.left(on: 1, after: wait, isScrolling: false, at: start) == wait)
        #expect(hold.left(on: 1, after: wait, isScrolling: false, at: start + .milliseconds(999)) == .milliseconds(1))
        #expect(hold.left(on: 1, after: wait, isScrolling: false, at: start + wait) == .zero)
        // Off the heading, and back: from the start.
        #expect(hold.left(on: nil, after: wait, isScrolling: false, at: start + wait) == nil)
        #expect(hold.left(on: 1, after: wait, isScrolling: false, at: start + wait) == wait)
    }

    @Test func anotherHeadingStartsTheClockAgain() {
        var hold = HeadingHold<Int>()
        let start = ContinuousClock.now, wait = Duration.seconds(1)
        #expect(hold.left(on: 1, after: wait, isScrolling: false, at: start) == wait)
        #expect(hold.left(on: 2, after: wait, isScrolling: false, at: start + .milliseconds(900)) == wait)
        #expect(hold.left(on: 2, after: wait, isScrolling: false, at: start + wait) == .milliseconds(900))
        // While the list scrolls by itself nothing counts.
        #expect(hold.left(on: 2, after: wait, isScrolling: true, at: start + .seconds(3)) == nil)
        #expect(hold.left(on: 2, after: wait, isScrolling: false, at: start + .seconds(4)) == wait)
    }

    @Test func heldOnItsHeadingAGroupOpensAndTakesTheItemBetweenItsRows() async throws {
        let model = Self.model(), folds = Self.folds(), list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        #expect(folds.told[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil)
        try await opens(1, in: list, folds)
        #expect(heading(1, in: list)?.minY == 156 && row(100_000, in: list) == CGRect(x: 0, y: 192, width: 300, height: 40))
        // Open and with rows, its heading has its halves as any other.
        hold(CGPoint(x: 40, y: 185), in: list)
        #expect(list.state.area == nil && list.state.line?.midY == 192 && folds.told[1]?.isTargeted == false, "\(String(describing: list.state.line))")
        hold(CGPoint(x: 40, y: 275), in: list)
        #expect(list.state.line?.midY == 272)
        drop(CGPoint(x: 40, y: 275), in: list)
        #expect(model.moves == [Move(item: 1, group: 1, before: 100_002)])
        #expect(row(100_000, in: list) == nil && folds.told[1]?.isOpenedByDrag == false, "closed again, as the app says")
    }

    /// Over one heading after another, none long enough, and then held on one.
    @Test func movingOverHeadingsOpensOnlyTheOneThatIsHeld() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(300)
        let list = shown(model, folds)
        defer { list.close() }
        // Each of the first two for less than the time, both together for more.
        for group in [1, 2] {
            hold(try middle(of: group, in: list), in: list)
            try await Task.sleep(for: .milliseconds(170))
            list.settle(2)
        }
        let came = ContinuousClock.now
        hold(try middle(of: 4, in: list), in: list)
        try await opens(4, in: list, folds)
        #expect(ContinuousClock.now - came >= .milliseconds(300), "its own time is counted from when the item came to it")
        #expect(folds.told[1]?.isOpenedByDrag == false && folds.told[2]?.isOpenedByDrag == false)
        #expect(row(100_000, in: list) == nil && list.state.spaces[2]?.space == nil)
        letGo(list)
    }

    /// Near an edge the list scrolls by itself: no heading opens while it does, and one does when it has stopped under
    /// a pointer that stands still.
    @Test func noHeadingOpensWhileTheListScrollsByItself() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(40)
        model.parts[3].items = (0..<20).map { Item(id: 300_000 + $0) }
        let list = shown(model, folds)
        defer { list.close() }
        // The heading of group 1 at 6 to 42.
        list.scroll(to: 150)
        list.settle()
        let edges = try #require(list.state.stage?.edges), scroller = try #require(list.scroller)
        let start = CGPoint(x: 40, y: try #require(row(300_000, in: list)).midY)
        list.drag(start, CGPoint(x: 40, y: 20))
        list.settle(2)
        #expect(edges.isRunning && folds.told[1]?.isTargeted == true)
        try await Task.sleep(for: .milliseconds(150))
        try await list.rest()
        #expect(folds.told[1]?.isOpenedByDrag == false && scroller.contentView.bounds.minY == 150)
        // At the lower edge the list scrolls to its end, where the heading of group 4 comes under the pointer.
        list.drag(start, CGPoint(x: 40, y: 382))
        for _ in 0..<2_000 where edges.isRunning {
            edges.step(seconds: 1 / 120)
            list.turn()
        }
        #expect(!edges.isRunning && heading(4, in: list)?.maxY == 400, "\(String(describing: heading(4, in: list)))")
        try await list.waitForLater("group 4 opens under a pointer that stands still") { folds.told[4]?.isOpenedByDrag == true }
        letGo(list)
    }

    @Test func anEmptyGroupShowsNoSpaceAndTakesTheItemByItsHeadingOrWhatOpens() async throws {
        let model = Self.model(), folds = Self.folds(), list = shown(model, folds)
        defer { list.close() }
        folds.openAfter = nil
        list.settle()
        #expect(list.state.spaces[2] == nil && heading(3, in: list)?.minY == heading(2, in: list)?.maxY, "nothing but its heading")
        hold(try middle(of: 2, in: list), in: list)
        #expect(list.state.area == heading(2, in: list))
        drop(try middle(of: 2, in: list), in: list)
        #expect(model.moves == [Move(item: 1, group: 2, before: nil, isOnHeading: true)])
        // The app has it open, so the item is seen right below its heading.
        #expect(row(1, in: list)?.minY == heading(2, in: list)?.maxY)
        model.parts = Self.model().parts
        model.moves = []
        folds.openAfter = .milliseconds(30)
        list.wait("the group is empty again") { row(1, in: list)?.minY == 76 }
        hold(try middle(of: 2, in: list), in: list)
        try await opens(2, in: list, folds)
        let space = try #require(list.state.spaces[2]?.space?.frame)
        #expect(space.height == 32 && space.minY == heading(2, in: list)?.maxY, "\(space)")
        // Still empty, so its heading still takes the item.
        hold(try middle(of: 2, in: list), in: list)
        #expect(list.state.area == heading(2, in: list))
        hold(CGPoint(x: 40, y: space.midY), in: list)
        #expect(list.state.area == space)
        drop(CGPoint(x: 40, y: space.midY), in: list)
        #expect(model.moves == [Move(item: 1, group: 2, before: nil, isOnHeading: false)])
    }

    // MARK: Closing again

    enum End: CaseIterable { case drop, heading, cancel, outside, ended }

    @Test(arguments: End.allCases) func everyWayADragEndsClosesWhatItOpened(end: End) async throws {
        // Short, so that the heading of the empty group below stays in view.
        let model = Self.model(2), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        switch end {
        case .drop:
            hold(CGPoint(x: 40, y: 235), in: list)
            drop(CGPoint(x: 40, y: 235), in: list)
        case .heading:
            let point = try middle(of: 2, in: list)
            folds.openAfter = nil
            list.settle()
            hold(point, in: list)
            drop(point, in: list)
        case .cancel: list.state.cancel()
        case .outside: drop(CGPoint(x: -50, y: 100), in: list)
        case .ended: list.state.ended(press: list.state.press)
        }
        list.turn()
        list.settle()
        #expect(row(100_000, in: list) == nil && folds.told[1]?.isOpenedByDrag == false && list.state.opened.isEmpty)
        #expect(heading(2, in: list)?.minY == heading(1, in: list)?.maxY)
        #expect(model.moves.count == (end == .drop || end == .heading ? 1 : 0))
    }

    @Test func itClosesWhenThePointerLeavesTheGroup() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        folds.close = .onLeave
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        // In its rows, and in the upper half of its own heading, which means the group above, it is still in it.
        for y in [275, 160, 370] as [CGFloat] {
            hold(CGPoint(x: 40, y: y), in: list)
            #expect(folds.told[1]?.isOpenedByDrag == true, "at \(y)")
        }
        hold(CGPoint(x: 40, y: 50), in: list)
        list.wait("it is closed") { row(100_000, in: list) == nil && folds.told[1]?.isOpenedByDrag == false }
        #expect(list.state.held == 1 && model.moves.isEmpty)
        letGo(list)
    }

    @Test func itClosesSoLongAfterThePointerLeft() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        folds.close = .after(.milliseconds(200))
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        hold(CGPoint(x: 40, y: 50), in: list)
        #expect(folds.told[1]?.isOpenedByDrag == true, "not right away")
        // Back before the time is over: it stays.
        hold(CGPoint(x: 40, y: 275), in: list)
        try await Task.sleep(for: .milliseconds(300))
        try await list.rest()
        #expect(folds.told[1]?.isOpenedByDrag == true)
        hold(CGPoint(x: 40, y: 50), in: list)
        try await list.waitForLater("it is closed") { row(100_000, in: list) == nil && folds.told[1]?.isOpenedByDrag == false }
        letGo(list)
    }

    // MARK: The list stays where it stood

    /// Group 0 with the held item, group 1 which the drag opens above what is then in view, ten rows, group 3 closed,
    /// and more below. Rows of very different heights.
    private static func tall(_ size: Int, first: Int = 3) -> Model {
        func part(_ id: Int, _ count: Int) -> Part {
            Part(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0, height: [28, 44, 32, 96, 60, 28, 160, 40][($0 + id) % 8]) })
        }
        return Model([part(0, first), part(1, size), part(2, 10), part(3, 5)] + (4..<10).map { part($0, 20) })
    }

    private static func allButTwo() -> Folds { Folds(Set([0, 2]).union(4..<10)) }

    /// A row or a heading, with where it starts.
    private enum Piece: Hashable { case row(Int), heading(Int) }

    private func pieces(_ list: ShownList) -> [Piece: CGFloat] {
        var all: [Piece: CGFloat] = [:]
        for (id, link) in list.state.links { if let frame = link.row?.frame, frame.maxY > 0.5, frame.minY < 399.5 { all[.row(id)] = frame.minY } }
        for link in list.state.headings.links.values {
            if let group = link.group, let frame = link.place?.frame, frame.maxY > 0.5, frame.minY < 399.5 { all[.heading(group)] = frame.minY }
        }
        return all
    }

    /// Holds item 0, the first of group 0, on the heading of group 1 until that is open, and scrolls on until the
    /// heading of group 3 is at 200. Then every group but that of the drag stays as the app says.
    private func openAbove(_ list: ShownList, _ folds: Folds) async throws -> CGPoint {
        let start = CGPoint(x: 40, y: try #require(row(0, in: list)).midY)
        list.drag(start, try middle(of: 1, in: list))
        try await opens(1, in: list, folds)
        folds.openAfter = .seconds(60)
        // Aside, so that no heading is under the pointer while the list scrolls.
        list.drag(start, CGPoint(x: 40, y: 390))
        list.settle(2)
        for _ in 0..<300 {
            if let frame = heading(3, in: list) {
                if abs(frame.minY - 200) < 0.6 { break }
                list.scroll(to: (list.scroller?.contentView.bounds.minY ?? 0) + frame.minY - 200)
            } else {
                let shownGroups = Set(list.state.links.values.compactMap(\.row?.group))
                let way: CGFloat = shownGroups.contains { $0 > 3 } ? -300 : shownGroups.contains(1) && shownGroups.count == 1 ? 1_500 : 300
                list.scroll(to: (list.scroller?.contentView.bounds.minY ?? 0) + way)
            }
            list.settle(2)
        }
        list.settle()
        #expect(abs(try #require(heading(3, in: list)).minY - 200) < 0.6 && !pieces(list).keys.contains { if case .row(let id) = $0 { id / 100_000 == 1 } else { false } })
        return start
    }

    enum Closing: CaseIterable { case drop, heading, cancel, outside, emptied }

    @Test(arguments: [5, 50, 500], Closing.allCases) func closingAboveKeepsTheListWhereItStood(size: Int, end: Closing) async throws {
        let model = Self.tall(size, first: end == .emptied ? 1 : 3), folds = Self.allButTwo()
        folds.openAfter = .milliseconds(20)
        let list = shown(model, folds)
        defer { list.close() }
        let start = try await openAbove(list, folds)
        let height = model.parts[0].items[0].height
        // On the heading of group 3, or beside a row of group 2 above it.
        let above = list.state.links.values.compactMap(\.row).filter { $0.group == 2 && $0.frame.midY > 20 }.max { $0.frame.midY < $1.frame.midY }
        let beside = CGPoint(x: 40, y: try #require(above).frame.midY - 3)
        let point = end == .heading ? try middle(of: 3, in: list) : beside
        list.drag(start, point)
        list.settle()
        let before = pieces(list)
        #expect(before.count > 3)
        switch end {
        case .cancel: list.state.cancel()
        case .outside: list.drop(CGPoint(x: -50, y: point.y))
        case .drop, .heading, .emptied: list.drop(point)
        }
        list.turn()
        let first = pieces(list)
        list.settle(10)
        let later = pieces(list)
        #expect(row(100_000, in: list) == nil, "closed")
        #expect(model.moves.count == (end == .cancel || end == .outside ? 0 : 1))
        // What was seen is where it was, or, beside where the item went, lower or higher by the item's height.
        let allowed: [CGFloat] = end == .cancel || end == .outside ? [0] : [0, height, -height]
        for (when, now) in [("in the first frame", first), ("later", later)] {
            let ways = before.compactMap { piece, y in piece == .row(0) ? nil : now[piece].map { (piece, $0 - y) } }
            #expect(ways.count >= before.count - 2, "\(when): \(ways.count) of \(before.count) still seen")
            #expect(ways.allSatisfy { way in allowed.contains { abs(way.1 - $0) <= 1 } }, "\(when): \(ways)")
            #expect(ways.contains { abs($0.1) <= 1 }, "\(when): \(ways)")
        }
        #expect(first.filter { before[$0.key] != nil } == later.filter { before[$0.key] != nil }, "nothing moves after the first frame")
    }

    /// All that is in view belongs to the group that closes: its heading comes to the upper edge.
    @Test func whenNothingSeenStaysTheHeadingOfTheGroupIsAtTheTop() async throws {
        let model = Self.tall(500), folds = Self.allButTwo()
        folds.openAfter = .milliseconds(20)
        let list = shown(model, folds)
        defer { list.close() }
        let start = CGPoint(x: 40, y: try #require(row(0, in: list)).midY)
        list.drag(start, try middle(of: 1, in: list))
        try await opens(1, in: list, folds)
        list.drag(start, CGPoint(x: 40, y: 200))
        list.scroll(to: 8_000)
        list.wait("only rows of group 1 are seen") {
            let seen = pieces(list)
            return !seen.isEmpty && seen.keys.allSatisfy { if case .row(let id) = $0 { id / 100_000 == 1 } else { false } }
        }
        list.state.cancel()
        list.turn()
        #expect(abs(try #require(heading(1, in: list)).minY) <= 1, "\(String(describing: heading(1, in: list)))")
        list.settle(10)
        #expect(abs(try #require(heading(1, in: list)).minY) <= 1)
    }

    /// The list can't be scrolled to before its start: then what is below the closed group moves up.
    @Test func nearTheStartOfTheListWhatIsBelowMovesUp() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        list.scroll(to: 60)
        list.settle()
        hold(CGPoint(x: 40, y: 380), in: list)
        list.state.cancel()
        list.turn()
        list.settle()
        #expect(list.scroller?.contentView.bounds.minY == 0 && row(0, in: list)?.minY == 36)
    }

    /// The app has the group open from its move on: its rows are never gone, and are the same ones.
    @Test func anAppThatOpensInItsMoveShowsNoClosedFrame() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        model.onMove = { model, move in
            move.apply(to: &model.parts, items: \.items)
            folds.open.insert(move.group)
        }
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        hold(CGPoint(x: 40, y: 275), in: list)
        let link = try #require(list.state.links[100_000])
        var frames = 0, closed = 0
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated {
                frames += 1
                if list.state.links[100_000] !== link || list.state.links[100_000]?.row == nil { closed += 1 }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        defer { CFRunLoopObserverInvalidate(observer) }
        drop(CGPoint(x: 40, y: 275), in: list)
        #expect(frames > 0 && closed == 0, "\(closed) of \(frames)")
        #expect(list.state.links[100_000] === link && items(1, model)[2] == 1)
    }

    /// The group is opened by the drag and then taken away, and it comes back before the drag is over.
    @Test func anOpenedGroupThatIsTakenAwayAndComesBackIsClosedAfterTheDrag() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        folds.openAfter = nil
        let part = model.parts.remove(at: 1)
        list.wait("group 1 is gone") { heading(1, in: list) == nil }
        model.parts.insert(part, at: 1)
        list.wait("group 1 is back") { heading(1, in: list) != nil }
        letGo(list)
        #expect(folds.told[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil, "as the app says")
    }

    /// The list is scrolled, and the item comes from above the closed group: what was above it goes up with the drop, as
    /// after a drop beside a row. The list is not scrolled back to hold the heading.
    @Test func aDropOnAClosedHeadingLeavesTheListWhereItWas() throws {
        func part(_ id: Int, _ count: Int) -> Part { Part(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        let model = Model([part(0, 20), part(1, 3), part(2, 20)]), folds = Folds([0, 2]), list = shown(model, folds)
        defer { list.close() }
        folds.openAfter = nil
        list.scroll(to: 600)
        list.settle()
        // The heading of group 1 is at 236, and item 16 at 76 to 116.
        let point = try middle(of: 1, in: list)
        list.drag(CGPoint(x: 40, y: 96), point)
        list.settle(2)
        drop(point, in: list)
        #expect(model.moves == [Move(item: 16, group: 1, before: nil, isOnHeading: true)])
        let scrolled = try #require(list.scroller).contentView.bounds.minY, now = try #require(heading(1, in: list)).minY
        #expect(scrolled == 600 && now == 196, "scrolled to \(scrolled), heading at \(now)")
    }

    /// What the drag opened and the app has deleted meanwhile closes nothing at the drop: the list is left as it is.
    @Test func aDropAfterAnOpenedGroupWasDeletedLeavesTheListWhereItWas() async throws {
        func part(_ id: Int, _ count: Int) -> Part { Part(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        let model = Model([part(0, 20), part(1, 3), part(2, 20)]), folds = Folds([0, 2]), list = shown(model, folds)
        defer { list.close() }
        folds.openAfter = .milliseconds(30)
        list.scroll(to: 600)
        list.settle()
        // The heading of group 1 is at 236, and item 16 at 76 to 116.
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        model.parts.remove(at: 1)
        list.wait("group 1 is gone") { heading(1, in: list) == nil }
        // Now the first row of group 2 is at 272 to 312.
        let point = CGPoint(x: 40, y: 300)
        hold(point, in: list)
        drop(point, in: list)
        #expect(model.moves == [Move(item: 16, group: 2, before: 200_001)])
        let scrolled = try #require(list.scroller).contentView.bounds.minY
        #expect(scrolled == 600, "scrolled to \(scrolled)")
    }

    /// The group has opened and nothing of it is drawn yet: the drop counts for what is seen, the closed group.
    @Test func aDropInTheMomentOfTheOpeningCountsForTheHeading() throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .seconds(60)
        let list = shown(model, folds)
        defer { list.close() }
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        // As if it had been held there for long: the next movement of the pointer opens the group.
        list.state.hold = HeadingHold()
        _ = list.state.hold.left(on: 1, after: .seconds(60), isScrolling: false, at: .now - .seconds(61))
        list.drag(CGPoint(x: 40, y: 96), CGPoint(x: 41, y: point.y))
        #expect(list.state.opened[1] != nil && row(100_000, in: list) == nil, "opened, and not drawn yet")
        drop(CGPoint(x: 41, y: point.y), in: list)
        #expect(model.moves == [Move(item: 1, group: 1, before: nil, isOnHeading: true)])
        #expect(row(100_000, in: list) == nil && folds.told[1]?.isOpenedByDrag == false)
    }

    /// Deleted or opened by the app: nothing is counted for it any more.
    @Test(arguments: [true, false]) func theClockStopsForAGroupThatTheAppTakesAwayOrOpens(isDeleted: Bool) throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .seconds(60)
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        #expect(list.state.hold.held?.group == 1)
        if isDeleted {
            model.parts.remove(at: 1)
        } else {
            folds.open.insert(1)
        }
        list.settle()
        #expect(list.state.hold.held?.group != 1 && list.state.held == 1)
    }

    /// The app can refuse a move in `move` as well: nothing is pulsed then.
    @Test func aDropOnAHeadingThatMovesNothingShowsNoPulse() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = nil
        model.onMove = { _, _ in }
        let list = shown(model, folds, pulse: true)
        defer { list.close() }
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        drop(point, in: list)
        try await list.rest()
        #expect(model.moves.count == 1 && list.state.stage?.pulses.isEmpty == true)
    }

    /// With the settings as they are: once it has opened, every frame shows the group open and what is above it where it
    /// was, until the release. After that every frame shows the same.
    @Test func noFrameFromTheOpeningOnShowsTheGroupClosedAgain() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        var seen: [[Piece: CGFloat]] = []
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated { seen.append(pieces(list)) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        defer { CFRunLoopObserverInvalidate(observer) }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        hold(CGPoint(x: 40, y: 275), in: list)
        let released = seen.count
        list.drop(CGPoint(x: 40, y: 275))
        let end = ContinuousClock.now + .milliseconds(500)
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(8))
            list.turn()
        }
        let held = seen[..<released].drop { $0[.row(100_000)] == nil }
        #expect(!held.isEmpty, "a frame with the group open before the release")
        let above: [Piece] = [.heading(0), .row(0), .heading(1)]
        #expect(held.allSatisfy { frame in frame[.row(100_000)] != nil && above.allSatisfy { frame[$0] == held.first?[$0] } })
        let after = seen[released...], last = try #require(after.last)
        #expect(after.count > 10 && last[.row(100_000)] == nil)
        #expect(after.allSatisfy { $0 == last }, "\(after.filter { $0 != last }.count) of \(after.count) frames differ")
    }

    /// At the end of a long group the item is far below the heading it was dropped on: the list scrolls to it.
    @Test func anItemAtTheEndOfALongGroupThatTheAppOpensIsSeen() async throws {
        let model = Self.model(50), folds = Self.folds()
        folds.openAfter = nil
        model.onMove = { model, move in
            move.apply(to: &model.parts, items: \.items)
            folds.open.insert(move.group)
        }
        let list = shown(model, folds, pulse: true)
        defer { list.close() }
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        drop(point, in: list)
        let frame = try #require(row(1, in: list), "the row of the item is built")
        // By the least that shows it: at the lower edge.
        #expect(abs(frame.maxY - 400) <= 1, "\(frame)")
        let stage = try #require(list.state.stage)
        try await list.waitForLater("the pulse is there") { !stage.pulses.isEmpty }
        #expect(stage.pulses.last?.row == row(1, in: list), "\(String(describing: stage.pulses.last?.row))")
    }

    /// With the settings as they are: from the opening to half a second after the release every frame shows the list
    /// where it stays.
    @Test func noFrameOfAClosingShowsAnotherPlace() async throws {
        let model = Self.tall(5), folds = Self.allButTwo()
        folds.openAfter = .milliseconds(20)
        let list = shown(model, folds)
        defer { list.close() }
        let start = try await openAbove(list, folds)
        let above = list.state.links.values.compactMap(\.row).filter { $0.group == 2 && $0.frame.midY > 20 }.max { $0.frame.midY < $1.frame.midY }
        let point = CGPoint(x: 40, y: try #require(above).frame.midY - 3)
        list.drag(start, point)
        list.settle()
        var seen: [[Piece: CGFloat]] = []
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated { seen.append(pieces(list)) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        list.drop(point)
        let end = ContinuousClock.now + .milliseconds(500)
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(8))
            list.turn()
        }
        CFRunLoopObserverInvalidate(observer)
        let last = try #require(seen.last)
        #expect(seen.count > 10)
        #expect(seen.allSatisfy { $0 == last }, "\(seen.filter { $0 != last }.count) of \(seen.count) frames differ")
    }

    /// The held item is below the group it has opened, and the list was scrolled past that group.
    enum Ending: CaseIterable { case cancel, outside, drop, keptOpen, movedLater }

    struct Below: Sendable {
        let end: Ending
        /// Past the end of the opened group, which is still seen above, or so far that none of it is.
        let isGone: Bool
        let isUp: Bool

        nonisolated static let all = Ending.allCases.flatMap { end in
            [false, true].flatMap { isGone in [true, false].map { Below(end: end, isGone: isGone, isUp: $0) } }
        }
    }

    /// All that the system could draw at a moment, as far as a list that is not shown tells it.
    private struct Drawn: Equatable {
        let places: [Piece: CGFloat]
        let hasPicture, hasLine, isDimmed, isOpened: Bool
    }

    private func drawn(_ list: ShownList) -> Drawn {
        Drawn(
            places: pieces(list), hasPicture: list.state.picture != nil, hasLine: list.state.line != nil,
            isDimmed: list.state.links[200_002]?.isDimmed == true, isOpened: list.state.headings.group(1).isOpenedByDrag
        )
    }

    private final class Moments {
        var all: [Drawn] = []
        var isDone: Bool { all.count == 2 }
    }

    /// Releases from the run loop, as a real release does, and looks at the list at each moment in which the system could
    /// draw it: as the release returns, and right before the first frame after it.
    private func release(_ list: ShownList, _ act: @escaping @MainActor () -> Void) async throws -> [Drawn] {
        let moments = Moments()
        let look = { @MainActor in
            list.view.layoutSubtreeIfNeeded()
            moments.all.append(drawn(list))
        }
        let timer = Timer(timeInterval: 0, repeats: false) { _ in
            MainActor.assumeIsolated {
                act()
                look()
                // The last before Core Animation takes the frame, which it does at 2,000,000.
                let draws = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 1_999_999) { _, _ in
                    MainActor.assumeIsolated { look() }
                }
                CFRunLoopAddObserver(CFRunLoopGetMain(), draws, .commonModes)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        try await sleepUntil("the release and the first frame", every: .milliseconds(5), seen: { moments.all.count }, isSo: { moments.isDone })
        return moments.all
    }

    /// Opens group 1 of 500 by a hold, scrolls past it and holds item 200_002 over its own group again, below that.
    /// - Parameter further: how far past the point where all is where it was.
    private func holdBelow(_ model: Model, _ folds: Folds, further: CGFloat = 0, at y: CGFloat = 238) async throws -> ShownList {
        let list = shown(model, folds)
        folds.openAfter = .milliseconds(30)
        list.settle()
        // Item 200_002, the third of group 2, is held at 328 on the heading of group 1.
        list.drag(CGPoint(x: 40, y: 328), CGPoint(x: 40, y: 174))
        try await opens(1, in: list, folds)
        // In steps smaller than the list is high: after one far step the rows are not where they were.
        let clip = try #require(list.scroller).contentView
        for step in [CGFloat](repeating: 250, count: 80) + [further] where step > 0 {
            clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + step))
            list.view.layoutSubtreeIfNeeded()
        }
        list.settle()
        #expect(row(200_002, in: list)?.minY == 308 - further, "500 rows further, all is where it was")
        list.drag(CGPoint(x: 40, y: 328), CGPoint(x: 40, y: y))
        list.settle()
        return list
    }

    private static func below() -> (Model, Folds) {
        func part(_ id: Int, _ count: Int) -> Part { Part(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        return (Model([part(0, 3), part(1, 500), part(2, 12), part(3, 500)]), Folds([0, 2, 3]))
    }

    /// From the release on the list is drawn as it was held, or as it then stays: nothing between the two.
    @Test(arguments: Below.all) func aDragBelowAnOpenedGroupThatWasScrolledPast(_ below: Below) async throws {
        let (end, isGone, isUp) = (below.end, below.isGone, below.isUp)
        let (model, folds) = Self.below()
        switch end {
        case .keptOpen:
            model.onMove = { model, move in
                move.apply(to: &model.parts, items: \.items)
                folds.open.insert(1)
            }
        case .movedLater: model.onMove = { model, move in Task { move.apply(to: &model.parts, items: \.items) } }
        case .cancel, .outside, .drop: break
        }
        // In the upper half of the row that the item comes before, or the lower half of the one it comes after.
        let y: CGFloat = isUp ? (isGone ? 80 : 238) : (isGone ? 218 : 378)
        let anchor = isUp ? (isGone ? 200_001 : 200_000) : (isGone ? 200_004 : 200_003)
        let list = try await holdBelow(model, folds, further: isGone ? 200 : 0, at: y)
        defer { list.close() }
        let held = drawn(list)
        let stood = try #require(held.places[.row(anchor)])
        #expect(held.hasPicture && held.hasLine && held.isOpened && held.places.keys.contains { if case .row(let id) = $0 { id / 100_000 == 1 } else { false } } == !isGone)
        var seen: [Drawn] = [], isReleased = false
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated { if isReleased { seen.append(drawn(list)) } }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        defer { CFRunLoopObserverInvalidate(observer) }
        let moments = try await release(list) {
            isReleased = true
            switch end {
            case .cancel: list.state.cancel()
            case .outside: list.drop(CGPoint(x: -40, y: y))
            case .drop, .keptOpen, .movedLater: list.drop(CGPoint(x: 40, y: y))
            }
        }
        // What waits in the main queue runs only when the test gives way.
        try await list.rest()
        let all = moments + seen
        let after = try #require(all.last)
        #expect(!after.hasPicture && !after.hasLine && !after.isDimmed && !after.isOpened && list.state.opened.isEmpty, "nothing is left of the drag")
        // An app that changes its data later is drawn closed before that, never open with the drag over.
        let third = all.filter { $0 != held && $0 != after && !(end == .movedLater && !$0.isOpened && !$0.hasPicture) }
        #expect(third.isEmpty, "held: \(held)\nfinal: \(after)\nalso: \(third)")
        let move = Move(item: 200_002, group: 2, before: isUp ? anchor : anchor + 1)
        let item = after.places[.row(200_002)], row = after.places[.row(anchor)]
        switch end {
        case .cancel, .outside:
            #expect(model.moves.isEmpty && item == held.places[.row(200_002)] && row == stood, "where it stood: \(after)")
        case .drop, .movedLater:
            // The row under the pointer stays. Not where that would take the list before its start.
            let kept = isUp || isGone ? stood : stood - 40
            #expect(model.moves == [move] && row == kept && item == kept + (isUp ? -40 : 40), "\(after)")
        // Nothing closes: a drop as any other, where the line was.
        case .keptOpen:
            let kept = isUp ? stood + 40 : stood - 40
            #expect(model.moves == [move] && row == kept && item == kept + (isUp ? -40 : 40), "\(after)")
        }
    }

    enum Next: CaseIterable { case ended, cancel, newPress, gone }

    @Test(arguments: Next.allCases) func whatComesRightAfterTheReleaseCarriesItOutOnce(next: Next) async throws {
        let (model, folds) = Self.below()
        let list = try await holdBelow(model, folds)
        defer { list.close() }
        let held = drawn(list)
        list.drop(CGPoint(x: 40, y: 238))
        // A look at the place, as a timer or a list that scrolls would.
        list.state.findPlace()
        #expect(model.moves.isEmpty && drawn(list) == held, "nothing is done yet")
        let move = Move(item: 200_002, group: 2, before: 200_000)
        switch next {
        case .ended: list.state.ended(press: list.state.press)
        case .cancel: list.state.cancel()
        case .newPress: list.drag(CGPoint(x: 40, y: 100), CGPoint(x: 40, y: 140))
        case .gone:
            list.view.window?.contentView = nil
            try await sleepUntil("the move", every: .milliseconds(5), seen: { model.moves.count }, isSo: { !model.moves.isEmpty })
        }
        #expect(model.moves == [move] && list.state.opened.isEmpty && !list.state.headings.group(1).isOpenedByDrag)
        if next != .gone { letGo(list) }
        #expect(model.moves == [move])
    }

    @Test func whileACancelIsLeftNothingOfTheDragChanges() async throws {
        let (model, folds) = Self.below()
        let list = try await holdBelow(model, folds)
        defer { list.close() }
        let held = drawn(list)
        list.state.cancel()
        // The button is still down.
        list.drag(CGPoint(x: 40, y: 328), CGPoint(x: 40, y: 100))
        list.drop(CGPoint(x: 40, y: 100))
        #expect(model.moves.isEmpty && drawn(list) == held)
        list.settle()
        #expect(model.moves.isEmpty && list.state.held == nil && list.state.opened.isEmpty)
    }

    /// SwiftUI may end a drag while it is about to draw, as `.disabled` does from `onChange`. The run loop does not run
    /// what is added then before it has slept, so the close is queued as well.
    @Test func aDragThatEndsWhileTheRunLoopIsAboutToDrawClosesWithoutWaitingForAnEvent() async throws {
        let (model, folds) = Self.below()
        let list = try await holdBelow(model, folds)
        defer { list.close() }
        var opened: Int?
        let ends = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 1_999_999) { _, _ in
            MainActor.assumeIsolated {
                list.state.cancel()
                // Behind what the cancel has queued, and ahead of the next time the run loop goes to sleep.
                DispatchQueue.main.async { opened = list.state.opened.count }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), ends, .commonModes)
        CFRunLoopWakeUp(CFRunLoopGetMain())
        try await sleepUntil("the drag has ended", every: .milliseconds(5), seen: { opened }, isSo: { opened != nil })
        #expect(opened == 0)
    }

    // MARK: What it costs

    @Test func aClosedGroupBuildsNoRow() async throws {
        let model = Self.model(10_000), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        #expect(!model.evaluated.contains { $0 / 100_000 == 1 })
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        let rows = Set(model.evaluated.filter { $0 / 100_000 == 1 })
        #expect(!rows.isEmpty && rows.count < 30, "\(rows.count) rows were built")
        letGo(list)
    }

    /// Only the heading and the rows of the group that opens are evaluated: not the others, which stay in view.
    @Test func openingEvaluatesOneGroupOnly() async throws {
        let model = Self.model(2), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        model.evaluated = []
        let headings = folds.headingsEvaluated
        try await opens(1, in: list, folds)
        #expect(!model.evaluated.isEmpty && model.evaluated.allSatisfy { $0 / 100_000 == 1 }, "\(model.evaluated)")
        for group in [0, 2, 3] { #expect(folds.headingsEvaluated[group] == headings[group], "heading \(group)") }
        letGo(list)
    }

    // MARK: The pulse

    @Test func thePulseGoesAroundTheHeading() async throws {
        for isOn in [true, false] {
            let model = Self.model(), folds = Self.folds()
            folds.openAfter = nil
            let list = shown(model, folds, pulse: isOn)
            defer { list.close() }
            let point = try middle(of: 1, in: list)
            hold(point, in: list)
            drop(point, in: list)
            let stage = try #require(list.state.stage)
            if isOn {
                try await list.waitForLater("the pulse is there") { !stage.pulses.isEmpty }
                #expect(stage.pulses.last?.row == heading(1, in: list), "\(String(describing: stage.pulses.last?.row))")
            } else {
                try await list.rest()
                #expect(stage.pulses.isEmpty && !model.moves.isEmpty)
            }
        }
    }

    /// Between the rows of an opened group the item is out of sight when that closes: the pulse goes around its
    /// heading, which is seen.
    @Test func thePulseGoesAroundTheHeadingOfAGroupThatClosesOnTheItem() async throws {
        let model = Self.model(), folds = Self.folds()
        folds.openAfter = .milliseconds(30)
        let list = shown(model, folds, pulse: true)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await opens(1, in: list, folds)
        hold(CGPoint(x: 40, y: 275), in: list)
        drop(CGPoint(x: 40, y: 275), in: list)
        let stage = try #require(list.state.stage)
        try await list.waitForLater("the pulse is there") { !stage.pulses.isEmpty }
        let frame = try #require(heading(1, in: list))
        #expect(stage.pulses.last?.row == frame && stage.pulses.count == 1 && frame.minY >= 0 && frame.maxY <= 400, "\(stage.pulses), heading \(frame)")
    }
}
