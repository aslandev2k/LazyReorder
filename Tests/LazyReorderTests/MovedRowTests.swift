import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What becomes of a row whose item goes to another group. A lazy stack alone keeps the row and what it showed,
/// and no later change of the item is seen (macOS 27.3).
extension ShownGroupsTests {
    struct Note: Identifiable { let id: Int; var tag = 0 }
    struct Notes: Identifiable { let id: Int; var items: [Note] }

    @Observable final class Board {
        var groups: [Notes]
        /// Read by the closure that makes a row, and by nothing else.
        var selection: Int?
        @ObservationIgnored var moves: [LazyReorderMove<Int, Int>] = []
        /// How often the app was asked for a row, and how often one was evaluated.
        @ObservationIgnored var asked = 0
        @ObservationIgnored var evaluated: [Int] = []
        /// What each row showed when it was last evaluated.
        @ObservationIgnored var shown: [Int: String] = [:]
        /// What each row was given from around its group.
        @ObservationIgnored var limits: [Int: Int?] = [:]
        /// How often a row began with a state of its own.
        @ObservationIgnored var births = 0
        /// What the app changes in the item it moves.
        @ObservationIgnored var tag: Int?
        init(_ groups: [[Int]]) { self.groups = groups.enumerated().map { Notes(id: $0, items: $1.map { Note(id: $0) }) } }
        var order: [[Int]] { groups.map { $0.items.map(\.id) } }

        func apply(_ move: LazyReorderMove<Int, Int>) {
            moves.append(move)
            move.apply(to: &groups, items: \.items)
            guard let tag else { return }
            for group in groups.indices { for item in groups[group].items.indices where groups[group].items[item].id == move.item { groups[group].items[item].tag = tag } }
        }
    }

    /// 40 high and 10 more for each tag. Item 5 has a text field.
    struct NoteRow: View {
        let note: Note
        let group: Int
        let board: Board
        var isSelected = false
        @Environment(\.lineLimit) private var limit
        @State private var born = 0

        var body: some View {
            let _ = board.evaluated.append(note.id)
            let _ = board.shown[note.id] = "group \(group), tag \(note.tag)\(isSelected ? " selected" : ""), born \(born)"
            let _ = board.limits[note.id] = limit
            HStack {
                if note.id == 5 { TextField("", text: .constant("text")).frame(width: 60) }
                Spacer()
            }
            .frame(height: 40 + CGFloat(note.tag) * 10)
            .background(note.id == 5 ? Color(red: 1, green: 0, blue: 0) : .white)
            .onAppear { if born == 0 { board.births += 1; born = board.births } }
        }
    }

    /// As high as the row in it and 5 more.
    struct OtherRow: View {
        let row: NoteRow
        var body: some View { row.padding(.bottom, 5) }
    }

    struct BoardList: View {
        let board: Board
        let state: DragState<Int, Int>
        var heading: CGFloat = 36
        var goal: Goal?
        /// Whether each row has an id of the app's own.
        var hasOwnIDs = false
        /// Tied to `scrollPosition(id:)`.
        var position: Goal?
        /// The control: the same list without the library.
        var isPlain = false
        /// Sections by their place: when groups are swapped, each comes into the views of the other.
        var isByPlace = false
        /// The app gives a binding to its items.
        var isBound = false
        /// The second group has things of its own around its rows.
        var isSet = false
        /// The second group has rows of another type.
        var hasOtherRows = false

        var body: some View {
            ScrollViewReader { reader in
                let list = ScrollView {
                    LazyVStack(spacing: 0) {
                        if isByPlace {
                            ForEach(board.groups.indices, id: \.self) { place in
                                Color.gray.frame(height: heading)
                                if isBound {
                                    LazyReorderForEach(Bindable(board).groups[place].items, in: board.groups[place].id) { $note in row(note, board.groups[place]) }
                                } else {
                                    rows(board.groups[place])
                                }
                            }
                        } else if isBound {
                            ForEach(Bindable(board).groups) { $group in
                                Color.gray.frame(height: heading)
                                if isPlain {
                                    ForEach($group.items) { $note in row(note, group) }
                                } else {
                                    LazyReorderForEach($group.items, in: group.id) { $note in row(note, group) }
                                }
                            }
                        } else {
                            ForEach(board.groups) { group in
                                if heading > 0 { Color.gray.frame(height: heading) }
                                if hasOtherRows, group.id == 1 {
                                    LazyReorderForEach(group.items, in: group.id) { note in OtherRow(row: row(note, group)) }
                                } else if isSet, group.id == 1 {
                                    rows(group).lineLimit(7).padding(.leading, 20)
                                } else {
                                    rows(group)
                                }
                            }
                        }
                    }
                    .scrollTargetLayout()
                }
                Group { if let position { list.scrollPosition(id: Bindable(position).item, anchor: .top) } else { list } }
                    .onChange(of: goal?.item) { if let item = $1 { if hasOwnIDs { reader.scrollTo("own \(item)", anchor: .top) } else { reader.scrollTo(item, anchor: .top) } } }
            }
            .modifier(ReorderContainer<Note, Int, EmptyView>(groups: board.groups.map(\.id), pulse: false, move: board.apply, picture: nil, state: state))
        }

        @ViewBuilder private func rows(_ group: Notes) -> some View {
            if isPlain {
                ForEach(group.items) { row($0, group) }
            } else if hasOwnIDs {
                LazyReorderForEach(group.items, in: group.id) { note in row(note, group).id("own \(note.id)") }
            } else {
                // Not this view: it has the container's state, which an app never does.
                LazyReorderForEach(group.items, in: group.id) { [board] note in Self.row(note, group, board) }
            }
        }

        private func row(_ note: Note, _ group: Notes) -> NoteRow { Self.row(note, group, board) }

        private static func row(_ note: Note, _ group: Notes, _ board: Board) -> NoteRow {
            board.asked += 1
            return NoteRow(note: note, group: group.id, board: board, isSelected: board.selection == note.id)
        }
    }

    private struct ShownBoard {
        let board: Board
        let state = DragState<Int, Int>()
        let window: NSWindow

        init(_ groups: [[Int]], _ make: (Board, DragState<Int, Int>) -> BoardList = { BoardList(board: $0, state: $1) }) {
            board = Board(groups)
            window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: make(board, state))
            host.sizingOptions = []
            window.contentView = host
            // A list without the library tells the state nothing: it has the rows it was asked for to tell.
            turnUntil("the rows are placed", still: 20, seen: { [state] in Seen(state) }, isSo: { [state, board] in !state.links.isEmpty || !state.spaces.isEmpty || board.asked > 0 }) { [window] in
                window.contentView?.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0.003, false)
            }
        }

        func layOut() { window.contentView?.layoutSubtreeIfNeeded() }
        /// One turn of the main thread: what is shown then is the next frame.
        func turn() { layOut(); CFRunLoopRunInMode(.defaultMode, 0, false); layOut() }
        func settle(_ turns: Int = 6) { turnUntil(still: turns, seen: { Seen(state) }) { layOut(); CFRunLoopRunInMode(.defaultMode, 0.003, false) } }
        func close() { window.contentView = nil }
        func y(_ id: Int) -> CGFloat? { state.links[id]?.row?.frame.minY }

        /// Takes an item 10 below its top.
        func drag(_ id: Int, to y: CGFloat) throws {
            let from = try #require(self.y(id)) + 10
            for _ in 0..<2 { state.drag(from: CGPoint(x: 200, y: from), to: CGPoint(x: 200, y: y), takesPicture: true) }
            #expect(state.held == id)
        }
        func drop(_ y: CGFloat) { state.drop(at: CGPoint(x: 200, y: y), move: board.apply) }

        var scroller: NSScrollView? {
            func find(_ view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first }
            return window.contentView.flatMap(find)
        }
        func scroll(to y: CGFloat) {
            guard let scroller else { return }
            scroller.contentView.scroll(to: CGPoint(x: 0, y: y))
            scroller.reflectScrolledClipView(scroller.contentView)
            settle(2)
        }

        var field: NSTextField? {
            func find(_ view: NSView) -> NSTextField? { (view as? NSTextField) ?? view.subviews.lazy.compactMap(find).first }
            return window.contentView.flatMap(find)
        }
        var focused: NSView? { (window.firstResponder as? NSTextView)?.delegate as? NSView }

        /// The rows of pixels of item 5.
        func red() -> ClosedRange<Int>? {
            guard let view = window.contentView, let picture = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 300, pixelsHigh: 400, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ) else { return nil }
            picture.size = CGSize(width: 300, height: 400)
            view.cacheDisplay(in: view.bounds, to: picture)
            let rows = (0..<400).filter { y in
                guard let color = picture.colorAt(x: 290, y: y) else { return false }
                return color.redComponent > 0.7 && color.greenComponent < 0.4 && color.blueComponent < 0.4 && color.alphaComponent > 0.8
            }
            guard let first = rows.first, let last = rows.last, rows.count == last - first + 1 else { return nil }
            return first...last
        }
    }

    // MARK: Content, state and focus

    /// The first picture has what the app made of the item in the move, and every later change is seen: also on the
    /// way through several groups and back, and with a change that comes from the app alone.
    @Test func aMovedRowShowsWhatItsItemIsNow() throws {
        let list = ShownBoard([[5, 1], [2], [], [3]])
        defer { list.close() }
        // 5 at 36, 1 at 76, 2 at 152, the empty group at 228, 3 at 296.
        list.board.tag = 2
        try list.drag(5, to: 160)
        list.drop(160)
        list.turn()
        #expect(list.red() == 112...171 && list.board.shown[5]?.hasPrefix("group 1, tag 2") == true, "\(list.board.shown[5] ?? "-")")
        list.board.groups[1].items[0].tag = 4
        list.turn()
        #expect(list.red() == 112...191)
        list.settle()
        // On into the empty group: 5 leaves 112, so 2 is at 112 and the group at 188.
        list.board.tag = 1
        try list.drag(5, to: try #require(list.state.spaces[2]?.space?.frame.midY))
        list.drop(try #require(list.state.spaces[2]?.space?.frame.midY))
        list.turn()
        #expect(list.board.order == [[1], [2], [5], [3]] && list.red() == 188...237 && list.board.shown[5]?.hasPrefix("group 2, tag 1") == true)
        // The only row of its group.
        list.board.groups[2].items[0].tag = 3
        list.turn()
        #expect(list.red() == 188...257)
        list.settle()
        // Back to where it began, and out again.
        list.board.tag = 0
        try list.drag(5, to: 40)
        list.drop(40)
        list.turn()
        #expect(list.board.order == [[5, 1], [2], [], [3]] && list.red() == 36...75 && list.board.shown[5]?.hasPrefix("group 0, tag 0") == true)
        list.board.groups[0].items[0].tag = 1
        list.turn()
        #expect(list.red() == 36...85)
        list.settle()
        // Moved by the app, as an undo does.
        var groups = list.board.groups
        groups[1].items.append(groups[0].items.removeFirst())
        list.board.groups = groups
        list.turn()
        #expect(list.red() == 152...201 && list.board.shown[5]?.hasPrefix("group 1, tag 1") == true && list.state.links[5]?.row?.group == 1)
        // Its first group goes.
        list.board.groups.removeFirst()
        list.settle()
        list.board.groups[0].items[1].tag = 0
        list.settle()
        #expect(list.red() == 76...115 && list.state.links[5]?.row?.group == 1)
        try list.drag(5, to: 40)
        list.drop(40)
        #expect(list.board.order.first == [5, 2])
    }

    /// Two that change places in one update: each comes into a group where no other row is.
    @Test func twoRowsThatChangeGroupsAtOnceShowTheirOwn() {
        let list = ShownBoard([[5], [2]])
        defer { list.close() }
        list.board.groups = [Notes(id: 0, items: [Note(id: 2, tag: 1)]), Notes(id: 1, items: [Note(id: 5, tag: 3)])]
        list.turn()
        #expect(list.board.shown[2]?.hasPrefix("group 0, tag 1") == true && list.board.shown[5]?.hasPrefix("group 1, tag 3") == true)
        #expect(list.red() == 122...191 && list.state.links[5]?.row?.group == 1 && list.state.links[2]?.row?.group == 0)
    }

    /// With no heading the end of one group and the start of the next are the same place: no frame changes.
    @Test func aRowThatOnlyChangesItsGroupShowsIt() throws {
        let list = ShownBoard([[1, 5], [2]]) { BoardList(board: $0, state: $1, heading: 0) }
        defer { list.close() }
        try list.drag(5, to: 85)
        list.drop(85)
        list.turn()
        #expect(list.board.order == [[1], [5, 2]] && list.red() == 40...79 && list.board.shown[5]?.hasPrefix("group 1") == true, "\(list.board.shown[5] ?? "-")")
        #expect(list.state.links[5]?.row?.group == 1)
    }

    /// Out of sight while its item changes, or goes to another group.
    @Test func aRowThatWasOutOfSightShowsWhatItsItemIsNow() throws {
        let list = ShownBoard([[5, 1], [2], Array(100..<300)])
        defer { list.close() }
        try list.drag(5, to: 160)
        list.drop(160)
        list.settle()
        list.scroll(to: 4_000)
        #expect(list.state.links[5] == nil)
        list.board.groups[1].items[0].tag = 2
        list.settle()
        list.scroll(to: 0)
        list.settle()
        #expect(list.red() == 112...171)
        list.scroll(to: 4_000)
        var groups = list.board.groups
        groups[0].items.insert(groups[1].items.removeFirst(), at: 0)
        groups[0].items[0].tag = 1
        list.board.groups = groups
        list.settle()
        list.scroll(to: 0)
        list.settle()
        #expect(list.red() == 36...85 && list.state.links[5]?.row?.group == 0 && list.board.shown[5]?.hasPrefix("group 0, tag 1") == true)
    }

    @Test func focusAndStateStayInARowThatGoesToAnotherGroup() async throws {
        let turn = try await FocusTurn.take()
        defer { turn.done() }
        let list = ShownBoard([[5, 1], [2], [], [3]])
        defer { list.close() }
        let field = try #require(list.field)
        #expect(list.window.makeFirstResponder(field) && list.focused === field)
        let born = try #require(list.board.shown[5]?.split(separator: ",").last)
        for y in [160.0, 235, 40] {
            try list.drag(5, to: y)
            list.drop(y)
            list.settle()
            #expect(list.focused === field && list.field === field, "to \(y)")
            #expect(list.board.shown[5]?.split(separator: ",").last == born, "to \(y): \(list.board.shown[5] ?? "-")")
        }
        #expect(list.board.moves.map(\.group) == [1, 2, 0])
    }

    // MARK: Groups that change places

    /// Sections by their place, two groups of different lengths: each comes into the views of the other. A row that
    /// was moved before and one that never was both show their own item, then and later.
    @Test(arguments: [false, true]) func rowsOfGroupsThatChangePlacesShowTheirOwn(isBound: Bool) throws {
        let list = ShownBoard([[5], [1, 2, 3], [4]]) { BoardList(board: $0, state: $1, isByPlace: true, isBound: isBound) }
        defer { list.close() }
        // 5 between 2 and 3: they stand at 112, 152 and 192, and the pointer is over the upper half of 3.
        try list.drag(5, to: 200)
        list.drop(200)
        list.settle()
        #expect(list.board.order == [[], [1, 2, 5, 3], [4]])
        func check(_ tags: [Int: Int], _ comment: String) {
            for group in list.board.groups { for note in group.items {
                #expect(list.board.shown[note.id]?.hasPrefix("group \(group.id), tag \(tags[note.id] ?? 0),") == true, "\(comment): \(note.id) shows \(list.board.shown[note.id] ?? "-")")
                #expect(list.state.links[note.id]?.row?.group == group.id, "\(comment): \(note.id)")
            } }
        }
        check([:], "moved")
        list.board.groups.swapAt(1, 2)
        list.settle()
        check([:], "swapped")
        for (number, id) in [5, 3, 4].enumerated() {
            for group in list.board.groups.indices {
                if let item = list.board.groups[group].items.firstIndex(where: { $0.id == id }) { list.board.groups[group].items[item].tag = 1 }
            }
            list.settle()
            check(Dictionary(uniqueKeysWithValues: [5, 3, 4].prefix(number + 1).map { ($0, 1) }), "changed \(id)")
        }
        // Both can still be dragged, and are told in the group they are in.
        try list.drag(3, to: 40)
        list.drop(40)
        #expect(list.board.order == [[3], [4], [1, 2, 5]] && list.board.moves.last?.item == 3)
    }

    /// Where the row was is past the end now, or another item is there. The binding is read as it is then.
    @Test func aGroupThatGetsShorterIsNotReadPastItsEnd() throws {
        let list = ShownBoard([[5], [1, 2, 3], [4]]) { BoardList(board: $0, state: $1, isByPlace: true, isBound: true) }
        defer { list.close() }
        try list.drag(5, to: 230)
        list.drop(230)
        list.settle()
        #expect(list.board.order == [[], [1, 2, 3, 5], [4]])
        list.board.groups[1].items.removeFirst(2)
        list.settle()
        #expect(list.board.shown[5]?.hasPrefix("group 1, tag 0") == true && list.state.links[5]?.row?.frame.minY == 144)
        list.board.selection = 5
        list.board.groups[1].items = [Note(id: 5, tag: 2)]
        list.settle()
        #expect(list.board.shown[5]?.hasPrefix("group 1, tag 2 selected") == true && list.red() == 104...163)
        list.board.selection = nil
        list.board.groups[1].items = []
        list.settle()
        #expect(list.red() == nil && list.state.links[5] == nil && list.state.spaces[1] != nil)
    }

    /// SwiftUI may evaluate the row before anybody told it of its new place.
    @Test func aRowFindsItsItemInABindingThatHasChanged() throws {
        var notes = [Note(id: 1), Note(id: 2), Note(id: 5, tag: 1)]
        let show = LazyReorderForEach<Binding<[Note]>, Int, NoteRow, EmptyView>.show(Binding(get: { notes }, set: { notes = $0 })) { [board = Board([])] note in
            NoteRow(note: note.wrappedValue, group: 1, board: board)
        }
        let content = RowContent<NoteRow>()
        #expect(show(content, 5, 2) && content.row()?.note.tag == 1)
        notes = [Note(id: 5, tag: 2)]
        #expect(content.row()?.note.tag == 2)
        notes = [Note(id: 5, tag: 3), Note(id: 1), Note(id: 2)]
        #expect(content.row()?.note.tag == 3)
        // Gone: it stays as it was, never another item's.
        notes = [Note(id: 1), Note(id: 2), Note(id: 3)]
        #expect(content.row()?.note.tag == 3)
        notes = []
        #expect(content.row()?.note.tag == 3)
        #expect(!show(RowContent<OtherRow>(), 5, 0))
    }

    /// The last section goes, with a row in it that came from another one: nothing asks for its items after that.
    /// With a binding to the items of a section by its place SwiftUI alone reads past the end, so that is not here.
    @Test(arguments: [(true, false, true), (false, false, true), (false, true, false)])
    func aSectionWithAMovedRowIsDeleted(isPlain: Bool, isByPlace: Bool, isBound: Bool) {
        let list = ShownBoard([[5], [1], [2, 3]]) { BoardList(board: $0, state: $1, isPlain: isPlain, isByPlace: isByPlace, isBound: isBound) }
        defer { list.close() }
        var groups = list.board.groups
        groups[2].items.append(groups[0].items.removeFirst())
        list.board.groups = groups
        list.settle()
        #expect(isPlain || list.state.links[5]?.row?.group == 2)
        list.board.groups.removeLast()
        list.settle()
        #expect(list.red() == nil && list.board.order == [[], [1]])
    }

    /// The same view tells of another group now, and the group it told of before is out of sight, so nobody tells of that.
    @Test func aViewThatTellsOfAnotherGroupIsNotTakenForTheOldOne() {
        let state = DragState<Int, String>()
        state.note(order: ["a", "b", "c"])
        let a = GroupLink(GroupItems([Note(id: 5)])), view = GroupLink(GroupItems([Note(id: 1)]))
        state.note(a, for: "a")
        state.note(view, for: "b")
        let row = RowLink<Int, String>()
        row.enter("a", a)
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: "a", frame: CGRect(x: 0, y: 0, width: 100, height: 40), visible: nil), row)
        view.items = GroupItems([Note(id: 5)])
        state.note(view, for: "c")
        a.items = GroupItems([Note]())
        state.note(a, for: "a")
        state.follow()
        #expect(state.groups["b"] == nil && row.row?.group == "c")
    }

    /// Nobody tells of a group that is out of view, so what it told last may still have an item that has left it.
    /// 40 of them here: chance does not find the right one.
    @Test func aGroupThatWasJustToldOfComesBeforeOthers() {
        let state = DragState<Int, Int>()
        state.note(order: Array(0..<42))
        for old in 2..<42 { state.note(GroupItems([Note(id: 5)]), for: old) }
        let b = GroupLink(GroupItems([Note(id: 5)])), c = GroupLink(GroupItems([Note(id: 1)]))
        state.note(b, for: 0)
        state.note(c, for: 1)
        let row = RowLink<Int, Int>()
        row.enter(0, b)
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: 0, frame: CGRect(x: 0, y: 0, width: 100, height: 40), visible: nil), row)
        state.follow()
        #expect(row.row?.group == 0)
        b.items = GroupItems([Note]())
        c.items = GroupItems([Note(id: 1), Note(id: 5)])
        state.note(b, for: 0)
        state.note(c, for: 1)
        state.follow()
        #expect(row.row?.group == 1 && row.items === c)
    }

    /// Two sections by their place were swapped: the view that a kept row knows tells of the other group by now.
    @Test func aRowThatComesBackDoesNotTellOfAnotherGroupsItems() {
        let state = DragState<Int, String>()
        state.note(order: ["b", "c"])
        let first = GroupLink(GroupItems([Note(id: 5)])), second = GroupLink(GroupItems([Note(id: 1)]))
        state.note(first, for: "b")
        state.note(second, for: "c")
        let row = RowLink<Int, String>()
        row.enter("b", first)
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: "b", frame: CGRect(x: 0, y: 0, width: 100, height: 40), visible: nil), row)
        state.disappeared(5, row)
        first.items = GroupItems([Note(id: 1)])
        state.note(first, for: "c")
        #expect(state.groups["b"] == nil)
        state.appeared(5, row)
        #expect(state.groups["b"] == nil && state.groups["c"] === first)
        // Told of now, the row is found in it.
        second.items = GroupItems([Note(id: 5)])
        state.note(second, for: "b")
        state.follow()
        #expect(row.row?.group == "b" && row.items === second)
    }

    /// First it is added to the new group, and taken out of the old one in a later update.
    @Test func anItemThatIsInBothGroupsForAWhileIsInTheNewOneThen() throws {
        let list = ShownBoard([[5, 1], [2]])
        defer { list.close() }
        list.board.groups[1].items.insert(Note(id: 5), at: 0)
        list.settle()
        list.board.groups[0].items.removeFirst()
        list.settle()
        #expect(list.state.links[5]?.row?.group == 1 && list.board.shown[5]?.hasPrefix("group 1") == true, "\(list.board.shown[5] ?? "-")")
        list.board.groups[1].items[0].tag = 2
        list.settle()
        #expect(list.red() == 112...171)
        try list.drag(5, to: 40)
        list.drop(40)
        #expect(list.board.order == [[5, 1], [2]])
    }

    /// The app changes nothing of the items, only something its closure reads: a selection, for example.
    @Test func whatTheAppsClosureReadsIsFollowed() throws {
        let list = ShownBoard([[5, 1], [2, 3], [4]])
        defer { list.close() }
        try list.drag(5, to: 160)
        list.drop(160)
        list.settle()
        #expect(list.board.order == [[1], [5, 2, 3], [4]])
        for (now, last) in [(5, nil), (2, 5), (5, 2), (nil, 5)] as [(Int?, Int?)] {
            list.board.evaluated = []
            list.board.selection = now
            list.settle()
            for id in 1...5 { #expect(list.board.shown[id]?.contains("selected") == (id == now), "\(id) with \(String(describing: now))") }
            #expect(Set(list.board.evaluated) == Set([now, last].compactMap { $0 }) && list.board.evaluated.count <= 2, "\(list.board.evaluated)")
        }
        // Still so when its item has changed since, and after another move.
        list.board.groups[1].items[0].tag = 1
        list.settle()
        try list.drag(5, to: 40)
        list.drop(40)
        list.settle()
        list.board.selection = 5
        list.settle()
        #expect(list.board.shown[5]?.hasPrefix("group 0, tag 1 selected") == true, "\(list.board.shown[5] ?? "-")")
    }

    /// Nothing of a list that was closed is kept, also not by a row that was moved.
    @Test func aClosedListIsNotKept() async throws {
        weak var state: DragState<Int, Int>?
        weak var board: Board?
        try autoreleasepool {
            let list = ShownBoard([[5, 1], [2], []])
            (state, board) = (list.state, list.board)
            try list.drag(5, to: 160)
            list.drop(160)
            list.settle()
            #expect(list.board.order == [[1], [5, 2], []] && state != nil && board != nil)
            list.close()
        }
        func isLetGo() -> Bool { state == nil && board == nil }
        try await sleepUntil("the closed list and its board are let go", every: .milliseconds(5), seen: isLetGo, isSo: isLetGo)
        #expect(state == nil && board == nil)
    }

    // MARK: What a group puts around its rows

    /// A line limit and a space at the left, around the second group only. A lazy stack leaves a row that it keeps in
    /// those of its old group, with and without the library. The docs of `row:` say so: when this fails, they can change.
    @Test(arguments: [true, false]) func aMovedRowKeepsWhatWasAroundIt(isPlain: Bool) {
        let list = ShownBoard([[5, 1], [2, 3]]) { BoardList(board: $0, state: $1, isPlain: isPlain, isSet: true) }
        defer { list.close() }
        #expect(list.board.limits == [5: nil, 1: nil, 2: 7, 3: 7])
        list.board.groups = [Notes(id: 0, items: [Note(id: 3), Note(id: 1)]), Notes(id: 1, items: [Note(id: 5), Note(id: 2)])]
        list.settle()
        #expect(list.board.limits == [5: nil, 1: nil, 2: 7, 3: 7])
        guard !isPlain else { return }
        #expect(list.state.links.mapValues { $0.row?.frame.minX } == [5: 0, 1: 0, 2: 20, 3: 20])
        #expect(list.board.shown[5]?.hasPrefix("group 1") == true && list.board.shown[3]?.hasPrefix("group 0") == true)
    }

    /// The rows of the second group are of another type. The lazy stack keeps the row, which can show views of its own
    /// type only: the app is told. The item can still be moved, and is right again in a group with rows of its type.
    @Test func aRowInAGroupWithRowsOfAnotherTypeIsToldOf() throws {
        let list = ShownBoard([[5, 1], [2, 3]]) { BoardList(board: $0, state: $1, hasOtherRows: true) }
        defer { list.close() }
        #expect(list.state.links[1]?.row?.frame.height == 40 && list.state.links[2]?.row?.frame.height == 45)
        try list.drag(5, to: 160)
        #expect(!list.state.isToldOfOtherRow)
        list.drop(160)
        list.settle()
        list.board.groups[1].items[0].tag = 1
        list.settle()
        #expect(list.board.order == [[1], [5, 2, 3]] && list.state.isToldOfOtherRow)
        #expect(list.board.shown[5]?.hasPrefix("group 0, tag 0") == true && list.state.links[5]?.row?.group == 1)
        try list.drag(5, to: 40)
        list.drop(40)
        list.settle()
        #expect(list.board.order == [[5, 1], [2, 3]] && list.state.links[5]?.row?.group == 0)
        #expect(list.board.shown[5]?.hasPrefix("group 0, tag 1") == true && list.red() == 36...85)
    }

    // MARK: How much is asked for

    /// Once in its new group, it is evaluated for its own changes only, as any other row is.
    @Test func aMovedRowIsNotEvaluatedForItsNeighbors() throws {
        let list = ShownBoard([[5, 1], [2, 3], [4]])
        defer { list.close() }
        try list.drag(5, to: 160)
        list.drop(160)
        list.settle()
        #expect(list.board.order == [[1], [5, 2, 3], [4]])
        list.board.evaluated = []
        list.board.groups[1].items[1].tag = 1
        list.settle()
        #expect(list.board.evaluated == [2])
        list.board.evaluated = []
        // 3 to before 5: only places change.
        try list.drag(3, to: 115)
        list.drop(115)
        list.settle()
        #expect(list.board.order == [[1], [3, 5, 2], [4]] && list.board.evaluated == [], "\(list.board.evaluated)")
        list.board.groups[1].items[1].tag = 2
        list.settle()
        #expect(list.board.evaluated == [5] && list.red() == 152...211)
    }

    /// Two groups of 5,000, 12 rows in view, and one of their items is deleted. Each row in view tells of the change.
    @Test func aDeletedItemIsLookedForOnce() {
        final class Reads { var count = 0 }
        struct Counted: Identifiable {
            let number: Int
            let reads: Reads
            var id: Int { reads.count += 1; return number }
        }
        let reads = Reads(), state = DragState<Int, String>()
        var a = (0..<5_000).map { Counted(number: $0, reads: reads) }
        let b = GroupLink(GroupItems((5_000..<10_000).map { Counted(number: $0, reads: reads) })), link = GroupLink(GroupItems(a))
        state.note(order: ["a", "b"])
        state.note(link, for: "a")
        state.note(b, for: "b")
        var rows: [Int: RowLink<Int, String>] = [:]
        func show(_ id: Int) {
            let row = rows[id] ?? RowLink()
            rows[id] = row
            row.enter("a", link)
            state.appeared(id, row)
            state.placed(RowFrame(id: id, group: "a", frame: CGRect(x: 0, y: CGFloat(id - 4_000) * 40, width: 100, height: 40), visible: nil), row)
        }
        for id in 4_000..<4_012 { show(id) }
        a.removeAll { $0.number == 4_005 }
        link.items = GroupItems(a)
        state.note(link, for: "a")
        reads.count = 0
        for _ in 0..<12 { state.follow() }
        // The first row in view is found from the start of the group, the others beside it, and the deleted one nowhere.
        #expect(reads.count > 5_000 && reads.count < 15_000, "\(reads.count)")
        // Its row is still there when the other group changes: only that one is looked through.
        state.note(b, for: "b")
        reads.count = 0
        state.follow()
        #expect(reads.count >= 5_000 && reads.count < 5_100, "\(reads.count)")
        // Rows that come back into view are found beside each other.
        for id in 4_006..<4_012 { state.disappeared(id, rows[id]!) }
        reads.count = 0
        for id in 4_006..<4_012 { show(id) }
        #expect(reads.count < 200, "\(reads.count)")
    }

    /// 10,000 items in 20 groups: the app is asked for the rows near the visible area, never for all.
    @Test func theAppIsAskedForFewRows() throws {
        let goal = Goal()
        let list = ShownBoard((0..<20).map { group in Array(group * 500 ..< group * 500 + 500) }) { BoardList(board: $0, state: $1, goal: goal) }
        defer { list.close() }
        #expect((9...40).contains(list.board.asked), "\(list.board.asked) at the first show")
        // Into the next group: 490 to 499 at the end of the first one.
        goal.item = 495
        list.settle(20)
        try list.drag(497, to: 250)
        list.settle(2)
        list.board.asked = 0
        list.board.evaluated = []
        list.drop(250)
        list.settle()
        #expect(list.board.moves.first?.group == 1)
        #expect(list.board.asked <= 40, "\(list.board.asked) after a drop")
        // The moved row, and one that comes into view at the edge.
        #expect(list.board.evaluated.count <= 3, "\(list.board.evaluated)")
        list.board.asked = 0
        goal.item = 7_777
        list.settle(20)
        #expect(abs(try #require(list.y(7_777))) < 1)
        #expect(list.board.asked <= 80, "\(list.board.asked) after scrolling to an item")
    }

    // MARK: A group that comes back

    /// Nothing is evaluated then, so its items are known by its rows alone. The drag outlives them.
    @Test(arguments: [[5], [5, 1]]) func anItemOfAGroupThatCameBackIsHeldWhenItsRowsAreGone(items: [Int]) throws {
        let list = ShownBoard([items, [2], Array(100..<300)])
        defer { list.close() }
        let first = list.board.groups[0]
        list.board.groups.removeFirst()
        list.settle()
        list.board.groups.insert(first, at: 0)
        list.settle()
        try list.drag(5, to: 200)
        list.scroll(to: 3_000)
        list.settle()
        #expect(list.state.links[5] == nil && list.state.held == 5)
        list.drop(200)
        #expect(list.board.moves.map(\.item) == [5] && list.board.moves.first?.group == 2 && list.board.order[0] == items.filter { $0 != 5 })
        try checkMovedFar(list)
    }

    /// The old group is far out of sight when the item goes from it.
    @Test func aRowThatWentFarFromItsGroupIsInTheNewOne() throws {
        let list = ShownBoard([[5, 1], [2], Array(100..<300)])
        defer { list.close() }
        try list.drag(5, to: 200)
        list.scroll(to: 3_000)
        list.settle()
        list.drop(200)
        try checkMovedFar(list)
    }

    private func checkMovedFar(_ list: ShownBoard) throws {
        list.settle()
        #expect(list.state.links[5]?.row?.group == 2 && list.board.shown[5]?.hasPrefix("group 2, tag 0") == true, "\(list.board.shown[5] ?? "-")")
        let index = try #require(list.board.groups[2].items.firstIndex { $0.id == 5 })
        list.board.groups[2].items[index].tag = 2
        list.settle()
        #expect(list.board.shown[5]?.hasPrefix("group 2, tag 2") == true && list.state.links[5]?.row?.frame.height == 60)
        // Another one to right before it, and then itself one further.
        let other = list.board.groups[2].items[index + 2].id, place = try #require(list.y(5)) + 10
        try list.drag(other, to: place)
        list.drop(place)
        list.settle()
        #expect(list.board.order[2][index] == other && list.board.order[2][index + 1] == 5 && list.board.moves.last?.before == 5)
        let last = list.board.groups[2].items[index + 2].id, end = try #require(list.y(last)) + 30
        try list.drag(5, to: end)
        list.drop(end)
        #expect(list.board.order[2][index + 2] == 5 && list.board.moves.last?.item == 5)
    }

    // MARK: The app's own ids

    /// The control of all of these: before it, the item is not there.
    @Test func anAppCanScrollToAnIDOfItsOwn() throws {
        let goal = Goal()
        let list = ShownBoard([[5, 1], [2], Array(100..<300)]) { BoardList(board: $0, state: $1, goal: goal, hasOwnIDs: true) }
        defer { list.close() }
        // One that is built: SwiftUI knows an id inside a row only then, with or without the library.
        #expect(try #require(list.y(103)) > 100)
        goal.item = 103
        list.settle(20)
        #expect(abs(try #require(list.y(103))) < 1)
        list.scroll(to: 0)
        list.settle()
        try list.drag(5, to: try #require(list.y(102)) + 5)
        list.drop(try #require(list.y(102)) + 5)
        list.settle()
        goal.item = 5
        list.settle(20)
        #expect(list.board.order[2].prefix(3) == [100, 101, 5])
        #expect(abs(try #require(list.y(5))) < 1)
    }

    @Test(arguments: [true, false]) func aScrollPositionIsAnItemsID(isPlain: Bool) throws {
        let place = Goal()
        let list = ShownBoard([[5, 1], [2], Array(100..<300)]) {
            BoardList(board: $0, state: $1, position: place, isPlain: isPlain)
        }
        defer { list.close() }
        // From the app to the list, also to a row never built. The other way needs the user's hand on the wheel.
        for item in [103, 250] {
            place.item = item
            list.settle(20)
            let place = try #require(list.scroller?.contentView.bounds.minY)
            #expect(item == 103 ? place == 348 : place > 6_000, "\(item) at \(place)")
            if !isPlain { #expect(abs(try #require(list.y(item))) < 1, "\(item)") }
        }
    }
}
