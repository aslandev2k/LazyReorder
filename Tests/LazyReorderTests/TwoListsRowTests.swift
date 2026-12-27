import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Rows that go from group to group, and from list to list, with what the app said of each group.
extension ShownBoardTests {
    @Observable final class Notes {
        var a: [Item]
        var b: [Item]
        /// Read by the closure that makes a row, and by nothing else.
        var selection: Int?
        /// What each row was given last, and how often one was made.
        @ObservationIgnored var given: [Int: String] = [:]
        @ObservationIgnored var made: [Int] = []
        /// How often a row began with a state of its own, and what each has.
        @ObservationIgnored var births = 0
        @ObservationIgnored var born: [Int: Int] = [:]
        @ObservationIgnored var setItem: ((Item) -> Void)?
        init(_ a: [Int], _ b: [Int]) { (self.a, self.b) = (a.map { Item(id: $0) }, b.map { Item(id: $0) }) }
    }

    struct NoteRow: View {
        let item: Item
        let isSelected: Bool
        let notes: Notes
        @State private var born = 0

        var body: some View {
            let _ = notes.born[item.id] = born
            HStack {
                if item.hasField { TextField("", text: .constant("text")).frame(width: 60) }
                Spacer()
            }
            .frame(height: item.height).background(.white)
            .onAppear { if born == 0 { notes.births += 1; born = notes.births } }
        }
    }

    /// Two groups in one list, or in one list each. The second one is given a list of bindings.
    private struct Groups: View {
        let notes: Notes
        let state: DragState<Int, Int>
        let isOneList: Bool
        /// The control: the same lists without the library.
        var isPlain = false

        var body: some View {
            if isPlain {
                let a = ForEach(notes.a) { Self.row($0, notes) }, b = ForEach(notes.b) { Self.row($0, notes) }
                if isOneList { ScrollView { LazyVStack(spacing: 0) { a; b } } } else {
                    HStack(spacing: 20) { ScrollView { LazyVStack(spacing: 0) { a } }.frame(width: 240); ScrollView { LazyVStack(spacing: 0) { b } } }
                }
            } else { groups }
        }

        @ViewBuilder private var groups: some View {
            @Bindable var notes = notes
            let a = LazyReorderForEach(notes.a, in: 0) { [notes] item in Self.row(item, notes) }
            let b = LazyReorderForEach($notes.b.filter { _ in true }, in: 1) { [notes] $item in
                if item.id == 5 { notes.setItem = { item = $0 } }
                return Self.row(item, notes)
            }
            Group {
                if isOneList { ScrollView { LazyVStack(spacing: 0) { a; b } } } else {
                    HStack(spacing: 20) { ScrollView { LazyVStack(spacing: 0) { a } }.frame(width: 240); ScrollView { LazyVStack(spacing: 0) { b } } }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0, 1], pulse: false, move: { _ in }, picture: nil, state: state))
        }

        private static func row(_ item: Item, _ notes: Notes) -> NoteRow {
            notes.given[item.id] = "height \(Int(item.height))"
            notes.made.append(item.id)
            return NoteRow(item: item, isSelected: notes.selection == item.id, notes: notes)
        }
    }

    private func show(_ notes: Notes, isOneList: Bool = true, isPlain: Bool = false) -> ShownBoard {
        let state = DragState<Int, Int>()
        return ShownBoard(Model([]), state, .init(), AnyView(Groups(notes: notes, state: state, isOneList: isOneList, isPlain: isPlain)))
    }

    /// The moved row is made by the closure of its new group. What it reads has changed before the group is evaluated,
    /// and with a list of bindings its place in the app's data is gone.
    @Test(arguments: [[2, 3, 5], [2], [5]]) func aMovedRowOfAListOfBindingsOutlivesItsPlace(gone: [Int]) {
        let notes = Notes([5, 1], [2, 3]), list = show(notes)
        defer { list.close() }
        notes.b.append(notes.a.removeFirst())
        list.settle()
        #expect(list.state.links[5]?.row?.group == 1 && list.state.links[5]?.row?.frame.minY == 120 && notes.given[5] == "height 40")
        // Later changes are seen: of the item, of what the closure reads, and through the binding.
        notes.b[2].height = 60
        list.settle()
        #expect(list.state.links[5]?.row?.frame.height == 60)
        notes.setItem?(Item(id: 5, height: 80))
        #expect(notes.b[2].height == 80)
        list.settle()
        #expect(list.state.links[5]?.row?.frame.height == 80)
        notes.made = []
        notes.selection = 5
        notes.b.removeAll { gone.contains($0.id) }
        list.settle()
        #expect((list.state.links[5] != nil) == !gone.contains(5) && notes.given[5] == "height 80")
        #expect(Set(list.state.links.keys) == Set((notes.a + notes.b).map(\.id)))
    }

    /// Asked for on its own, before anybody told of the change.
    @Test func aRowOfAListOfBindingsIsMadeOfWhatWasThere() throws {
        var items = [Item(id: 1), Item(id: 2), Item(id: 5, height: 50)], given: [CGFloat] = []
        let bound = Binding(get: { items }, set: { items = $0 }).filter { _ in true }
        let link = GroupLink(GroupItems<Int>.of(bound))
        link.show = LazyReorderForEach<[Binding<Item>], Int, Color, EmptyView>.show(bound, read: link.items) { item in
            given.append(item.wrappedValue.height)
            guard items.count == 3 else { return Color.red }
            item.wrappedValue.height += 1
            given.append(item.wrappedValue.height)
            return Color.red
        }
        let content = RowContent<Color>()
        #expect(link.show?(content, 5, 2) == true && content.row() != nil && given == [50, 51] && items[2].height == 51)
        // What was set through it is still there, though nobody evaluated the group.
        #expect(content.row() != nil && given == [50, 51, 51, 52])
        items.removeAll { $0.id == 1 }
        #expect(content.row() != nil && link.show?(content, 5, 0) == true && content.row() != nil && given.suffix(2) == [52, 50])
    }

    /// A part of a binding gives its elements late: they are taken while the group is evaluated, not when a row is asked for.
    @Test func aRowOfAPartOfABindingIsMadeOfWhatWasThere() {
        var items = [Item(id: 1), Item(id: 2), Item(id: 5, height: 50), Item(id: 6)], given: [CGFloat] = []
        let bound = Binding(get: { items }, set: { items = $0 }).prefix(3)
        let link = GroupLink(GroupItems<Int>.of(bound))
        link.show = LazyReorderForEach<Slice<Binding<[Item]>>, Int, Color, EmptyView>.show(bound, read: link.items) { item in
            given.append(item.wrappedValue.height)
            return Color.red
        }
        items = []
        let content = RowContent<Color>()
        #expect(link.show?(content, 5, 2) == true && content.row() != nil && given == [50])
    }

    /// The lock of an item is asked for later too, when the app's data may have fewer items.
    @Test(arguments: [true, false]) func theLockOfAListOfBindingsIsAskedOfWhatWasThere(isPart: Bool) {
        var items = [Item(id: 1), Item(id: 2, hasField: true), Item(id: 5)], asked: [Int] = []
        let all = Binding(get: { items }, set: { items = $0 })
        func canDrag(_ item: Binding<Item>) -> Bool { asked.append(item.wrappedValue.id); return !item.wrappedValue.hasField }
        let group: GroupItems<Int>
        if isPart { let part = all.prefix(3); group = GroupItems.of(part).allowing(canDrag, in: part) } else { let part = all.filter { _ in true }; group = GroupItems.of(part).allowing(canDrag, in: part) }
        items = []
        #expect(group.canDrag(0) && !group.canDrag(1) && group.canDrag(2) && asked == [1, 2, 5])
    }

    /// The old row, soon gone, is not made again for the new group. In the same list it is: SwiftUI keeps it there.
    @Test(arguments: [true, false]) func onlyARowOfTheSameListIsGivenItsNewContent(isOneList: Bool) {
        let state = DragState<Int, String>(), here = CGRect(x: 0, y: 0, width: 100, height: 400), there = isOneList ? here : here.offsetBy(dx: 120, dy: 0)
        state.note(order: ["a", "b"])
        let a = GroupLink(GroupItems([Item(id: 5)])), b = GroupLink(GroupItems([Item(id: 1)]))
        var made: [Int] = []
        b.show = { _, id, _ in made.append(id); return true }
        func build(_ id: Int, _ group: String, _ items: GroupLink<Int>, _ y: CGFloat, _ list: CGRect) -> RowLink<Int, String> {
            let row = RowLink<Int, String>()
            row.content = RowContent<NoteRow>()
            row.enter(group, items)
            state.appeared(id, row)
            state.placed(RowFrame(id: id, group: group, frame: CGRect(x: list.minX, y: y, width: 100, height: 40), visible: list), row)
            return row
        }
        state.note(a, for: "a")
        state.note(b, for: "b")
        let row = build(5, "a", a, 0, here), other = build(1, "b", b, 40, there)
        state.follow()
        a.items = GroupItems([Item]())
        b.items = GroupItems([Item(id: 5), Item(id: 1)])
        state.note(a, for: "a")
        state.note(b, for: "b")
        state.follow()
        #expect(made == (isOneList ? [5] : []) && row.group == (isOneList ? "b" : "a") && other.group == "b")
    }

    /// A row that comes back has the frame and the visible part of the time it went. Its list may have moved since, when
    /// one beside it was added: that does not make it a row of another list. Nor does it when the moved row stayed on
    /// screen, and the one of its new group is the one that comes back, above it or below it.
    @Test(arguments: [true, false], [true, false]) func aRowThatComesBackIsNotTakenForOneOfAnotherList(isMovedRow: Bool, isMovedRowBelow: Bool) {
        let state = DragState<Int, String>(), before = CGRect(x: 0, y: 0, width: 100, height: 400), now = before.offsetBy(dx: 120, dy: 0)
        state.note(order: ["a", "b"])
        let a = GroupLink(GroupItems([Item(id: 5)])), b = GroupLink(GroupItems([Item(id: 1)]))
        var made: [Int] = []
        b.show = { _, id, _ in made.append(id); return true }
        func frame(_ id: Int, _ list: CGRect) -> RowFrame<Int, String> {
            RowFrame(id: id, group: id == 5 ? "a" : "b", frame: CGRect(x: list.minX, y: id == 5 ? (isMovedRowBelow ? 80 : 0) : 40, width: 100, height: 40), visible: list)
        }
        func build(_ id: Int, _ group: String, _ items: GroupLink<Int>) -> RowLink<Int, String> {
            let row = RowLink<Int, String>()
            row.content = RowContent<NoteRow>()
            row.enter(group, items)
            state.appeared(id, row)
            state.placed(frame(id, before), row)
            return row
        }
        state.note(a, for: "a")
        state.note(b, for: "b")
        let five = build(5, "a", a), one = build(1, "b", b)
        state.follow()
        let (gone, goneID, stays, staysID) = isMovedRow ? (five, 5, one, 1) : (one, 1, five, 5)
        state.disappeared(goneID, gone)
        state.placed(frame(staysID, now), stays)
        a.items = GroupItems([Item]())
        b.items = GroupItems([Item(id: 5), Item(id: 1)])
        state.note(a, for: "a")
        state.note(b, for: "b")
        state.appeared(goneID, gone)
        #expect(five.group == "b" && made == [5] && one.group == "b")
    }

    /// The same for the space of an empty group that comes back, in the update in which the group gets the item.
    @Test func anEmptySpaceThatComesBackDoesNotStandForAnotherList() {
        let state = DragState<Int, String>(), before = CGRect(x: 0, y: 0, width: 100, height: 400), now = before.offsetBy(dx: 120, dy: 0)
        state.note(order: ["a", "b"])
        let a = GroupLink(GroupItems([Item(id: 5)])), b = GroupLink(GroupItems([Item]())), space = SpaceLink<Int, String>(), row = RowLink<Int, String>()
        b.show = { _, _, _ in true }
        row.content = RowContent<NoteRow>()
        row.enter("a", a)
        space.group = b
        state.note(a, for: "a")
        state.note(b, for: "b")
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: "a", frame: CGRect(x: 0, y: 0, width: 100, height: 40), visible: before), row)
        state.appeared("b", space)
        state.placed(SpaceFrame(group: "b", frame: CGRect(x: 0, y: 40, width: 100, height: 32), visible: before), space)
        state.follow()
        state.disappeared("b", space)
        state.placed(RowFrame(id: 5, group: "a", frame: CGRect(x: 120, y: 0, width: 100, height: 40), visible: now), row)
        a.items = GroupItems([Item]())
        b.items = GroupItems([Item(id: 5)])
        state.note(a, for: "a")
        state.note(b, for: "b")
        state.appeared("b", space)
        #expect(row.group == "b")
    }

    // MARK: Focus and state

    /// Within one list SwiftUI keeps the row, with its focus and state. From list to list the other stack builds a
    /// row of its own, with a new state and without the focus, also without the library (macOS 27.3). The docs of
    /// `row:`, the README and 3.5 of STANDARDS.md say so: when this fails, they can change.
    @Test(arguments: [true, false], [false, true]) func focusAndStateStayWhereSwiftUIKeepsTheRow(isOneList: Bool, isPlain: Bool) async throws {
        let turn = try await FocusTurn.take()
        defer { turn.done() }
        let notes = Notes([5, 1], [2])
        notes.a[0].hasField = true
        let list = show(notes, isOneList: isOneList, isPlain: isPlain)
        defer { list.close() }
        func fields(_ view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields) }
        func focused() -> NSView? { (list.window.firstResponder as? NSTextView)?.delegate as? NSView }
        let field = try #require(fields(list.view).first), born = try #require(notes.born[5])
        #expect(list.window.makeFirstResponder(field) && focused() === field && born > 0)
        // 5 at 0, and before 2: at 80 in the same list, at 0 in the other one.
        let end = isOneList ? CGPoint(x: 100, y: 90) : CGPoint(x: 330, y: 10)
        func move() { notes.b.insert(notes.a.removeFirst(), at: 0) }
        if isPlain { move() } else {
            list.drag(CGPoint(x: 100, y: 20), end)
            list.state.drop(at: end) { made in
                #expect(made == LazyReorderMove(item: 5, group: 1, before: 2))
                move()
            }
        }
        list.settle()
        #expect(isPlain || list.state.links[5]?.row?.group == 1 && list.state.links[5]?.row?.frame.minX == (isOneList ? 0 : 260))
        // SwiftUI may keep the old row, hidden.
        let seen = fields(list.view).filter { !$0.isHiddenOrHasHiddenAncestor }
        #expect(seen.count == 1 && (seen.first === field) == isOneList)
        #expect((notes.born[5] == born) == isOneList && (focused() === field) == isOneList)
    }

    /// The other half of 3.5: only the field in the row that goes loses it.
    @Test func theFocusInAnotherRowStaysWhenAnItemGoesToAnotherList() async throws {
        let turn = try await FocusTurn.take()
        defer { turn.done() }
        let notes = Notes([5, 1], [2])
        notes.a[1].hasField = true
        let list = show(notes, isOneList: false)
        defer { list.close() }
        func fields(_ view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields) }
        func focused() -> NSView? { (list.window.firstResponder as? NSTextView)?.delegate as? NSView }
        let field = try #require(fields(list.view).first)
        #expect(list.window.makeFirstResponder(field) && focused() === field)
        let end = CGPoint(x: 330, y: 10)
        list.drag(CGPoint(x: 100, y: 20), end)
        list.state.drop(at: end) { made in
            #expect(made == LazyReorderMove(item: 5, group: 1, before: 2))
            notes.b.insert(notes.a.removeFirst(), at: 0)
        }
        list.settle()
        #expect(notes.a.map(\.id) == [1] && notes.b.map(\.id) == [5, 2])
        let seen = fields(list.view).filter { !$0.isHiddenOrHasHiddenAncestor }
        #expect(seen.count == 1 && seen.first === field && focused() === field)
    }

    // MARK: Asked again after a move

    /// Three groups in one list, or in one list each: the item goes from the first to the second and is dragged on.
    @Test(arguments: [true, false]) func anItemThatWasMovedIsAskedAboutAndRefused(isOneList: Bool) {
        let list = parts([[5, 1], [2], [3]], isOneList: isOneList)
        defer { list.close() }
        list.rule.refusing = [2]
        // In one list: 5 and 1, 2, 3 under each other. Else each at the top of its own.
        func place(_ part: Int, _ index: Int) -> CGPoint {
            let above = isOneList ? list.model.parts[..<part].reduce(0) { $0 + $1.items.count } : 0
            return CGPoint(x: isOneList ? 100 : [100, 330, 490][part], y: CGFloat(above + index) * 40 + 10)
        }
        list.drag(place(0, 0), place(1, 0))
        list.drop(place(1, 0))
        list.settle()
        #expect(list.order == [[1], [5, 2], [3]] && list.rule.asked == ["5 in 1"])
        // On to the refusing one, then within its new group and back to its first one.
        list.rule.asked = []
        let from = place(1, 0)
        list.drag(from, place(2, 0))
        #expect(list.state.held == 5 && list.state.line == nil && list.state.area == nil && list.rule.asked == ["5 in 2"])
        list.drag(from, place(1, 1))
        #expect(list.state.line != nil && list.rule.asked == ["5 in 2"])
        list.drop(place(2, 0))
        #expect(list.model.moves.count == 1 && list.order == [[1], [5, 2], [3]])
        list.drag(from, place(0, 0))
        list.drop(place(0, 0))
        #expect(list.order == [[5, 1], [2], [3]] && list.rule.asked == ["5 in 2", "5 in 0"])
    }

    /// Sections by their place: when two groups are swapped, each comes into the views of the other, with its own rule.
    @Test func groupsThatChangePlacesKeepTheirRules() {
        let list = parts([[5], [1, 2], []], isOneList: true)
        defer { list.close() }
        list.rule.refusing = [2]
        // 5, 1 and 2 at 0, 40 and 80, the empty group at 120. Then 5, the empty group at 40, 1 and 2 at 72 and 112.
        for (ys, isSwapped) in [([50.0, 130], false), ([80, 50], true), ([50, 130], false)] {
            if list.model.parts[1].id != (isSwapped ? 2 : 1) { list.model.parts.swapAt(1, 2); list.settle() }
            #expect(list.state.groups.allSatisfy { $0.value.group == AnyHashable($0.key) && $0.value.items?.canTake != nil } && list.state.groups.count == 3)
            list.rule.asked = []
            for (y, isTaken) in zip(ys, [true, false]) {
                list.drag(CGPoint(x: 100, y: 20), CGPoint(x: 100, y: y))
                #expect(list.state.held == 5 && (list.state.line != nil) == isTaken && list.state.area == nil, "at \(y)")
            }
            #expect(list.rule.asked == ["5 in 1", "5 in 2"])
            list.drop(CGPoint(x: -1, y: -1))
        }
    }

    private struct Parts: View {
        let model: Model
        let state: DragState<Int, Int>
        let rule: ShownBoard.Rule
        let isOneList: Bool

        var body: some View {
            Group {
                if isOneList {
                    ScrollView { LazyVStack(spacing: 0) { ForEach(model.parts.indices, id: \.self) { rows(model.parts[$0]) } } }
                } else {
                    HStack(spacing: 20) {
                        ForEach(model.parts) { part in ScrollView { LazyVStack(spacing: 0) { rows(part) } }.frame(width: part.id == 0 ? 240 : 140) }
                    }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(groups: model.parts.map(\.id), pulse: false, move: { _ in }, picture: nil, state: state))
        }

        private func rows(_ part: Part) -> some View {
            LazyReorderForEach(part.items, in: part.id, canDrop: { [rule] in rule.asked.append("\($0.id) in \(part.id)"); return !rule.refusing.contains(part.id) }) { [model] in
                TestRow(item: $0, model: model)
            }
        }
    }

    private func parts(_ groups: [[Int]], isOneList: Bool) -> ShownBoard {
        let model = Model(groups.enumerated().map { Part(id: $0, items: $1.map { Item(id: $0) }) }), state = DragState<Int, Int>(), rule = ShownBoard.Rule()
        return ShownBoard(model, state, rule, AnyView(Parts(model: model, state: state, rule: rule, isOneList: isOneList)))
    }
}

// With the other tests of the mouse, which take turns: two windows with a pressed button at once disturb each other.
extension ShownListTests.AcrossWithTheMouseTests {
    /// The example of the README, dragged with the mouse: the field of the item that went has the keyboard again, with
    /// all of its text selected.
    @Test func anAppGivesTheFocusBackInAnotherList() async throws {
        let turn = try await FocusTurn.take()
        defer { turn.done() }
        let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 500, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: Readme.More.FocusAcross())
        view.sizingOptions = []
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.orderOut(nil) }
        #expect(window.screen == nil)
        func fields(_ view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields) }
        /// Those that are seen, from the top, each with its place. SwiftUI may keep an old one, hidden.
        func seen() -> [(field: NSTextField, place: CGRect)] {
            fields(view).filter { !$0.isHiddenOrHasHiddenAncestor }.map { ($0, view.convert($0.bounds, from: $0)) }.sorted { $0.place.minY < $1.place.minY }
        }
        func focused() -> NSView? { (window.firstResponder as? NSTextView)?.delegate as? NSView }
        func wait(_ what: Comment, until isTrue: () -> Bool) async throws {
            try await sleepUntil(what, still: 5, seen: { seen().map(\.place) }, isSo: isTrue, turn: view.layoutSubtreeIfNeeded)
        }
        func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
            )))
            try await wait("the list did not stand still after the event", until: { true })
        }
        // Items 1 and 2 in the left list, none in the right one.
        try await wait("the two fields of the left list are not there", until: { seen().count == 2 && seen().allSatisfy { $0.place.midX < 250 } })
        let old = try #require(seen().first)
        #expect(window.makeFirstResponder(old.field))
        try await wait("the field did not get the focus", until: { focused() === old.field })
        // By the number left of the field, to the right list.
        let grab = CGPoint(x: old.place.minX - 25, y: old.place.midY), end = CGPoint(x: 400, y: 100)
        try await mouse(.leftMouseDown, grab)
        try await mouse(.leftMouseDragged, CGPoint(x: (grab.x + end.x) / 2, y: (grab.y + end.y) / 2))
        try await mouse(.leftMouseDragged, end)
        try await mouse(.leftMouseDragged, end)
        try await mouse(.leftMouseUp, end)
        var new: NSTextField? { seen().first { $0.place.midX > 250 }?.field }
        try await wait("the item did not come to the right list", until: { new != nil })
        try await wait("the field of the item in the right list does not have the keyboard", until: { focused() === new })
        #expect(new !== old.field)
        let editor = try #require(window.firstResponder as? NSTextView)
        #expect(editor.string == "Title" && editor.selectedRange() == NSRange(location: 0, length: 5))
    }
}
