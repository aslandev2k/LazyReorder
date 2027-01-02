import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Whether both lists have one group id, or each its own, and the container is told of the one shown.
private enum GroupIDs: CaseIterable { case oneForBoth, onePerList }

/// An app's model of several lists, one of them shown at a time.
@Observable private final class ChosenList {
    private(set) var chosenList = 0
    /// Of the chosen list, read by the view that has the `LazyReorderForEach`.
    var rows: [Item]
    /// Of a list beside it, which is never replaced.
    var rowsBeside: [Item]
    @ObservationIgnored private let lists: [[Item]]
    @ObservationIgnored private let startRowsBeside: [Item]
    @ObservationIgnored private(set) var moves: [LazyReorderMove<Int, Int>] = []

    init(_ lists: [[Item]], beside: [Item] = []) {
        (self.lists, rows) = (lists, lists[0])
        (rowsBeside, startRowsBeside) = (beside, beside)
    }

    func choose(_ list: Int) { (chosenList, rows, rowsBeside) = (list, lists[list], startRowsBeside) }

    func apply(_ move: LazyReorderMove<Int, Int>, groupID: Int) {
        moves.append(move)
        var groups = [ItemGroup(id: groupID, items: rows), ItemGroup(id: groupBeside, items: rowsBeside)]
        move.apply(to: &groups, items: \.items)
        (rows, rowsBeside) = (groups[0].items, groups[1].items)
    }
}

private let groupBeside = 9
private let rowHeight: CGFloat = 36

private func items(_ ids: Range<Int>) -> [Item] { ids.map { Item(id: $0, height: rowHeight) } }

/// The second item of a list is red, the others are white.
private struct ColorRow: View {
    let item: Item

    var body: some View {
        (item.id % 100 == 1 ? Color(red: 1, green: 0, blue: 0) : Color.white).frame(maxWidth: .infinity).frame(height: item.height)
    }
}

private struct Rows: View {
    let model: ChosenList
    let groupID: Int
    /// A lock that the parent hands in as a value. `nil`: the list gives no `canDrag`.
    var isDraggable: Bool?

    var body: some View {
        LazyVStack(spacing: 0) {
            LazyReorderForEach(model.rows, in: groupID, canDrag: isDraggable.map { isDraggable in { _ in isDraggable } }) { ColorRow(item: $0) }
        }
    }
}

private struct RowsBeside: View {
    let model: ChosenList

    var body: some View {
        LazyVStack(spacing: 0) { LazyReorderForEach(model.rowsBeside, in: groupBeside) { ColorRow(item: $0) } }
    }
}

/// The shown list is replaced through its id. With a list beside it, each is 150 wide.
private struct Page: View {
    let model: ChosenList
    let state: DragState<Int, Int>
    let groupIDs: GroupIDs
    var isFirstListLocked = false
    var hasListBeside = false
    /// The ids the container is told of. `nil`: those of the lists that are shown.
    var givenGroupIDs: [Int]?

    var body: some View {
        let list = model.chosenList, groupID = groupIDs == .onePerList ? list : 0
        HStack(spacing: 0) {
            if hasListBeside { ScrollView { RowsBeside(model: model) }.scrollIndicators(.never) }
            ScrollView { Rows(model: model, groupID: groupID, isDraggable: isFirstListLocked ? list != 0 : nil) }
                .scrollIndicators(.never)
                .id(list)
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: givenGroupIDs ?? (hasListBeside ? [groupBeside, groupID] : [groupID]), showsDropPulse: false,
            move: { model.apply($0, groupID: groupID) }, preview: nil, state: state
        ))
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

private func makeWindow(
    _ model: ChosenList, _ groupIDs: GroupIDs, isFirstListLocked: Bool = false, hasListBeside: Bool = false, givenGroupIDs: [Int]? = nil
) -> HiddenWindowList {
    HiddenWindowList(ListModel([])) { _, state in
        Page(
            model: model, state: state, groupIDs: groupIDs, isFirstListLocked: isFirstListLocked, hasListBeside: hasListBeside,
            givenGroupIDs: givenGroupIDs
        )
    }
}

/// The app is told a while later, or never: that it is not told, this time and half a second more has to show.
private func isToldOfUnknownGroup(_ state: DragState<Int, Int>) async throws -> Bool {
    let end = ContinuousClock.now + DragState<Int, Int>.groupWarningDelay + .milliseconds(500)
    while !state.hasWarnedOfUnknownGroup, .now < end { try await Task.sleep(for: .milliseconds(10)) }
    return state.hasWarnedOfUnknownGroup
}

/// What of a group can come into view.
private enum ViewOfGroup: CaseIterable { case row, emptySpace, heading }

private func letGo(_ list: HiddenWindowList) {
    list.state.cancel()
    list.state.dragEnded(pressNumber: list.state.pressNumber)
    list.waitUntilStill(2)
}

/// Takes each row that is shown to the other end of the list and lets it go with no move. All rows are in view.
/// - Returns: what was wrong.
private func rowsNotPickedUp(_ model: ChosenList, _ list: HiddenWindowList) -> [String] {
    var wrong: [String] = []
    let items = model.rows, end = CGFloat(items.count) * rowHeight
    for (index, item) in items.enumerated() {
        let isToEnd = index < items.count - 1
        list.hold(from: CGPoint(x: 40, y: (CGFloat(index) + 0.5) * rowHeight), at: CGPoint(x: 40, y: isToEnd ? end - 9 : 9))
        list.waitUntilStill(2)
        let held = list.state.heldItemID, lineY = list.state.line?.midY, isDimmed = list.state.rowRecords[item.id]?.isDimmed
        if held != item.id || lineY != (isToEnd ? end : 1) || isDimmed != true {
            wrong.append("\(item.id): holds \(String(describing: held)), line at \(String(describing: lineY)), dimmed \(String(describing: isDimmed))")
        }
        letGo(list)
    }
    return wrong
}

/// Holds the second item at the end of the list, looks at what is drawn, and drops it there.
private func expectTheSecondRowGoesToTheEnd(_ model: ChosenList, _ list: HiddenWindowList, sourceLocation: SourceLocation = #_sourceLocation) {
    let items = model.rows, end = items.count * Int(rowHeight), id = items[1].id, movesBefore = model.moves.count
    let point = CGPoint(x: 40, y: CGFloat(end) - 9)
    list.hold(from: CGPoint(x: 40, y: rowHeight * 1.5), at: point)
    list.waitUntilStill(2)
    let dimmed = list.pixelRows(of: .dimmedRed), line = list.pixelRows(of: .green)
    #expect(dimmed == Int(rowHeight)...(2 * Int(rowHeight) - 1), "the dimmed row of \(id)", sourceLocation: sourceLocation)
    #expect(line == (end - 1)...end, "the line", sourceLocation: sourceLocation)
    list.state.drop(at: point) { model.apply($0, groupID: $0.destination.groupID) }
    list.waitUntilStill()
    var expected = items
    expected.append(expected.remove(at: 1))
    let moved = model.moves.count - movesBefore
    #expect(moved == 1 && model.rows == expected, "the drop of \(id): \(model.rows.map(\.id))", sourceLocation: sourceLocation)
}

/// Three views of one row, or of the space of one empty group, told to the state with no view, in any order.
private final class ViewsOfOneRow {
    let state = DragState<Int, Int>()
    let rows = (0..<3).map { _ in RowRecord<Int, Int>() }
    let spaces = (0..<3).map { _ in EmptyGroupRecord<Int, Int>() }

    func appear(_ view: Int) {
        state.appeared(1, rows[view])
        state.appeared(0, spaces[view])
    }

    func goAway(_ view: Int) {
        state.disappeared(1, rows[view])
        state.disappeared(0, spaces[view])
    }

    /// The view whose row the state knows, and the one whose space it knows. `nil`: none.
    var known: [Int?] { [rows.firstIndex { $0 === state.rowRecords[1] }, spaces.firstIndex { $0 === state.emptyGroups[0] }] }
}

extension HiddenWindowListTests {
    /// A list that is replaced by another one through `.id(...)`, while the view with the `LazyReorderForEach` reads its
    /// items from a model: the view on its way out is evaluated with the new items too, and builds rows of them.
    @Suite struct ReplacedListTests {
        @Test(arguments: GroupIDs.allCases) fileprivate func everyRowIsPickedUpAfterEachReplacement(groupIDs: GroupIDs) {
            let model = ChosenList([items(0..<5), items(100..<103)]), list = makeWindow(model, groupIDs)
            defer { list.close() }
            #expect(rowsNotPickedUp(model, list).isEmpty)
            for chosenList in [1, 0, 1, 0] {
                model.choose(chosenList)
                list.waitUntilStill()
                let wrong = rowsNotPickedUp(model, list)
                #expect(wrong.isEmpty, "list \(chosenList): \(wrong)")
                expectTheSecondRowGoesToTheEnd(model, list)
            }
            // What the app changes in the new list later is taken in: an item more, one less, another order.
            model.rows.insert(Item(id: 50, height: rowHeight), at: 2)
            model.rows.remove(at: 0)
            model.rows.swapAt(0, 3)
            list.waitUntilStill()
            let wrong = rowsNotPickedUp(model, list)
            #expect(wrong.isEmpty, "after the items changed: \(wrong)")
            let built = Set(list.state.rowRecords.keys), shown = Set(model.rows.map(\.id))
            #expect(built == shown)
        }

        /// While the change is animated both views are there, and the one on its way out, which still has what its parent
        /// handed to it, may be the last to tell of the group.
        @Test func theLockOfTheListOnScreenCountsAfterAnAnimatedReplacement() async throws {
            let model = ChosenList([items(0..<5), items(100..<103)]), list = makeWindow(model, .oneForBoth, isFirstListLocked: true)
            defer { list.close() }
            withAnimation(.linear(duration: 0.2)) { model.choose(1) }
            list.waitUntilStill(2)
            model.rows.append(Item(id: 103, height: rowHeight))
            try await list.waitForDelayedWork("the rows of the old list are gone") { Set(list.state.rowRecords.keys) == Set(100...103) }
            let wrong = rowsNotPickedUp(model, list)
            #expect(wrong.isEmpty, "\(wrong)")
        }

        @Test(arguments: GroupIDs.allCases) fileprivate func anEmptyListThatReplacedAnotherTakesAnItem(groupIDs: GroupIDs) {
            let model = ChosenList([items(200..<203), [], []], beside: items(0..<3)), list = makeWindow(model, groupIDs, hasListBeside: true)
            defer { list.close() }
            // From one with items, from one with items again, and from another empty one.
            for chosenList in [1, 0, 2, 1] {
                model.choose(chosenList)
                list.waitUntilStill()
                guard chosenList != 0 else { continue }
                let groupID = groupIDs == .onePerList ? chosenList : 0, point = CGPoint(x: 200, y: 16), movesBefore = model.moves.count
                list.hold(from: CGPoint(x: 40, y: rowHeight / 2), at: point)
                list.waitUntilStill(2)
                let highlight = list.state.highlight
                // An empty list that holds nothing else is painted as far as it is seen.
                #expect(highlight == CGRect(x: 150, y: 0, width: 150, height: HiddenWindowList.size.height), "list \(chosenList)")
                list.state.drop(at: point) { model.apply($0, groupID: groupID) }
                list.waitUntilStill()
                let moved = model.moves.count - movesBefore, ids = model.rows.map(\.id)
                #expect(moved == 1 && ids == [0], "list \(chosenList): \(ids)")
            }
        }

        /// The view on its way out tells of its group once more, after the container was given the new ids.
        @Test(arguments: [false, true]) func aListThatIsReplacedIsNotToldOfAsUnknown(isAnimated: Bool) async throws {
            let model = ChosenList([items(0..<5), items(100..<103)]), list = makeWindow(model, .onePerList)
            defer { list.close() }
            withAnimation(isAnimated ? .linear(duration: 0.2) : nil) { model.choose(1) }
            list.waitUntilStill(2)
            try await list.waitForDelayedWork("the rows of the old list are gone") { Set(list.state.rowRecords.keys) == Set(100...102) }
            let isTold = try await isToldOfUnknownGroup(list.state)
            #expect(!isTold)
            // The same wait shows it for a group that stays on screen.
            let notGiven = makeWindow(model, .onePerList, givenGroupIDs: [])
            defer { notGiven.close() }
            #expect(try await isToldOfUnknownGroup(notGiven.state))
        }

        /// Only the first list is given. The second one is gone again before the app would be told, and comes back later.
        @Test func aGroupThatComesBackAndIsStillNotGivenIsTold() async throws {
            let model = ChosenList([items(0..<5), items(100..<103)]), list = makeWindow(model, .onePerList, givenGroupIDs: [0])
            defer { list.close() }
            model.choose(1)
            list.wait("the second list is shown") { Set(list.state.rowRecords.keys) == Set(100...102) }
            model.choose(0)
            list.wait("the first list is back") { Set(list.state.rowRecords.keys) == Set(0..<5) }
            let isToldWhileGone = try await isToldOfUnknownGroup(list.state)
            #expect(!isToldWhileGone)
            model.choose(1)
            list.waitUntilStill()
            #expect(try await isToldOfUnknownGroup(list.state))
        }

        /// A lazy stack may read a group well before it shows it, and reads it no more when it does.
        @Test(arguments: ViewOfGroup.allCases) fileprivate func aGroupThatWasNotGivenIsToldOnceItIsOnScreen(view: ViewOfGroup) async throws {
            let state = DragState<Int, Int>(), group = GroupRecord<Int>(GroupItems(items(0..<3)))
            state.updateGroupOrder([0])
            state.updateItems(group, for: 1)
            let isToldBeforeItIsShown = try await isToldOfUnknownGroup(state)
            #expect(!isToldBeforeItIsShown)
            let frame = CGRect(x: 0, y: 0, width: 300, height: rowHeight)
            switch view {
            case .row:
                let row = RowRecord<Int, Int>()
                row.moveToGroup(1, group)
                state.appeared(0, row)
                state.placed(RowFrame(id: 0, group: 1, frame: frame, viewport: nil), row)
            case .emptySpace:
                let space = EmptyGroupRecord<Int, Int>()
                space.groupRecord = group
                state.appeared(1, space)
            case .heading:
                // Closed, with no row of it: the group is the one its `LazyReorderForEach` told of.
                let heading = HeadingRecord<Int>()
                heading.groupID = 1
                state.headings.appeared(heading)
            }
            #expect(try await isToldOfUnknownGroup(state))
        }

        /// A list whose items change often asks once. Given in between, the group has the whole time again.
        @Test func oneLookAtATimeIsMadeForAGroup() {
            var state: DragState<Int, Int>? = DragState()
            weak let kept = state
            state?.updateGroupOrder([0])
            for _ in 0..<5 { state?.updateItems(GroupItems(items(0..<3)), for: 1) }
            let first = state?.unknownGroupChecks[1]
            #expect(state?.unknownGroupChecks.count == 1 && first?.isCancelled == false)
            state?.updateGroupOrder([0, 1])
            #expect(state?.unknownGroupChecks.isEmpty == true && first?.isCancelled == true)
            state?.updateGroupOrder([0])
            state?.updateItems(GroupItems(items(0..<3)), for: 1)
            #expect(state?.unknownGroupChecks.count == 1)
            // The one that is still to come does not hold the state.
            state = nil
            #expect(kept == nil)
        }

        /// Whichever goes first, what is left is a view that is still there, and nothing once all are gone.
        @Test(arguments: [
            (appearing: [0, 1], going: [1], left: 0), (appearing: [0, 1], going: [0], left: 1),
            (appearing: [0, 1, 2], going: [2, 1], left: 0), (appearing: [0, 1, 2], going: [1, 2], left: 0),
            // One that appears twice, and one that comes again after another.
            (appearing: [0, 0], going: [0], left: nil), (appearing: [0, 1, 0], going: [0], left: 1), (appearing: [0, 1, 0], going: [0, 1], left: nil),
        ] as [(appearing: [Int], going: [Int], left: Int?)])
        func theViewThatIsStillThereCounts(appearing: [Int], going: [Int], left: Int?) {
            let views = ViewsOfOneRow()
            appearing.forEach(views.appear)
            going.forEach(views.goAway)
            let known = views.known
            #expect(known == [left, left])
            (0..<3).forEach(views.goAway)
            let isNothingLeft = views.state.rowRecords.isEmpty && views.state.emptyGroups.isEmpty
                && views.state.displacedRows.isEmpty && views.state.displacedEmptyGroups.isEmpty
            #expect(isNothingLeft)
        }

        @Test func aViewThatIsNeverToldToBeGoneIsNotKeptAlive() {
            let state = DragState<Int, Int>(), second = RowRecord<Int, Int>()
            var first: RowRecord<Int, Int>? = RowRecord()
            weak let kept = first
            state.appeared(1, first!)
            state.appeared(1, second)
            first = nil
            #expect(kept == nil)
            state.disappeared(1, second)
            #expect(state.rowRecords.isEmpty && state.displacedRows.isEmpty)
        }

        /// The view on its way out told of the group last, and built its row or space before or after the other one.
        @Test(arguments: [false, true], [false, true]) func whatTheViewThatStaysSaidOfItsGroupCounts(isEmptyGroup: Bool, isLeavingViewFirst: Bool) {
            let state = DragState<Int, Int>()
            state.updateGroupOrder([0])
            let staying = GroupRecord<Int>(GroupItems(items(0..<3))), leaving = GroupRecord<Int>(GroupItems(items(0..<3)))
            state.updateItems(staying, for: 0)
            state.updateItems(leaving, for: 0)
            if isEmptyGroup {
                let old = EmptyGroupRecord<Int, Int>(), new = EmptyGroupRecord<Int, Int>()
                (old.groupRecord, new.groupRecord) = (leaving, staying)
                for record in isLeavingViewFirst ? [old, new] : [new, old] { state.appeared(0, record) }
                state.disappeared(0, old)
            } else {
                let old = RowRecord<Int, Int>(), new = RowRecord<Int, Int>()
                (old.groupRecordOfItsView, new.groupRecordOfItsView) = (leaving, staying)
                for record in isLeavingViewFirst ? [old, new] : [new, old] { state.appeared(1, record) }
                state.disappeared(1, old)
            }
            let isThatOfTheViewThatStays = state.groupRecords[0] === staying
            #expect(isThatOfTheViewThatStays)
        }

        @Test(arguments: GroupIDs.allCases) fileprivate func aHeldRowIsLetGoWhenItsListIsReplaced(groupIDs: GroupIDs) {
            let model = ChosenList([items(0..<5), items(100..<103)]), list = makeWindow(model, groupIDs)
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: rowHeight * 1.5), at: CGPoint(x: 40, y: 100))
            list.waitUntilStill(2)
            let lineWhileHeld = list.state.line
            #expect(lineWhileHeld != nil)
            model.choose(1)
            list.wait("the drag is let go") { list.state.heldItemID == nil }
            let isCleared = list.state.line == nil && list.state.highlight == nil && list.state.heldPicture == nil
            let isAnyDimmed = list.state.rowRecords.values.contains { $0.isDimmed == true }, green = list.pixelRows(of: .green)
            #expect(isCleared && !isAnyDimmed && green == nil && model.moves.isEmpty)
        }
    }
}
