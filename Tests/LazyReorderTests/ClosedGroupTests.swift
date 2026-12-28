import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private typealias Move = LazyReorderMove<Int, Int>

/// What the app says of its groups, and what their headings were told.
@Observable private final class ClosableGroups {
    /// The groups the app has open.
    var open: Set<Int>
    var opensGroupAfter: Duration? = .milliseconds(120)
    var closesGroup = LazyReorderGroupClosing.whenDragEnds
    var acceptsDrop = true
    /// The app's rule for every place, if it has one.
    @ObservationIgnored var allowsMove: ((Item, Move) -> Bool)?
    /// Without it no group opts in.
    @ObservationIgnored var isOptedIn = true
    @ObservationIgnored var refusing: Set<Int> = []
    /// The app is told of each drag.
    @ObservationIgnored var isToldOfDrags = false
    /// The groups the app gives no heading.
    @ObservationIgnored var headless: Set<Int> = []
    @ObservationIgnored var headingStates: [Int: LazyReorderHeadingState] = [:]
    /// How often each heading was evaluated.
    @ObservationIgnored var headingEvaluationCounts: [Int: Int] = [:]
    init(_ open: Set<Int>) { self.open = open }
}

private struct ClosableGroupsList: View {
    let model: ListModel, state: DragState<Int, Int>, closableGroups: ClosableGroups
    var showsDropPulse = false
    var isSideBySide = false

    var body: some View {
        Group {
            if isSideBySide {
                HStack(spacing: 0) { ForEach(model.groups) { list([$0]) } }
            } else {
                list(model.groups)
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) },
            allowsMove: closableGroups.allowsMove, preview: nil, state: state,
            onDragChange: closableGroups.isToldOfDrags ? { model.noteDragChange($0) } : nil
        ))
        .lazyReorderHeadingBehavior(opensGroupAfter: closableGroups.opensGroupAfter, closesGroup: closableGroups.closesGroup, acceptsDrop: closableGroups.acceptsDrop)
        .tint(Color(red: 0, green: 1, blue: 0))
        .environment(\._accessibilityReduceMotion, false)
    }

    private func list(_ groups: [ItemGroup]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(groups) { group in
                    if !closableGroups.headless.contains(group.id) {
                        LazyReorderHeading(of: group.id) { heading in
                            // Read as an app reads it: only what was read is told.
                            let _ = heading.isTargeted
                            let _ = closableGroups.headingStates[group.id] = heading
                            let _ = closableGroups.headingEvaluationCounts[group.id, default: 0] += 1
                            Color(red: 0, green: 0, blue: 1).frame(height: 36)
                        }
                    }
                    LazyReorderForEach(
                        group.items, in: group.id, isOpen: closableGroups.isOptedIn ? closableGroups.open.contains(group.id) : nil,
                        acceptsDrop: closableGroups.refusing.contains(group.id) ? { _ in false } : nil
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
    private static func model(_ closed: Int = 5) -> ListModel {
        func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        return ListModel([makeGroup(0, 3), makeGroup(1, closed), makeGroup(2, 0), makeGroup(3, 1), makeGroup(4, 2)])
    }

    private static func makeClosableGroups() -> ClosableGroups { ClosableGroups([0, 2, 3]) }

    private func makeList(_ model: ListModel, _ closableGroups: ClosableGroups, showsDropPulse: Bool = false, isSideBySide: Bool = false) -> HiddenWindowList {
        let list = HiddenWindowList(model) { ClosableGroupsList(model: $0, state: $1, closableGroups: closableGroups, showsDropPulse: showsDropPulse, isSideBySide: isSideBySide) }
        list.wait("the headings are there") { !list.state.headings.headingFrames.isEmpty }
        return list
    }

    private func heading(_ group: Int, in list: HiddenWindowList) -> CGRect? {
        list.state.headings.records.values.first { $0.groupID == group }?.heading?.frame
    }

    private func row(_ item: Int, in list: HiddenWindowList) -> CGRect? { list.state.rowRecords[item]?.row?.frame }

    /// Item 1 of group 0, at 76 to 116, is held at this point.
    private func hold(_ point: CGPoint, in list: HiddenWindowList) {
        list.hold(from: CGPoint(x: 40, y: 96), at: point)
        // The line and the background follow in the next update. What a heading reads comes a frame later.
        list.waitUntilStill(2)
    }

    private func middle(of group: Int, in list: HiddenWindowList) throws -> CGPoint {
        let frame = try #require(heading(group, in: list))
        return CGPoint(x: 40, y: frame.midY)
    }

    private func waitUntilOpen(_ group: Int, in list: HiddenWindowList, _ closableGroups: ClosableGroups) async throws {
        try await list.waitForDelayedWork("group \(group) opens") { closableGroups.headingStates[group]?.isOpenedByDrag == true && (list.state.rowRecords.values.contains { $0.row?.group == group } || list.state.emptyGroups[group]?.emptyGroup != nil) }
        list.waitUntilStill()
    }

    private func cancelDrag(in list: HiddenWindowList) {
        list.state.cancel()
        list.state.dragEnded(pressNumber: list.state.pressNumber)
        list.waitUntilStill()
    }

    private func drop(_ point: CGPoint, in list: HiddenWindowList) {
        list.drop(point)
        list.turn()
        list.waitUntilStill()
    }

    private func items(_ group: Int, _ model: ListModel) -> [Int] { model.groups[group].items.map(\.id) }

    // MARK: A drop on the heading

    @Test func aDropOnAClosedHeadingGoesToTheEnd() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups(), list = makeList(model, closableGroups)
        defer { list.close() }
        closableGroups.opensGroupAfter = nil
        list.waitUntilStill()
        #expect(row(100_000, in: list) == nil && heading(1, in: list) == CGRect(x: 0, y: 156, width: 300, height: 36))
        // All of the heading counts, its upper and its lower half.
        for y in [157, 191] as [CGFloat] {
            hold(CGPoint(x: 40, y: y), in: list)
            #expect(list.state.line == nil && list.state.highlight == heading(1, in: list), "at \(y): \(String(describing: list.state.highlight))")
            try await list.runDelayedWork()
            #expect(closableGroups.headingStates[1]?.isTargeted == true)
        }
        drop(CGPoint(x: 40, y: 174), in: list)
        #expect(model.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: nil, wasDroppedOnHeading: true)])
        #expect(items(1, model) == [100_000, 100_001, 100_002, 100_003, 100_004, 1])
        #expect(row(100_000, in: list) == nil && row(1, in: list) == nil, "the group stays closed")
        #expect(closableGroups.headingStates[1]?.isTargeted == false && list.state.highlight == nil)
    }

    /// Without it `before` is `nil` too, and `apply` puts the item at the end either way.
    @Test func aDropAfterTheLastRowIsNotOnAHeading() {
        let model = Self.model(), closableGroups = Self.makeClosableGroups(), list = makeList(model, closableGroups)
        defer { list.close() }
        list.hold(from: CGPoint(x: 40, y: 56), at: CGPoint(x: 40, y: 150))
        drop(CGPoint(x: 40, y: 150), in: list)
        #expect(model.moves == [MoveEnd(itemID: 0, groupID: 0, nextItemID: nil, wasDroppedOnHeading: false)])
        #expect(items(0, model) == [1, 2, 0])
    }

    /// The group of the item itself, which the app closes while it is held: the drag goes on, and a drop on its heading
    /// moves nothing.
    @Test func aDropOnTheHeadingOfItsOwnGroupIsNoMove() throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups(), list = makeList(model, closableGroups)
        defer { list.close() }
        closableGroups.opensGroupAfter = nil
        hold(CGPoint(x: 40, y: 140), in: list)
        closableGroups.open.remove(0)
        list.wait("group 0 is closed") { list.state.rowRecords[0] == nil }
        #expect(list.state.heldItemID == 1 && list.state.heldPicture != nil)
        let point = try middle(of: 0, in: list)
        hold(point, in: list)
        #expect(list.state.highlight == heading(0, in: list))
        drop(point, in: list)
        #expect(model.moves.isEmpty && items(0, model) == [0, 1, 2])
    }

    /// A list that holds only a closed group is found by its heading.
    @Test func aListWithNothingButAClosedGroupTakesTheItem() throws {
        let model = ListModel([ItemGroup(id: 0, items: (0..<3).map { Item(id: $0) }), ItemGroup(id: 1, items: [Item(id: 100)])])
        let closableGroups = ClosableGroups([0]), list = makeList(model, closableGroups, isSideBySide: true)
        defer { list.close() }
        closableGroups.opensGroupAfter = nil
        list.wait("both headings are there") { list.state.headings.headingFrames.count == 2 }
        let frame = try #require(heading(1, in: list))
        list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: frame.midX, y: 200))
        #expect(list.state.highlight == frame, "below the heading it is the nearest thing in that list: \(String(describing: list.state.highlight))")
        drop(CGPoint(x: frame.midX, y: frame.midY), in: list)
        #expect(model.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: nil, wasDroppedOnHeading: true)])
    }

    @Test func dropAndOpeningCanBeTurnedOff() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups(), list = makeList(model, closableGroups)
        defer { list.close() }
        closableGroups.acceptsDrop = false
        // Long enough for the heading to be told first.
        closableGroups.opensGroupAfter = .milliseconds(300)
        list.waitUntilStill()
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        #expect(list.state.highlight == nil && list.state.line == nil, "no background")
        // Told before the group opens.
        try await list.waitForDelayedWork("the heading is told") { closableGroups.headingStates[1]?.isTargeted == true }
        // It opens all the same, which also shows that it can.
        try await waitUntilOpen(1, in: list, closableGroups)
        cancelDrag(in: list)
        hold(point, in: list)
        drop(point, in: list)
        #expect(model.moves.isEmpty, "not to a row beside it either")
        closableGroups.acceptsDrop = true
        closableGroups.opensGroupAfter = nil
        list.waitUntilStill()
        hold(point, in: list)
        #expect(list.state.highlight == heading(1, in: list))
        try await Task.sleep(for: .milliseconds(150))
        try await list.runDelayedWork()
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil)
        drop(point, in: list)
        #expect(model.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: nil, wasDroppedOnHeading: true)])
    }

    @Test func aRefusingGroupNeitherChangesNorOpens() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.refusing = [1]
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await list.runDelayedWork()
        #expect(list.state.highlight == nil && list.state.line == nil && closableGroups.headingStates[1]?.isTargeted == true, "told, and no background")
        try await Task.sleep(for: .milliseconds(150))
        try await list.runDelayedWork()
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil)
        // One that does not refuse opens in far less.
        hold(try middle(of: 4, in: list), in: list)
        try await waitUntilOpen(4, in: list, closableGroups)
        cancelDrag(in: list)
    }

    /// Also a heading that takes no drop, which opens its group all the same.
    @Test(arguments: [true, false]) func aHeadingTheRuleRefusesDoesNotOpen(acceptsDrop: Bool) async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        var asked: [Move] = []
        closableGroups.allowsMove = { _, move in asked.append(move); return move.destination.groupID != 1 }
        closableGroups.acceptsDrop = acceptsDrop
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        try await list.runDelayedWork()
        #expect(list.state.highlight == nil && list.state.line == nil && closableGroups.headingStates[1]?.isTargeted == true)
        #expect(asked.last?.destination.groupID == 1 && asked.last?.wasDroppedOnHeading == true && asked.last?.destination.nextItemID == nil)
        try await Task.sleep(for: .milliseconds(150))
        try await list.runDelayedWork()
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil)
        drop(point, in: list)
        #expect(model.moves.isEmpty)
        // One that is not refused opens in far less.
        hold(try middle(of: 4, in: list), in: list)
        try await waitUntilOpen(4, in: list, closableGroups)
        cancelDrag(in: list)
    }

    /// The rows of the group refuse the item, its heading does not: opened by a hold there, the group stays open while the
    /// pointer is in it.
    @Test func aRefusedPlaceInAnOpenedGroupKeepsItOpen() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.allowsMove = { _, move in move.destination.groupID != 1 || move.wasDroppedOnHeading }
        closableGroups.opensGroupAfter = .milliseconds(30)
        closableGroups.closesGroup = .whenPointerLeaves
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        for y in [275, 370] as [CGFloat] {
            hold(CGPoint(x: 40, y: y), in: list)
            #expect(list.state.line == nil && closableGroups.headingStates[1]?.isOpenedByDrag == true, "at \(y)")
        }
        hold(CGPoint(x: 40, y: 50), in: list)
        list.wait("it is closed once the pointer has left") { row(100_000, in: list) == nil }
        cancelDrag(in: list)
    }

    @Test func withoutIsOpenAllIsAsBefore() async throws {
        let model = Self.model(2), closableGroups = Self.makeClosableGroups()
        closableGroups.isOptedIn = false
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        // Every group shows its rows, and the empty one its 32 points, below the heading of group 2 at 272 to 308.
        #expect(row(100_000, in: list)?.minY == 192)
        list.wait("the empty group is there") { list.state.emptyGroups[2]?.emptyGroup != nil }
        #expect(list.state.emptyGroups[2]?.emptyGroup?.frame == CGRect(x: 0, y: 308, width: 300, height: 32))
        hold(CGPoint(x: 40, y: 165), in: list)
        #expect(list.state.line != nil && list.state.highlight == nil, "the upper half of a heading means the group above")
        #expect(closableGroups.headingStates[1]?.isTargeted == false)
        try await Task.sleep(for: .milliseconds(150))
        try await list.runDelayedWork()
        #expect(closableGroups.headingStates.values.allSatisfy { !$0.isOpenedByDrag && !$0.isTargeted })
        cancelDrag(in: list)
    }

    /// The rule alone: a heading that takes, at 100 to 136, with a row above it at 60 to 100 and one below the next
    /// heading at 172 to 212.
    @Test(arguments: [(80.0, "row"), (99, "row"), (100, "heading"), (118, "heading"), (135, "heading"), (150, "heading"), (160, "row"), (190, "row")])
    func aHeadingTakesAllOfItselfAndElseOnlyWhereItIsNearest(y: CGFloat, expected: String) {
        let view = CGRect(x: 0, y: 0, width: 300, height: 400)
        let rows = [(1, 60.0), (2, 172.0)].map { RowFrame(id: $0.0, group: 0, frame: CGRect(x: 0, y: $0.1, width: 300, height: 40), viewport: view) }
        let taking = [(group: 1, heading: HeadingFrame(frame: CGRect(x: 0, y: 100, width: 300, height: 36), viewport: view))]
        let target = DropTarget<Int, Int>.find(at: CGPoint(x: 40, y: y), in: view, rows: rows, emptyGroups: [], headings: taking.map(\.heading), acceptingHeadings: taking)
        if case .heading = target { #expect(expected == "heading") } else { #expect(expected == "row", "\(String(describing: target))") }
    }

    /// A closed group between two headings has none of its own.
    @Test func aClosedGroupWithNoHeadingIsTold() {
        for headless in [false, true] {
            let model = Self.model(), closableGroups = Self.makeClosableGroups()
            closableGroups.headless = headless ? [1] : []
            let list = makeList(model, closableGroups)
            defer { list.close() }
            hold(CGPoint(x: 40, y: 50), in: list)
            #expect(list.state.hasWarnedOfMissingHeading == headless)
            cancelDrag(in: list)
        }
    }

    // MARK: A hold on the heading

    @Test func theHoldOpensOnlyAfterAllItsTime() {
        var hold = HeadingHold<Int>()
        let start = ContinuousClock.now, wait = Duration.seconds(1)
        #expect(hold.remainingTime(on: 1, after: wait, isScrolling: false, at: start) == wait)
        #expect(hold.remainingTime(on: 1, after: wait, isScrolling: false, at: start + .milliseconds(999)) == .milliseconds(1))
        #expect(hold.remainingTime(on: 1, after: wait, isScrolling: false, at: start + wait) == .zero)
        // Off the heading, and back: from the start.
        #expect(hold.remainingTime(on: nil, after: wait, isScrolling: false, at: start + wait) == nil)
        #expect(hold.remainingTime(on: 1, after: wait, isScrolling: false, at: start + wait) == wait)
    }

    @Test func anotherHeadingStartsTheClockAgain() {
        var hold = HeadingHold<Int>()
        let start = ContinuousClock.now, wait = Duration.seconds(1)
        #expect(hold.remainingTime(on: 1, after: wait, isScrolling: false, at: start) == wait)
        #expect(hold.remainingTime(on: 2, after: wait, isScrolling: false, at: start + .milliseconds(900)) == wait)
        #expect(hold.remainingTime(on: 2, after: wait, isScrolling: false, at: start + wait) == .milliseconds(900))
        // While the list scrolls by itself nothing counts.
        #expect(hold.remainingTime(on: 2, after: wait, isScrolling: true, at: start + .seconds(3)) == nil)
        #expect(hold.remainingTime(on: 2, after: wait, isScrolling: false, at: start + .seconds(4)) == wait)
    }

    @Test func heldOnItsHeadingAGroupOpensAndTakesTheItemBetweenItsRows() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups(), list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil)
        try await waitUntilOpen(1, in: list, closableGroups)
        #expect(heading(1, in: list)?.minY == 156 && row(100_000, in: list) == CGRect(x: 0, y: 192, width: 300, height: 40))
        // Open and with rows, its heading has its halves as any other.
        hold(CGPoint(x: 40, y: 185), in: list)
        try await list.runDelayedWork()
        #expect(list.state.highlight == nil && list.state.line?.midY == 192 && closableGroups.headingStates[1]?.isTargeted == false, "\(String(describing: list.state.line))")
        hold(CGPoint(x: 40, y: 275), in: list)
        #expect(list.state.line?.midY == 272)
        drop(CGPoint(x: 40, y: 275), in: list)
        #expect(model.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: 100_002)])
        #expect(row(100_000, in: list) == nil && closableGroups.headingStates[1]?.isOpenedByDrag == false, "closed again, as the app says")
    }

    /// Over one heading after another, none long enough, and then held on one.
    @Test func movingOverHeadingsOpensOnlyTheOneThatIsHeld() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(300)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        // Each of the first two for less than the time, both together for more.
        for group in [1, 2] {
            hold(try middle(of: group, in: list), in: list)
            try await Task.sleep(for: .milliseconds(170))
            list.waitUntilStill(2)
        }
        let came = ContinuousClock.now
        hold(try middle(of: 4, in: list), in: list)
        try await waitUntilOpen(4, in: list, closableGroups)
        #expect(ContinuousClock.now - came >= .milliseconds(300), "its own time is counted from when the item came to it")
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == false && closableGroups.headingStates[2]?.isOpenedByDrag == false)
        #expect(row(100_000, in: list) == nil && list.state.emptyGroups[2]?.emptyGroup == nil)
        cancelDrag(in: list)
    }

    /// Near an edge the list scrolls by itself: no heading opens while it does, and one does when it has stopped under
    /// a pointer that stands still.
    @Test func noHeadingOpensWhileTheListScrollsByItself() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(40)
        model.groups[3].items = (0..<20).map { Item(id: 300_000 + $0) }
        let list = makeList(model, closableGroups)
        defer { list.close() }
        // The heading of group 1 at 6 to 42.
        list.scroll(to: 150)
        list.waitUntilStill()
        let edges = try #require(list.state.overlay?.edgeScroller), scroller = try #require(list.scrollView)
        let start = CGPoint(x: 40, y: try #require(row(300_000, in: list)).midY)
        list.hold(from: start, at: CGPoint(x: 40, y: 20))
        list.waitUntilStill(2)
        // The heading is told a frame later, while the list scrolls on.
        try await list.waitForDelayedWork("the heading of group 1 is told") { closableGroups.headingStates[1]?.isTargeted == true }
        #expect(edges.isRunning && closableGroups.headingStates[1]?.isTargeted == true)
        try await Task.sleep(for: .milliseconds(150))
        try await list.runDelayedWork()
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == false && scroller.contentView.bounds.minY == 150)
        // At the lower edge the list scrolls to its end, where the heading of group 4 comes under the pointer.
        list.hold(from: start, at: CGPoint(x: 40, y: 382))
        for _ in 0..<2_000 where edges.isRunning {
            edges.step(seconds: 1 / 120)
            list.turn()
        }
        #expect(!edges.isRunning && heading(4, in: list)?.maxY == 400, "\(String(describing: heading(4, in: list)))")
        try await list.waitForDelayedWork("group 4 opens under a pointer that stands still") { closableGroups.headingStates[4]?.isOpenedByDrag == true }
        cancelDrag(in: list)
    }

    @Test func anEmptyGroupShowsNoSpaceAndTakesTheItemByItsHeadingOrWhatOpens() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups(), list = makeList(model, closableGroups)
        defer { list.close() }
        closableGroups.opensGroupAfter = nil
        list.waitUntilStill()
        #expect(list.state.emptyGroups[2] == nil && heading(3, in: list)?.minY == heading(2, in: list)?.maxY, "nothing but its heading")
        hold(try middle(of: 2, in: list), in: list)
        #expect(list.state.highlight == heading(2, in: list))
        drop(try middle(of: 2, in: list), in: list)
        #expect(model.moves == [MoveEnd(itemID: 1, groupID: 2, nextItemID: nil, wasDroppedOnHeading: true)])
        // The app has it open, so the item is seen right below its heading.
        #expect(row(1, in: list)?.minY == heading(2, in: list)?.maxY)
        model.groups = Self.model().groups
        model.moves = []
        closableGroups.opensGroupAfter = .milliseconds(30)
        list.wait("the group is empty again") { row(1, in: list)?.minY == 76 }
        hold(try middle(of: 2, in: list), in: list)
        try await waitUntilOpen(2, in: list, closableGroups)
        let emptyGroupFrame = try #require(list.state.emptyGroups[2]?.emptyGroup?.frame)
        #expect(emptyGroupFrame.height == 32 && emptyGroupFrame.minY == heading(2, in: list)?.maxY, "\(emptyGroupFrame)")
        // Still empty, so its heading still takes the item.
        hold(try middle(of: 2, in: list), in: list)
        #expect(list.state.highlight == heading(2, in: list))
        hold(CGPoint(x: 40, y: emptyGroupFrame.midY), in: list)
        #expect(list.state.highlight == emptyGroupFrame)
        drop(CGPoint(x: 40, y: emptyGroupFrame.midY), in: list)
        #expect(model.moves == [MoveEnd(itemID: 1, groupID: 2, nextItemID: nil, wasDroppedOnHeading: false)])
    }

    // MARK: Closing again

    enum DragEnd: CaseIterable { case drop, dropOnHeading, cancel, dropOutside, endWithoutRelease }

    @Test(arguments: DragEnd.allCases) func everyWayADragEndsClosesWhatItOpened(end: DragEnd) async throws {
        // Short, so that the heading of the empty group below stays in view.
        let model = Self.model(2), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        closableGroups.isToldOfDrags = true
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        switch end {
        case .drop:
            hold(CGPoint(x: 40, y: 235), in: list)
            drop(CGPoint(x: 40, y: 235), in: list)
        case .dropOnHeading:
            let point = try middle(of: 2, in: list)
            closableGroups.opensGroupAfter = nil
            list.waitUntilStill()
            hold(point, in: list)
            drop(point, in: list)
        case .cancel: list.state.cancel()
        case .dropOutside: drop(CGPoint(x: -50, y: 100), in: list)
        case .endWithoutRelease: list.state.dragEnded(pressNumber: list.state.pressNumber)
        }
        list.turn()
        list.waitUntilStill()
        #expect(row(100_000, in: list) == nil && closableGroups.headingStates[1]?.isOpenedByDrag == false && list.state.groupsOpenedByDrag.isEmpty)
        #expect(heading(2, in: list)?.minY == heading(1, in: list)?.maxY)
        #expect(model.moves.count == (end == .drop || end == .dropOnHeading ? 1 : 0))
        try await list.runDelayedWork()
        #expect(model.toldBeginsAndEnds == [.began, model.moves.isEmpty ? .cancelled : .dropped])
    }

    @Test func itClosesWhenThePointerLeavesTheGroup() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        closableGroups.closesGroup = .whenPointerLeaves
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        // In its rows, and in the upper half of its own heading, which means the group above, it is still in it.
        for y in [275, 160, 370] as [CGFloat] {
            hold(CGPoint(x: 40, y: y), in: list)
            #expect(closableGroups.headingStates[1]?.isOpenedByDrag == true, "at \(y)")
        }
        hold(CGPoint(x: 40, y: 50), in: list)
        list.wait("it is closed") { row(100_000, in: list) == nil && closableGroups.headingStates[1]?.isOpenedByDrag == false }
        #expect(list.state.heldItemID == 1 && model.moves.isEmpty)
        cancelDrag(in: list)
    }

    @Test func itClosesSoLongAfterThePointerLeft() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        closableGroups.closesGroup = .afterPointerLeaves(.milliseconds(200))
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        hold(CGPoint(x: 40, y: 50), in: list)
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == true, "not right away")
        // Back before the time is over: it stays.
        hold(CGPoint(x: 40, y: 275), in: list)
        try await Task.sleep(for: .milliseconds(300))
        try await list.runDelayedWork()
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == true)
        hold(CGPoint(x: 40, y: 50), in: list)
        try await list.waitForDelayedWork("it is closed") { row(100_000, in: list) == nil && closableGroups.headingStates[1]?.isOpenedByDrag == false }
        cancelDrag(in: list)
    }

    // MARK: The list stays where it stood

    /// Group 0 with the held item, group 1 which the drag opens above what is then in view, ten rows, group 3 closed,
    /// and more below. Rows of very different heights.
    private static func tall(_ size: Int, first: Int = 3) -> ListModel {
        func makeGroup(_ id: Int, _ count: Int) -> ItemGroup {
            ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0, height: [28, 44, 32, 96, 60, 28, 160, 40][($0 + id) % 8]) })
        }
        return ListModel([makeGroup(0, first), makeGroup(1, size), makeGroup(2, 10), makeGroup(3, 5)] + (4..<10).map { makeGroup($0, 20) })
    }

    private static func allOpenExceptGroups1And3() -> ClosableGroups { ClosableGroups(Set([0, 2]).union(4..<10)) }

    /// A row or a heading, with where it starts.
    private enum Piece: Hashable { case row(Int), heading(Int) }

    private func pieces(_ list: HiddenWindowList) -> [Piece: CGFloat] {
        var all: [Piece: CGFloat] = [:]
        for (id, record) in list.state.rowRecords { if let frame = record.row?.frame, frame.maxY > 0.5, frame.minY < 399.5 { all[.row(id)] = frame.minY } }
        for record in list.state.headings.records.values {
            if let group = record.groupID, let frame = record.heading?.frame, frame.maxY > 0.5, frame.minY < 399.5 { all[.heading(group)] = frame.minY }
        }
        return all
    }

    /// Holds item 0, the first of group 0, on the heading of group 1 until that is open, and scrolls on until the
    /// heading of group 3 is at 200. Then every group but that of the drag stays as the app says.
    private func openGroup1AndScrollPast(_ list: HiddenWindowList, _ closableGroups: ClosableGroups) async throws -> CGPoint {
        let start = CGPoint(x: 40, y: try #require(row(0, in: list)).midY)
        list.hold(from: start, at: try middle(of: 1, in: list))
        try await waitUntilOpen(1, in: list, closableGroups)
        closableGroups.opensGroupAfter = .seconds(60)
        // Aside, so that no heading is under the pointer while the list scrolls.
        list.hold(from: start, at: CGPoint(x: 40, y: 390))
        list.waitUntilStill(2)
        for _ in 0..<300 {
            if let frame = heading(3, in: list) {
                if abs(frame.minY - 200) < 0.6 { break }
                list.scroll(to: (list.scrollView?.contentView.bounds.minY ?? 0) + frame.minY - 200)
            } else {
                let shownGroups = Set(list.state.rowRecords.values.compactMap(\.row?.group))
                let way: CGFloat = shownGroups.contains { $0 > 3 } ? -300 : shownGroups.contains(1) && shownGroups.count == 1 ? 1_500 : 300
                list.scroll(to: (list.scrollView?.contentView.bounds.minY ?? 0) + way)
            }
            list.waitUntilStill(2)
        }
        list.waitUntilStill()
        #expect(abs(try #require(heading(3, in: list)).minY - 200) < 0.6 && !pieces(list).keys.contains { if case .row(let id) = $0 { id / 100_000 == 1 } else { false } })
        return start
    }

    enum EndThatCloses: CaseIterable { case drop, dropOnHeading, cancel, dropOutside, emptied }

    @Test(arguments: [5, 50, 500], EndThatCloses.allCases) func closingAboveKeepsTheListWhereItStood(size: Int, end: EndThatCloses) async throws {
        let model = Self.tall(size, first: end == .emptied ? 1 : 3), closableGroups = Self.allOpenExceptGroups1And3()
        closableGroups.opensGroupAfter = .milliseconds(20)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        let start = try await openGroup1AndScrollPast(list, closableGroups)
        let height = model.groups[0].items[0].height
        // On the heading of group 3, or beside a row of group 2 above it.
        let above = list.state.rowRecords.values.compactMap(\.row).filter { $0.group == 2 && $0.frame.midY > 20 }.max { $0.frame.midY < $1.frame.midY }
        let beside = CGPoint(x: 40, y: try #require(above).frame.midY - 3)
        let point = end == .dropOnHeading ? try middle(of: 3, in: list) : beside
        list.hold(from: start, at: point)
        list.waitUntilStill()
        let before = pieces(list)
        #expect(before.count > 3)
        switch end {
        case .cancel: list.state.cancel()
        case .dropOutside: list.drop(CGPoint(x: -50, y: point.y))
        case .drop, .dropOnHeading, .emptied: list.drop(point)
        }
        list.turn()
        let first = pieces(list)
        list.waitUntilStill(10)
        let later = pieces(list)
        #expect(row(100_000, in: list) == nil, "closed")
        #expect(model.moves.count == (end == .cancel || end == .dropOutside ? 0 : 1))
        // What was seen is where it was, or, beside where the item went, lower or higher by the item's height.
        let allowed: [CGFloat] = end == .cancel || end == .dropOutside ? [0] : [0, height, -height]
        for (when, now) in [("in the first frame", first), ("later", later)] {
            let shifts = before.compactMap { piece, y in piece == .row(0) ? nil : now[piece].map { (piece, $0 - y) } }
            #expect(shifts.count >= before.count - 2, "\(when): \(shifts.count) of \(before.count) still seen")
            #expect(shifts.allSatisfy { shift in allowed.contains { abs(shift.1 - $0) <= 1 } }, "\(when): \(shifts)")
            #expect(shifts.contains { abs($0.1) <= 1 }, "\(when): \(shifts)")
        }
        #expect(first.filter { before[$0.key] != nil } == later.filter { before[$0.key] != nil }, "nothing moves after the first frame")
    }

    /// All that is in view belongs to the group that closes: its heading comes to the upper edge.
    @Test func whenNothingSeenStaysTheHeadingOfTheGroupIsAtTheTop() async throws {
        let model = Self.tall(500), closableGroups = Self.allOpenExceptGroups1And3()
        closableGroups.opensGroupAfter = .milliseconds(20)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        let start = CGPoint(x: 40, y: try #require(row(0, in: list)).midY)
        list.hold(from: start, at: try middle(of: 1, in: list))
        try await waitUntilOpen(1, in: list, closableGroups)
        list.hold(from: start, at: CGPoint(x: 40, y: 200))
        list.scroll(to: 8_000)
        list.wait("only rows of group 1 are seen") {
            let seen = pieces(list)
            return !seen.isEmpty && seen.keys.allSatisfy { if case .row(let id) = $0 { id / 100_000 == 1 } else { false } }
        }
        list.state.cancel()
        list.turn()
        #expect(abs(try #require(heading(1, in: list)).minY) <= 1, "\(String(describing: heading(1, in: list)))")
        list.waitUntilStill(10)
        #expect(abs(try #require(heading(1, in: list)).minY) <= 1)
    }

    /// The list can't be scrolled to before its start: then what is below the closed group moves up.
    @Test func nearTheStartOfTheListWhatIsBelowMovesUp() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        list.scroll(to: 60)
        list.waitUntilStill()
        hold(CGPoint(x: 40, y: 380), in: list)
        list.state.cancel()
        list.turn()
        list.waitUntilStill()
        #expect(list.scrollView?.contentView.bounds.minY == 0 && row(0, in: list)?.minY == 36)
    }

    /// The app has the group open from its move on: its rows are never gone, and are the same ones.
    @Test func anAppThatOpensInItsMoveShowsNoClosedFrame() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        model.onMove = { model, move in
            move.apply(to: &model.groups, items: \.items)
            closableGroups.open.insert(move.destination.groupID)
        }
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        hold(CGPoint(x: 40, y: 275), in: list)
        let record = try #require(list.state.rowRecords[100_000])
        var frames = 0, closed = 0
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated {
                frames += 1
                if list.state.rowRecords[100_000] !== record || list.state.rowRecords[100_000]?.row == nil { closed += 1 }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        defer { CFRunLoopObserverInvalidate(observer) }
        drop(CGPoint(x: 40, y: 275), in: list)
        #expect(frames > 0 && closed == 0, "\(closed) of \(frames)")
        #expect(list.state.rowRecords[100_000] === record && items(1, model)[2] == 1)
    }

    /// The group is opened by the drag and then taken away, and it comes back before the drag is over.
    @Test func anOpenedGroupThatIsTakenAwayAndComesBackIsClosedAfterTheDrag() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        closableGroups.opensGroupAfter = nil
        let group = model.groups.remove(at: 1)
        list.wait("group 1 is gone") { heading(1, in: list) == nil }
        model.groups.insert(group, at: 1)
        list.wait("group 1 is back") { heading(1, in: list) != nil }
        cancelDrag(in: list)
        #expect(closableGroups.headingStates[1]?.isOpenedByDrag == false && row(100_000, in: list) == nil, "as the app says")
    }

    /// The list is scrolled, and the item comes from above the closed group: what was above it goes up with the drop, as
    /// after a drop beside a row. The list is not scrolled back to hold the heading.
    @Test func aDropOnAClosedHeadingLeavesTheListWhereItWas() throws {
        func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        let model = ListModel([makeGroup(0, 20), makeGroup(1, 3), makeGroup(2, 20)]), closableGroups = ClosableGroups([0, 2]), list = makeList(model, closableGroups)
        defer { list.close() }
        closableGroups.opensGroupAfter = nil
        list.scroll(to: 600)
        list.waitUntilStill()
        // The heading of group 1 is at 236, and item 16 at 76 to 116.
        let point = try middle(of: 1, in: list)
        list.hold(from: CGPoint(x: 40, y: 96), at: point)
        list.waitUntilStill(2)
        drop(point, in: list)
        #expect(model.moves == [MoveEnd(itemID: 16, groupID: 1, nextItemID: nil, wasDroppedOnHeading: true)])
        let scrolled = try #require(list.scrollView).contentView.bounds.minY, now = try #require(heading(1, in: list)).minY
        #expect(scrolled == 600 && now == 196, "scrolled to \(scrolled), heading at \(now)")
    }

    /// What the drag opened and the app has deleted meanwhile closes nothing at the drop: the list is left as it is.
    @Test func aDropAfterAnOpenedGroupWasDeletedLeavesTheListWhereItWas() async throws {
        func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        let model = ListModel([makeGroup(0, 20), makeGroup(1, 3), makeGroup(2, 20)]), closableGroups = ClosableGroups([0, 2]), list = makeList(model, closableGroups)
        defer { list.close() }
        closableGroups.opensGroupAfter = .milliseconds(30)
        list.scroll(to: 600)
        list.waitUntilStill()
        // The heading of group 1 is at 236, and item 16 at 76 to 116.
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        model.groups.remove(at: 1)
        list.wait("group 1 is gone") { heading(1, in: list) == nil }
        // Now the first row of group 2 is at 272 to 312.
        let point = CGPoint(x: 40, y: 300)
        hold(point, in: list)
        drop(point, in: list)
        #expect(model.moves == [MoveEnd(itemID: 16, groupID: 2, nextItemID: 200_001)])
        let scrolled = try #require(list.scrollView).contentView.bounds.minY
        #expect(scrolled == 600, "scrolled to \(scrolled)")
    }

    /// The group has opened and nothing of it is drawn yet: the drop counts for what is seen, the closed group.
    @Test func aDropInTheMomentOfTheOpeningCountsForTheHeading() throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .seconds(60)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        // As if it had been held there for long: the next movement of the pointer opens the group.
        list.state.headingHold = HeadingHold()
        _ = list.state.headingHold.remainingTime(on: 1, after: .seconds(60), isScrolling: false, at: .now - .seconds(61))
        list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 41, y: point.y))
        #expect(list.state.groupsOpenedByDrag[1] != nil && row(100_000, in: list) == nil, "opened, and not drawn yet")
        drop(CGPoint(x: 41, y: point.y), in: list)
        #expect(model.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: nil, wasDroppedOnHeading: true)])
        #expect(row(100_000, in: list) == nil && closableGroups.headingStates[1]?.isOpenedByDrag == false)
    }

    /// Deleted or opened by the app: nothing is counted for it any more.
    @Test(arguments: [true, false]) func theClockStopsForAGroupThatTheAppTakesAwayOrOpens(isDeleted: Bool) throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .seconds(60)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        #expect(list.state.headingHold.current?.group == 1)
        if isDeleted {
            model.groups.remove(at: 1)
        } else {
            closableGroups.open.insert(1)
        }
        list.waitUntilStill()
        #expect(list.state.headingHold.current?.group != 1 && list.state.heldItemID == 1)
    }

    /// The app can refuse a move in `move` as well: nothing is pulsed then.
    @Test func aDropOnAHeadingThatMovesNothingShowsNoPulse() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = nil
        model.onMove = { _, _ in }
        let list = makeList(model, closableGroups, showsDropPulse: true)
        defer { list.close() }
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        drop(point, in: list)
        try await list.runDelayedWork()
        #expect(model.moves.count == 1 && list.state.overlay?.startedPulses.isEmpty == true)
    }

    /// With the settings as they are: once it has opened, every frame shows the group open and what is above it where it
    /// was, until the release. After that every frame shows the same.
    @Test func noFrameFromTheOpeningOnShowsTheGroupClosedAgain() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        var seen: [[Piece: CGFloat]] = []
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated { seen.append(pieces(list)) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        defer { CFRunLoopObserverInvalidate(observer) }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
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
        let model = Self.model(50), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = nil
        model.onMove = { model, move in
            move.apply(to: &model.groups, items: \.items)
            closableGroups.open.insert(move.destination.groupID)
        }
        let list = makeList(model, closableGroups, showsDropPulse: true)
        defer { list.close() }
        let point = try middle(of: 1, in: list)
        hold(point, in: list)
        drop(point, in: list)
        let frame = try #require(row(1, in: list), "the row of the item is built")
        // By the least that shows it: at the lower edge.
        #expect(abs(frame.maxY - 400) <= 1, "\(frame)")
        let stage = try #require(list.state.overlay)
        try await list.waitForDelayedWork("the pulse is there") { !stage.startedPulses.isEmpty }
        #expect(stage.startedPulses.last?.row == row(1, in: list), "\(String(describing: stage.startedPulses.last?.row))")
    }

    /// With the settings as they are: from the opening to half a second after the release every frame shows the list
    /// where it stays.
    @Test func noFrameOfAClosingShowsAnotherPlace() async throws {
        let model = Self.tall(5), closableGroups = Self.allOpenExceptGroups1And3()
        closableGroups.opensGroupAfter = .milliseconds(20)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        let start = try await openGroup1AndScrollPast(list, closableGroups)
        let above = list.state.rowRecords.values.compactMap(\.row).filter { $0.group == 2 && $0.frame.midY > 20 }.max { $0.frame.midY < $1.frame.midY }
        let point = CGPoint(x: 40, y: try #require(above).frame.midY - 3)
        list.hold(from: start, at: point)
        list.waitUntilStill()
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
    enum EndBelowOpenedGroup: CaseIterable { case cancel, dropOutside, drop, keptOpen, movedLater }

    struct Below: Sendable {
        let end: EndBelowOpenedGroup
        /// Past the end of the opened group, which is still seen above, or so far that none of it is.
        let isOpenedGroupOutOfView: Bool
        let isDraggedUp: Bool

        nonisolated static let all = EndBelowOpenedGroup.allCases.flatMap { end in
            [false, true].flatMap { isOpenedGroupOutOfView in [true, false].map { Below(end: end, isOpenedGroupOutOfView: isOpenedGroupOutOfView, isDraggedUp: $0) } }
        }
    }

    /// All that the system could draw at a moment, as far as a list that is not shown tells it.
    private struct DrawnSnapshot: Equatable {
        let pieceTops: [Piece: CGFloat]
        let hasPicture, hasLine, isDimmed, isOpened: Bool
    }

    private func drawnSnapshot(_ list: HiddenWindowList) -> DrawnSnapshot {
        DrawnSnapshot(
            pieceTops: pieces(list), hasPicture: list.state.heldPicture != nil, hasLine: list.state.line != nil,
            isDimmed: list.state.rowRecords[200_002]?.isDimmed == true, isOpened: list.state.headings.status(of: 1).isOpenedByDrag
        )
    }

    private final class Moments {
        var all: [DrawnSnapshot] = []
        var isDone: Bool { all.count == 2 }
    }

    /// Releases from the run loop, as a real release does, and looks at the list at each moment in which the system could
    /// draw it: as the release returns, and right before the first frame after it.
    private func release(_ list: HiddenWindowList, _ act: @escaping @MainActor () -> Void) async throws -> [DrawnSnapshot] {
        let moments = Moments()
        let recordMoment = { @MainActor in
            list.view.layoutSubtreeIfNeeded()
            moments.all.append(drawnSnapshot(list))
        }
        let timer = Timer(timeInterval: 0, repeats: false) { _ in
            MainActor.assumeIsolated {
                act()
                recordMoment()
                // The last before Core Animation takes the frame, which it does at 2,000,000.
                let draws = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 1_999_999) { _, _ in
                    MainActor.assumeIsolated { recordMoment() }
                }
                CFRunLoopAddObserver(CFRunLoopGetMain(), draws, .commonModes)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        try await sleepUntil("the release and the first frame", interval: .milliseconds(5), snapshot: { moments.all.count }, condition: { moments.isDone })
        return moments.all
    }

    /// Opens group 1 of 500 by a hold, scrolls past it and holds item 200_002 over its own group again, below that.
    /// - Parameter further: how far past the point where all is where it was.
    private func holdBelow(_ model: ListModel, _ closableGroups: ClosableGroups, further: CGFloat = 0, at y: CGFloat = 238) async throws -> HiddenWindowList {
        let list = makeList(model, closableGroups)
        closableGroups.opensGroupAfter = .milliseconds(30)
        list.waitUntilStill()
        // Item 200_002, the third of group 2, is held at 328 on the heading of group 1.
        list.hold(from: CGPoint(x: 40, y: 328), at: CGPoint(x: 40, y: 174))
        try await waitUntilOpen(1, in: list, closableGroups)
        // In steps smaller than the list is high: after one far step the rows are not where they were.
        let clip = try #require(list.scrollView).contentView
        for step in [CGFloat](repeating: 250, count: 80) + [further] where step > 0 {
            clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + step))
            list.view.layoutSubtreeIfNeeded()
        }
        list.waitUntilStill()
        #expect(row(200_002, in: list)?.minY == 308 - further, "500 rows further, all is where it was")
        list.hold(from: CGPoint(x: 40, y: 328), at: CGPoint(x: 40, y: y))
        list.waitUntilStill()
        return list
    }

    private static func below() -> (ListModel, ClosableGroups) {
        func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0) }) }
        return (ListModel([makeGroup(0, 3), makeGroup(1, 500), makeGroup(2, 12), makeGroup(3, 500)]), ClosableGroups([0, 2, 3]))
    }

    /// From the release on the list is drawn as it was held, or as it then stays: nothing between the two.
    @Test(arguments: Below.all) func aDragEndedBelowAnOpenedGroupDrawsNoFrameBetween(_ below: Below) async throws {
        let (end, isOpenedGroupOutOfView, isDraggedUp) = (below.end, below.isOpenedGroupOutOfView, below.isDraggedUp)
        let (model, closableGroups) = Self.below()
        switch end {
        case .keptOpen:
            model.onMove = { model, move in
                move.apply(to: &model.groups, items: \.items)
                closableGroups.open.insert(1)
            }
        case .movedLater: model.onMove = { model, move in Task { move.apply(to: &model.groups, items: \.items) } }
        case .cancel, .dropOutside, .drop: break
        }
        // In the upper half of the row that the item comes before, or the lower half of the one it comes after.
        let y: CGFloat = isDraggedUp ? (isOpenedGroupOutOfView ? 80 : 238) : (isOpenedGroupOutOfView ? 218 : 378)
        let anchor = isDraggedUp ? (isOpenedGroupOutOfView ? 200_001 : 200_000) : (isOpenedGroupOutOfView ? 200_004 : 200_003)
        let list = try await holdBelow(model, closableGroups, further: isOpenedGroupOutOfView ? 200 : 0, at: y)
        defer { list.close() }
        let held = drawnSnapshot(list)
        let stood = try #require(held.pieceTops[.row(anchor)])
        #expect(held.hasPicture && held.hasLine && held.isOpened && held.pieceTops.keys.contains { if case .row(let id) = $0 { id / 100_000 == 1 } else { false } } == !isOpenedGroupOutOfView)
        var seen: [DrawnSnapshot] = [], isReleased = false
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated { if isReleased { seen.append(drawnSnapshot(list)) } }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        defer { CFRunLoopObserverInvalidate(observer) }
        let moments = try await release(list) {
            isReleased = true
            switch end {
            case .cancel: list.state.cancel()
            case .dropOutside: list.drop(CGPoint(x: -40, y: y))
            case .drop, .keptOpen, .movedLater: list.drop(CGPoint(x: 40, y: y))
            }
        }
        // What waits in the main queue runs only when the test gives way.
        try await list.runDelayedWork()
        let all = moments + seen
        let after = try #require(all.last)
        #expect(!after.hasPicture && !after.hasLine && !after.isDimmed && !after.isOpened && list.state.groupsOpenedByDrag.isEmpty, "nothing is left of the drag")
        // An app that changes its data later is drawn closed before that, never open with the drag over.
        let third = all.filter { $0 != held && $0 != after && !(end == .movedLater && !$0.isOpened && !$0.hasPicture) }
        #expect(third.isEmpty, "held: \(held)\nfinal: \(after)\nalso: \(third)")
        let move = MoveEnd(itemID: 200_002, groupID: 2, nextItemID: isDraggedUp ? anchor : anchor + 1)
        let item = after.pieceTops[.row(200_002)], row = after.pieceTops[.row(anchor)]
        switch end {
        case .cancel, .dropOutside:
            #expect(model.moves.isEmpty && item == held.pieceTops[.row(200_002)] && row == stood, "where it stood: \(after)")
        case .drop, .movedLater:
            // The row under the pointer stays. Not where that would take the list before its start.
            let kept = isDraggedUp || isOpenedGroupOutOfView ? stood : stood - 40
            #expect(model.moves == [move] && row == kept && item == kept + (isDraggedUp ? -40 : 40), "\(after)")
        // Nothing closes: a drop as any other, where the line was.
        case .keptOpen:
            let kept = isDraggedUp ? stood + 40 : stood - 40
            #expect(model.moves == [move] && row == kept && item == kept + (isDraggedUp ? -40 : 40), "\(after)")
        }
    }

    enum ChangeAfterRelease: CaseIterable { case itemAddedAbove, heldItemDeleted, rowOfThePlaceDeleted }

    /// The list is told of a change between the release and the turn that carries the drop out: the move is as the data is
    /// then, and there is none when the item or the row of the place is gone.
    @Test(arguments: ChangeAfterRelease.allCases) func aChangeBetweenTheReleaseAndTheMoveIsInTheMove(change: ChangeAfterRelease) async throws {
        let (model, closableGroups) = Self.below()
        model.onMove = { _, _ in }
        let list = try await holdBelow(model, closableGroups)
        defer { list.close() }
        list.drop(CGPoint(x: 40, y: 238))
        #expect(model.moves.isEmpty, "nothing is done yet")
        switch change {
        case .itemAddedAbove: model.groups[2].items.insert(Item(id: 999_999), at: 0)
        case .heldItemDeleted: model.groups[2].items.removeAll { $0.id == 200_002 }
        case .rowOfThePlaceDeleted: model.groups[2].items.removeAll { $0.id == 200_000 }
        }
        list.state.updateItems(GroupItems(model.groups[2].items), for: 2)
        list.turn()
        list.waitUntilStill()
        guard change == .itemAddedAbove else {
            #expect(model.moves.isEmpty && list.state.heldItemID == nil)
            return
        }
        let move = try #require(model.moves.first)
        #expect(model.moves.count == 1 && move.source.indexInGroup == 3 && move.source.previousItemID == 200_001 && move.source.nextItemID == 200_003)
        #expect(move.destination.indexInGroup == 1 && move.destination.previousItemID == 999_999 && move.destination.nextItemID == 200_000)
    }

    /// The rule says no only in the turn after the release: the app is told so before the end.
    @Test func aMoveRefusedOnlyAfterTheReleaseIsToldAsRefused() async throws {
        let (model, closableGroups) = Self.below()
        closableGroups.isToldOfDrags = true
        // At the release the item is the third of its group.
        closableGroups.allowsMove = { _, move in move.source.indexInGroup == 2 }
        model.onMove = { _, _ in }
        let list = try await holdBelow(model, closableGroups)
        defer { list.close() }
        try await list.waitForDelayedWork("the drag is told that it is taken") { model.toldDrags.last?.targetAcceptsHeldItem == true }
        list.drop(CGPoint(x: 40, y: 238))
        model.groups[2].items.insert(Item(id: 999_999), at: 0)
        list.state.updateItems(GroupItems(model.groups[2].items), for: 2)
        list.turn()
        list.waitUntilStill()
        let last = model.toldDrags.suffix(2)
        #expect(model.moves.isEmpty && last.map(\.event) == [.targetChanged, .droppedWithoutMove] && last.first?.targetAcceptsHeldItem == false, "\(model.toldDrags)")
    }

    /// The move of the later turn is another one than at the release, so the app's rule is asked about that one too.
    @Test(arguments: [true, false]) func aMoveThatChangedAfterTheReleaseIsAskedAboutToo(isStillAllowed: Bool) async throws {
        let (model, closableGroups) = Self.below()
        var asked: [Move] = []
        // At the release the item is the third of its group.
        closableGroups.allowsMove = { _, move in asked.append(move); return isStillAllowed || move.source.indexInGroup == 2 }
        model.onMove = { _, _ in }
        let list = try await holdBelow(model, closableGroups)
        defer { list.close() }
        list.drop(CGPoint(x: 40, y: 238))
        model.groups[2].items.insert(Item(id: 999_999), at: 0)
        list.state.updateItems(GroupItems(model.groups[2].items), for: 2)
        list.turn()
        list.waitUntilStill()
        #expect(asked.last?.source.indexInGroup == 3)
        #expect(model.moves.count == (isStillAllowed ? 1 : 0) && list.state.heldItemID == nil)
    }

    enum EventAfterRelease: CaseIterable { case endWithoutRelease, cancel, newPress, listRemoved }

    @Test(arguments: EventAfterRelease.allCases) func whatComesRightAfterTheReleaseCarriesItOutOnce(next: EventAfterRelease) async throws {
        let (model, closableGroups) = Self.below()
        closableGroups.isToldOfDrags = true
        let list = try await holdBelow(model, closableGroups)
        defer { list.close() }
        let held = drawnSnapshot(list)
        list.drop(CGPoint(x: 40, y: 238))
        // A look at the place, as a timer or a list that scrolls would.
        list.state.findPlace()
        #expect(model.moves.isEmpty && drawnSnapshot(list) == held, "nothing is done yet")
        let move = MoveEnd(itemID: 200_002, groupID: 2, nextItemID: 200_000)
        switch next {
        case .endWithoutRelease: list.state.dragEnded(pressNumber: list.state.pressNumber)
        case .cancel: list.state.cancel()
        case .newPress: list.hold(from: CGPoint(x: 40, y: 100), at: CGPoint(x: 40, y: 140))
        case .listRemoved:
            list.view.window?.contentView = nil
            try await sleepUntil("the move", interval: .milliseconds(5), snapshot: { model.moves.count }, condition: { !model.moves.isEmpty })
        }
        #expect(model.moves == [move] && list.state.groupsOpenedByDrag.isEmpty && !list.state.headings.status(of: 1).isOpenedByDrag)
        if next != .listRemoved { cancelDrag(in: list) }
        #expect(model.moves == [move])
        // With a new press the end of the last drag comes first, then the begin of the next one.
        #expect(model.toldBeginsAndEnds == (next == .newPress ? [.began, .dropped, .began, .cancelled] : [.began, .dropped]))
    }

    @Test func whileACancelIsLeftNothingOfTheDragChanges() async throws {
        let (model, closableGroups) = Self.below()
        let list = try await holdBelow(model, closableGroups)
        defer { list.close() }
        let held = drawnSnapshot(list)
        list.state.cancel()
        // The button is still down.
        list.hold(from: CGPoint(x: 40, y: 328), at: CGPoint(x: 40, y: 100))
        list.drop(CGPoint(x: 40, y: 100))
        #expect(model.moves.isEmpty && drawnSnapshot(list) == held)
        list.waitUntilStill()
        #expect(model.moves.isEmpty && list.state.heldItemID == nil && list.state.groupsOpenedByDrag.isEmpty)
    }

    /// SwiftUI may end a drag while it is about to draw, as `.disabled` does from `onChange`. The run loop does not run
    /// what is added then before it has slept, so the close is queued as well.
    @Test func aDragThatEndsWhileTheRunLoopIsAboutToDrawClosesWithoutWaitingForAnEvent() async throws {
        let (model, closableGroups) = Self.below()
        let list = try await holdBelow(model, closableGroups)
        defer { list.close() }
        var opened: Int?
        let ends = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 1_999_999) { _, _ in
            MainActor.assumeIsolated {
                list.state.cancel()
                // Behind what the cancel has queued, and ahead of the next time the run loop goes to sleep.
                DispatchQueue.main.async { opened = list.state.groupsOpenedByDrag.count }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), ends, .commonModes)
        CFRunLoopWakeUp(CFRunLoopGetMain())
        try await sleepUntil("the drag has ended", interval: .milliseconds(5), snapshot: { opened }, condition: { opened != nil })
        #expect(opened == 0)
    }

    // MARK: What it costs

    @Test func aClosedGroupBuildsNoRow() async throws {
        let model = Self.model(10_000), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        #expect(!model.evaluatedItemIDs.contains { $0 / 100_000 == 1 })
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        let rows = Set(model.evaluatedItemIDs.filter { $0 / 100_000 == 1 })
        #expect(!rows.isEmpty && rows.count < 30, "\(rows.count) rows were built")
        cancelDrag(in: list)
    }

    /// Only the heading and the rows of the group that opens are evaluated: not the others, which stay in view.
    @Test func openingEvaluatesOneGroupOnly() async throws {
        let model = Self.model(2), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        model.evaluatedItemIDs = []
        let headings = closableGroups.headingEvaluationCounts
        try await waitUntilOpen(1, in: list, closableGroups)
        #expect(!model.evaluatedItemIDs.isEmpty && model.evaluatedItemIDs.allSatisfy { $0 / 100_000 == 1 }, "\(model.evaluatedItemIDs)")
        for group in [0, 2, 3] { #expect(closableGroups.headingEvaluationCounts[group] == headings[group], "heading \(group)") }
        cancelDrag(in: list)
    }

    // MARK: The pulse

    @Test func thePulseGoesAroundTheHeading() async throws {
        for isOn in [true, false] {
            let model = Self.model(), closableGroups = Self.makeClosableGroups()
            closableGroups.opensGroupAfter = nil
            let list = makeList(model, closableGroups, showsDropPulse: isOn)
            defer { list.close() }
            let point = try middle(of: 1, in: list)
            hold(point, in: list)
            drop(point, in: list)
            let stage = try #require(list.state.overlay)
            if isOn {
                try await list.waitForDelayedWork("the pulse is there") { !stage.startedPulses.isEmpty }
                #expect(stage.startedPulses.last?.row == heading(1, in: list), "\(String(describing: stage.startedPulses.last?.row))")
            } else {
                try await list.runDelayedWork()
                #expect(stage.startedPulses.isEmpty && !model.moves.isEmpty)
            }
        }
    }

    /// Between the rows of an opened group the item is out of sight when that closes: the pulse goes around its
    /// heading, which is seen.
    @Test func thePulseGoesAroundTheHeadingOfAGroupThatClosesOnTheItem() async throws {
        let model = Self.model(), closableGroups = Self.makeClosableGroups()
        closableGroups.opensGroupAfter = .milliseconds(30)
        let list = makeList(model, closableGroups, showsDropPulse: true)
        defer { list.close() }
        hold(try middle(of: 1, in: list), in: list)
        try await waitUntilOpen(1, in: list, closableGroups)
        hold(CGPoint(x: 40, y: 275), in: list)
        drop(CGPoint(x: 40, y: 275), in: list)
        let stage = try #require(list.state.overlay)
        try await list.waitForDelayedWork("the pulse is there") { !stage.startedPulses.isEmpty }
        let frame = try #require(heading(1, in: list))
        #expect(stage.startedPulses.last?.row == frame && stage.startedPulses.count == 1 && frame.minY >= 0 && frame.maxY <= 400, "\(stage.startedPulses), heading \(frame)")
    }
}
