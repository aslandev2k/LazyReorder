import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Rows that go from group to group, and from list to list, with what the app said of each group.
extension HiddenWindowListsTests {
    @Observable final class TwoNoteLists {
        var firstGroup: [Item]
        var secondGroup: [Item]
        /// Read by the closure that makes a row, and by nothing else.
        var selection: Int?
        /// What each row was given last, and how often one was made.
        @ObservationIgnored var givenContent: [Int: String] = [:]
        @ObservationIgnored var madeRowItemIDs: [Int] = []
        /// How often a row began with a state of its own, and what each has.
        @ObservationIgnored var issuedIdentityCount = 0
        @ObservationIgnored var stateIdentities: [Int: Int] = [:]
        @ObservationIgnored var setItem: ((Item) -> Void)?
        init(_ firstIDs: [Int], _ secondIDs: [Int]) { (self.firstGroup, self.secondGroup) = (firstIDs.map { Item(id: $0) }, secondIDs.map { Item(id: $0) }) }
    }

    struct NoteRow: View {
        let item: Item
        let isSelected: Bool
        let notes: TwoNoteLists
        @State private var stateIdentity = 0

        var body: some View {
            let _ = notes.stateIdentities[item.id] = stateIdentity
            HStack {
                if item.hasField { TextField("", text: .constant("text")).frame(width: 60) }
                Spacer()
            }
            .frame(height: item.height).background(.white)
            .onAppear { if stateIdentity == 0 { notes.issuedIdentityCount += 1; stateIdentity = notes.issuedIdentityCount } }
        }
    }

    /// Two groups in one list, or in one list each. The second one is given a list of bindings.
    private struct Groups: View {
        let notes: TwoNoteLists
        let state: DragState<Int, Int>
        let isOneList: Bool
        /// The control: the same lists without the library.
        var isWithoutLibrary = false

        var body: some View {
            if isWithoutLibrary {
                let firstRows = ForEach(notes.firstGroup) { Self.row($0, notes) }, secondRows = ForEach(notes.secondGroup) { Self.row($0, notes) }
                if isOneList { ScrollView { LazyVStack(spacing: 0) { firstRows; secondRows } } } else {
                    HStack(spacing: 20) { ScrollView { LazyVStack(spacing: 0) { firstRows } }.frame(width: 240); ScrollView { LazyVStack(spacing: 0) { secondRows } } }
                }
            } else { groups }
        }

        @ViewBuilder private var groups: some View {
            @Bindable var notes = notes
            let firstRows = LazyReorderForEach(notes.firstGroup, in: 0) { [notes] item in Self.row(item, notes) }
            let secondRows = LazyReorderForEach($notes.secondGroup.filter { _ in true }, in: 1) { [notes] $item in
                if item.id == 5 { notes.setItem = { item = $0 } }
                return Self.row(item, notes)
            }
            Group {
                if isOneList { ScrollView { LazyVStack(spacing: 0) { firstRows; secondRows } } } else {
                    HStack(spacing: 20) { ScrollView { LazyVStack(spacing: 0) { firstRows } }.frame(width: 240); ScrollView { LazyVStack(spacing: 0) { secondRows } } }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
        }

        private static func row(_ item: Item, _ notes: TwoNoteLists) -> NoteRow {
            notes.givenContent[item.id] = "height \(Int(item.height))"
            notes.madeRowItemIDs.append(item.id)
            return NoteRow(item: item, isSelected: notes.selection == item.id, notes: notes)
        }
    }

    private func makeNoteLists(_ notes: TwoNoteLists, isOneList: Bool = true, isWithoutLibrary: Bool = false) -> HiddenWindowLists {
        let state = DragState<Int, Int>()
        return HiddenWindowLists(ListModel([]), state, .init(), AnyView(Groups(notes: notes, state: state, isOneList: isOneList, isWithoutLibrary: isWithoutLibrary)))
    }

    /// The moved row is made by the closure of its new group. What it reads has changed before the group is evaluated,
    /// and with a list of bindings its place in the app's data is gone.
    @Test(arguments: [[2, 3, 5], [2], [5]]) func aMovedRowOfAListOfBindingsOutlivesItsPlace(gone: [Int]) {
        let notes = TwoNoteLists([5, 1], [2, 3]), list = makeNoteLists(notes)
        defer { list.close() }
        notes.secondGroup.append(notes.firstGroup.removeFirst())
        list.waitUntilStill()
        #expect(list.state.rowRecords[5]?.row?.group == 1 && list.state.rowRecords[5]?.row?.frame.minY == 120 && notes.givenContent[5] == "height 40")
        // Later changes are seen: of the item, of what the closure reads, and through the binding.
        notes.secondGroup[2].height = 60
        list.waitUntilStill()
        #expect(list.state.rowRecords[5]?.row?.frame.height == 60)
        notes.setItem?(Item(id: 5, height: 80))
        #expect(notes.secondGroup[2].height == 80)
        list.waitUntilStill()
        #expect(list.state.rowRecords[5]?.row?.frame.height == 80)
        notes.madeRowItemIDs = []
        notes.selection = 5
        notes.secondGroup.removeAll { gone.contains($0.id) }
        list.waitUntilStill()
        #expect((list.state.rowRecords[5] != nil) == !gone.contains(5) && notes.givenContent[5] == "height 80")
        #expect(Set(list.state.rowRecords.keys) == Set((notes.firstGroup + notes.secondGroup).map(\.id)))
    }

    /// Asked for on its own, before anybody told of the change.
    @Test func aRowOfAListOfBindingsIsMadeOfWhatWasThere() throws {
        var items = [Item(id: 1), Item(id: 2), Item(id: 5, height: 50)], given: [CGFloat] = []
        let bound = Binding(get: { items }, set: { items = $0 }).filter { _ in true }
        let record = GroupRecord(GroupItems<Int>.read(from: bound))
        record.showContent = LazyReorderForEach<[Binding<Item>], Int, Color, EmptyView>.makeShowContent(bound, read: record.items) { item in
            given.append(item.wrappedValue.height)
            guard items.count == 3 else { return Color.red }
            item.wrappedValue.height += 1
            given.append(item.wrappedValue.height)
            return Color.red
        }
        let content = RowContent<Color>()
        #expect(record.showContent?(content, 5, 2) == true && content.row() != nil && given == [50, 51] && items[2].height == 51)
        // What was set through it is still there, though nobody evaluated the group.
        #expect(content.row() != nil && given == [50, 51, 51, 52])
        items.removeAll { $0.id == 1 }
        #expect(content.row() != nil && record.showContent?(content, 5, 0) == true && content.row() != nil && given.suffix(2) == [52, 50])
    }

    /// A part of a binding gives its elements late: they are taken while the group is evaluated, not when a row is asked for.
    @Test func aRowOfAPartOfABindingIsMadeOfWhatWasThere() {
        var items = [Item(id: 1), Item(id: 2), Item(id: 5, height: 50), Item(id: 6)], given: [CGFloat] = []
        let bound = Binding(get: { items }, set: { items = $0 }).prefix(3)
        let record = GroupRecord(GroupItems<Int>.read(from: bound))
        record.showContent = LazyReorderForEach<Slice<Binding<[Item]>>, Int, Color, EmptyView>.makeShowContent(bound, read: record.items) { item in
            given.append(item.wrappedValue.height)
            return Color.red
        }
        items = []
        let content = RowContent<Color>()
        #expect(record.showContent?(content, 5, 2) == true && content.row() != nil && given == [50])
    }

    /// The lock of an item is asked for later too, when the app's data may have fewer items.
    @Test(arguments: [true, false]) func theLockOfAListOfBindingsIsAskedOfWhatWasThere(isPart: Bool) {
        var items = [Item(id: 1), Item(id: 2, isLocked: true), Item(id: 5)], asked: [Int] = []
        let all = Binding(get: { items }, set: { items = $0 })
        func canDrag(_ item: Binding<Item>) -> Bool { asked.append(item.wrappedValue.id); return !item.wrappedValue.isLocked }
        let group: GroupItems<Int>
        if isPart { let part = all.prefix(3); group = GroupItems.read(from: part).withCanDrag(canDrag, in: part) } else { let part = all.filter { _ in true }; group = GroupItems.read(from: part).withCanDrag(canDrag, in: part) }
        items = []
        #expect(group.canDrag(0) && !group.canDrag(1) && group.canDrag(2) && asked == [1, 2, 5])
    }

    /// The old row, soon gone, is not made again for the new group. In the same list it is: SwiftUI keeps it there.
    @Test(arguments: [true, false]) func onlyARowOfTheSameListIsGivenItsNewContent(isOneList: Bool) {
        let state = DragState<Int, String>(), here = CGRect(x: 0, y: 0, width: 100, height: 400), there = isOneList ? here : here.offsetBy(dx: 120, dy: 0)
        state.updateGroupOrder(["a", "b"])
        let a = GroupRecord(GroupItems([Item(id: 5)])), b = GroupRecord(GroupItems([Item(id: 1)]))
        var made: [Int] = []
        b.showContent = { _, id, _ in made.append(id); return true }
        func build(_ id: Int, _ group: String, _ items: GroupRecord<Int>, _ y: CGFloat, _ list: CGRect) -> RowRecord<Int, String> {
            let row = RowRecord<Int, String>()
            row.content = RowContent<NoteRow>()
            row.moveToGroup(group, items)
            state.appeared(id, row)
            state.placed(RowFrame(id: id, group: group, frame: CGRect(x: list.minX, y: y, width: 100, height: 40), viewport: list), row)
            return row
        }
        state.updateItems(a, for: "a")
        state.updateItems(b, for: "b")
        let row = build(5, "a", a, 0, here), other = build(1, "b", b, 40, there)
        state.updateRowsThatChangedGroup()
        a.items = GroupItems([Item]())
        b.items = GroupItems([Item(id: 5), Item(id: 1)])
        state.updateItems(a, for: "a")
        state.updateItems(b, for: "b")
        state.updateRowsThatChangedGroup()
        #expect(made == (isOneList ? [5] : []) && row.groupID == (isOneList ? "b" : "a") && other.groupID == "b")
    }

    /// A row that comes back has the frame and the visible part of the time it went. Its list may have moved since, when
    /// one beside it was added: that does not make it a row of another list. Nor does it when the moved row stayed on
    /// screen, and the one of its new group is the one that comes back, above it or below it.
    @Test(arguments: [true, false], [true, false]) func aRowThatComesBackIsNotTakenForOneOfAnotherList(isMovedRow: Bool, isMovedRowBelow: Bool) {
        let state = DragState<Int, String>(), before = CGRect(x: 0, y: 0, width: 100, height: 400), now = before.offsetBy(dx: 120, dy: 0)
        state.updateGroupOrder(["a", "b"])
        let a = GroupRecord(GroupItems([Item(id: 5)])), b = GroupRecord(GroupItems([Item(id: 1)]))
        var made: [Int] = []
        b.showContent = { _, id, _ in made.append(id); return true }
        func frame(_ id: Int, _ list: CGRect) -> RowFrame<Int, String> {
            RowFrame(id: id, group: id == 5 ? "a" : "b", frame: CGRect(x: list.minX, y: id == 5 ? (isMovedRowBelow ? 80 : 0) : 40, width: 100, height: 40), viewport: list)
        }
        func build(_ id: Int, _ group: String, _ items: GroupRecord<Int>) -> RowRecord<Int, String> {
            let row = RowRecord<Int, String>()
            row.content = RowContent<NoteRow>()
            row.moveToGroup(group, items)
            state.appeared(id, row)
            state.placed(frame(id, before), row)
            return row
        }
        state.updateItems(a, for: "a")
        state.updateItems(b, for: "b")
        let five = build(5, "a", a), one = build(1, "b", b)
        state.updateRowsThatChangedGroup()
        let (gone, goneID, stays, staysID) = isMovedRow ? (five, 5, one, 1) : (one, 1, five, 5)
        state.disappeared(goneID, gone)
        state.placed(frame(staysID, now), stays)
        a.items = GroupItems([Item]())
        b.items = GroupItems([Item(id: 5), Item(id: 1)])
        state.updateItems(a, for: "a")
        state.updateItems(b, for: "b")
        state.appeared(goneID, gone)
        #expect(five.groupID == "b" && made == [5] && one.groupID == "b")
    }

    /// The same for the view of an empty group that comes back, in the update in which the group gets the item.
    @Test func anEmptySpaceThatComesBackDoesNotStandForAnotherList() {
        let state = DragState<Int, String>(), before = CGRect(x: 0, y: 0, width: 100, height: 400), now = before.offsetBy(dx: 120, dy: 0)
        state.updateGroupOrder(["a", "b"])
        let a = GroupRecord(GroupItems([Item(id: 5)])), b = GroupRecord(GroupItems([Item]())), emptyGroup = EmptyGroupRecord<Int, String>(), row = RowRecord<Int, String>()
        b.showContent = { _, _, _ in true }
        row.content = RowContent<NoteRow>()
        row.moveToGroup("a", a)
        emptyGroup.groupRecord = b
        state.updateItems(a, for: "a")
        state.updateItems(b, for: "b")
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: "a", frame: CGRect(x: 0, y: 0, width: 100, height: 40), viewport: before), row)
        state.appeared("b", emptyGroup)
        state.placed(EmptyGroupFrame(group: "b", frame: CGRect(x: 0, y: 40, width: 100, height: 32), viewport: before), emptyGroup)
        state.updateRowsThatChangedGroup()
        state.disappeared("b", emptyGroup)
        state.placed(RowFrame(id: 5, group: "a", frame: CGRect(x: 120, y: 0, width: 100, height: 40), viewport: now), row)
        a.items = GroupItems([Item]())
        b.items = GroupItems([Item(id: 5)])
        state.updateItems(a, for: "a")
        state.updateItems(b, for: "b")
        state.appeared("b", emptyGroup)
        #expect(row.groupID == "b")
    }

    // MARK: Focus and state

    /// Within one list SwiftUI keeps the row, with its focus and state. From list to list the other stack builds a
    /// row of its own, with a new state and without the focus, also without the library (macOS 27.3). The docs of
    /// `row:`, the README and 3.5 of STANDARDS.md say so: when this fails, they can change.
    @Test(arguments: [true, false], [false, true]) func focusAndStateStayWhereSwiftUIKeepsTheRow(isOneList: Bool, isWithoutLibrary: Bool) async throws {
        let focusLock = try await KeyboardFocusLock.acquire()
        defer { focusLock.release() }
        let notes = TwoNoteLists([5, 1], [2])
        notes.firstGroup[0].hasField = true
        let list = makeNoteLists(notes, isOneList: isOneList, isWithoutLibrary: isWithoutLibrary)
        defer { list.close() }
        func textFields(in view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(textFields(in:)) }
        func focused() -> NSView? { (list.window.firstResponder as? NSTextView)?.delegate as? NSView }
        let field = try #require(textFields(in: list.view).first), identity = try #require(notes.stateIdentities[5])
        #expect(list.window.makeFirstResponder(field) && focused() === field && identity > 0)
        // 5 at 0, and before 2: at 80 in the same list, at 0 in the other one.
        let end = isOneList ? CGPoint(x: 100, y: 90) : CGPoint(x: 330, y: 10)
        func move() { notes.secondGroup.insert(notes.firstGroup.removeFirst(), at: 0) }
        if isWithoutLibrary { move() } else {
            list.hold(from: CGPoint(x: 100, y: 20), at: end)
            list.state.drop(at: end) { made in
                #expect(made == MoveEnd(itemID: 5, groupID: 1, nextItemID: 2))
                move()
            }
        }
        list.waitUntilStill()
        #expect(isWithoutLibrary || list.state.rowRecords[5]?.row?.group == 1 && list.state.rowRecords[5]?.row?.frame.minX == (isOneList ? 0 : 260))
        // SwiftUI may keep the old row, hidden.
        let seen = textFields(in: list.view).filter { !$0.isHiddenOrHasHiddenAncestor }
        #expect(seen.count == 1 && (seen.first === field) == isOneList)
        #expect((notes.stateIdentities[5] == identity) == isOneList && (focused() === field) == isOneList)
    }

    /// The other half of 3.5: only the field in the row that goes loses it.
    @Test func theFocusInAnotherRowStaysWhenAnItemGoesToAnotherList() async throws {
        let focusLock = try await KeyboardFocusLock.acquire()
        defer { focusLock.release() }
        let notes = TwoNoteLists([5, 1], [2])
        notes.firstGroup[1].hasField = true
        let list = makeNoteLists(notes, isOneList: false)
        defer { list.close() }
        func textFields(in view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(textFields(in:)) }
        func focused() -> NSView? { (list.window.firstResponder as? NSTextView)?.delegate as? NSView }
        let field = try #require(textFields(in: list.view).first)
        #expect(list.window.makeFirstResponder(field) && focused() === field)
        let end = CGPoint(x: 330, y: 10)
        list.hold(from: CGPoint(x: 100, y: 20), at: end)
        list.state.drop(at: end) { made in
            #expect(made == MoveEnd(itemID: 5, groupID: 1, nextItemID: 2))
            notes.secondGroup.insert(notes.firstGroup.removeFirst(), at: 0)
        }
        list.waitUntilStill()
        #expect(notes.firstGroup.map(\.id) == [1] && notes.secondGroup.map(\.id) == [5, 2])
        let seen = textFields(in: list.view).filter { !$0.isHiddenOrHasHiddenAncestor }
        #expect(seen.count == 1 && seen.first === field && focused() === field)
    }

    // MARK: Asked again after a move

    /// Three groups in one list, or in one list each: the item goes from the first to the second and is dragged on.
    @Test(arguments: [true, false]) func anItemThatWasMovedIsAskedAboutAndRefused(isOneList: Bool) {
        let list = makeGroupLists([[5, 1], [2], [3]], isOneList: isOneList)
        defer { list.close() }
        list.dropAnswers.refusing = [2]
        // In one list: 5 and 1, 2, 3 under each other. Else each at the top of its own.
        func place(_ part: Int, _ index: Int) -> CGPoint {
            let above = isOneList ? list.model.groups[..<part].reduce(0) { $0 + $1.items.count } : 0
            return CGPoint(x: isOneList ? 100 : [100, 330, 490][part], y: CGFloat(above + index) * 40 + 10)
        }
        list.hold(from: place(0, 0), at: place(1, 0))
        list.drop(place(1, 0))
        list.waitUntilStill()
        #expect(list.order == [[1], [5, 2], [3]] && list.dropAnswers.asked == ["5 in 1", "5 in 1"])
        // On to the refusing one, then within its new group and back to its first one.
        list.dropAnswers.asked = []
        let from = place(1, 0)
        list.hold(from: from, at: place(2, 0))
        #expect(list.state.heldItemID == 5 && list.state.line == nil && list.state.highlight == nil && list.dropAnswers.asked == ["5 in 2"])
        list.hold(from: from, at: place(1, 1))
        #expect(list.state.line != nil && list.dropAnswers.asked == ["5 in 2"])
        list.drop(place(2, 0))
        #expect(list.model.moves.count == 1 && list.order == [[1], [5, 2], [3]] && list.dropAnswers.asked == ["5 in 2", "5 in 2"])
        list.hold(from: from, at: place(0, 0))
        list.drop(place(0, 0))
        #expect(list.order == [[5, 1], [2], [3]] && list.dropAnswers.asked == ["5 in 2", "5 in 2", "5 in 0", "5 in 0"])
    }

    /// Sections by their place: when two groups are swapped, each comes into the views of the other, with its own
    /// `acceptsDrop`.
    @Test func groupsThatChangePlacesKeepTheirRules() {
        let list = makeGroupLists([[5], [1, 2], []], isOneList: true)
        defer { list.close() }
        list.dropAnswers.refusing = [2]
        // 5, 1 and 2 at 0, 40 and 80, the empty group at 120. Then 5, the empty group at 40, 1 and 2 at 72 and 112.
        for (ys, isSwapped) in [([50.0, 130], false), ([80, 50], true), ([50, 130], false)] {
            if list.model.groups[1].id != (isSwapped ? 2 : 1) { list.model.groups.swapAt(1, 2); list.waitUntilStill() }
            #expect(list.state.groupRecords.allSatisfy { $0.value.groupID == AnyHashable($0.key) && $0.value.items?.acceptsDrop != nil } && list.state.groupRecords.count == 3)
            list.dropAnswers.asked = []
            for (y, isTaken) in zip(ys, [true, false]) {
                list.hold(from: CGPoint(x: 100, y: 20), at: CGPoint(x: 100, y: y))
                #expect(list.state.heldItemID == 5 && (list.state.line != nil) == isTaken && list.state.highlight == nil, "at \(y)")
            }
            #expect(list.dropAnswers.asked == ["5 in 1", "5 in 2"])
            list.drop(CGPoint(x: -1, y: -1))
        }
    }

    private struct GroupLists: View {
        let model: ListModel
        let state: DragState<Int, Int>
        let dropAnswers: HiddenWindowLists.DropAnswers
        let isOneList: Bool

        var body: some View {
            Group {
                if isOneList {
                    ScrollView { LazyVStack(spacing: 0) { ForEach(model.groups.indices, id: \.self) { rows(model.groups[$0]) } } }
                } else {
                    HStack(spacing: 20) {
                        ForEach(model.groups) { group in ScrollView { LazyVStack(spacing: 0) { rows(group) } }.frame(width: group.id == 0 ? 240 : 140) }
                    }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { _ in }, preview: nil, state: state))
        }

        private func rows(_ group: ItemGroup) -> some View {
            LazyReorderForEach(group.items, in: group.id, acceptsDrop: { [dropAnswers] in dropAnswers.asked.append("\($0.id) in \(group.id)"); return !dropAnswers.refusing.contains(group.id) }) { [model] in
                TestRow(item: $0, model: model)
            }
        }
    }

    private func makeGroupLists(_ groups: [[Int]], isOneList: Bool) -> HiddenWindowLists {
        let model = ListModel(groups.enumerated().map { ItemGroup(id: $0, items: $1.map { Item(id: $0) }) }), state = DragState<Int, Int>(), dropAnswers = HiddenWindowLists.DropAnswers()
        return HiddenWindowLists(model, state, dropAnswers, AnyView(GroupLists(model: model, state: state, dropAnswers: dropAnswers, isOneList: isOneList)))
    }
}

// With the other tests of the mouse, which take turns: two windows with a pressed button at once disturb each other.
extension HiddenWindowListTests.DragBetweenListsWithMouseTests {
    /// The example of the README, dragged with the mouse: the field of the item that went has the keyboard again, with
    /// all of its text selected.
    @Test func anAppGivesTheFocusBackInAnotherList() async throws {
        let focusLock = try await KeyboardFocusLock.acquire()
        defer { focusLock.release() }
        let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 500, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: Readme.More.FocusAcross())
        view.sizingOptions = []
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.orderOut(nil) }
        #expect(window.screen == nil)
        func textFields(in view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(textFields(in:)) }
        /// Those that are seen, from the top, each with its place. SwiftUI may keep an old one, hidden.
        func visibleFields() -> [(field: NSTextField, place: CGRect)] {
            textFields(in: view).filter { !$0.isHiddenOrHasHiddenAncestor }.map { ($0, view.convert($0.bounds, from: $0)) }.sorted { $0.place.minY < $1.place.minY }
        }
        func focused() -> NSView? { (window.firstResponder as? NSTextView)?.delegate as? NSView }
        func wait(_ what: Comment, until condition: () -> Bool) async throws {
            try await sleepUntil(what, stillTurns: 5, snapshot: { visibleFields().map(\.place) }, condition: condition, turn: view.layoutSubtreeIfNeeded)
        }
        func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
            )))
            try await wait("the list did not stand still after the event", until: { true })
        }
        // Items 1 and 2 in the left list, none in the right one.
        try await wait("the two fields of the left list are not there", until: { visibleFields().count == 2 && visibleFields().allSatisfy { $0.place.midX < 250 } })
        let old = try #require(visibleFields().first)
        #expect(window.makeFirstResponder(old.field))
        try await wait("the field did not get the focus", until: { focused() === old.field })
        // By the number left of the field, to the right list.
        let grab = CGPoint(x: old.place.minX - 25, y: old.place.midY), end = CGPoint(x: 400, y: 100)
        try await mouse(.leftMouseDown, grab)
        try await mouse(.leftMouseDragged, CGPoint(x: (grab.x + end.x) / 2, y: (grab.y + end.y) / 2))
        try await mouse(.leftMouseDragged, end)
        try await mouse(.leftMouseDragged, end)
        try await mouse(.leftMouseUp, end)
        var new: NSTextField? { visibleFields().first { $0.place.midX > 250 }?.field }
        try await wait("the item did not come to the right list", until: { new != nil })
        try await wait("the field of the item in the right list does not have the keyboard", until: { focused() === new })
        #expect(new !== old.field)
        let editor = try #require(window.firstResponder as? NSTextView)
        #expect(editor.string == "Title" && editor.selectedRange() == NSRange(location: 0, length: 5))
    }
}
