import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What becomes of a row whose item goes to another group. A lazy stack alone keeps the row and what it showed,
/// and no later change of the item is seen (macOS 27.3).
extension HiddenWindowGroupsTests {
    struct Note: Identifiable { let id: Int; var tag = 0 }
    struct NoteGroup: Identifiable { let id: Int; var items: [Note] }

    @Observable final class NoteListModel {
        var groups: [NoteGroup]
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
        @ObservationIgnored var issuedIdentityCount = 0
        /// What the app changes in the item it moves.
        @ObservationIgnored var tag: Int?
        init(_ groups: [[Int]]) { self.groups = groups.enumerated().map { NoteGroup(id: $0, items: $1.map { Note(id: $0) }) } }
        var order: [[Int]] { groups.map { $0.items.map(\.id) } }

        func apply(_ move: LazyReorderMove<Int, Int>) {
            moves.append(move)
            move.apply(to: &groups, items: \.items)
            guard let tag else { return }
            for group in groups.indices { for item in groups[group].items.indices where groups[group].items[item].id == move.itemID { groups[group].items[item].tag = tag } }
        }
    }

    /// 40 high and 10 more for each tag. Item 5 has a text field.
    struct NoteRow: View {
        let note: Note
        let group: Int
        let model: NoteListModel
        var isSelected = false
        @Environment(\.lineLimit) private var limit
        @State private var stateIdentity = 0

        var body: some View {
            let _ = model.evaluated.append(note.id)
            let _ = model.shown[note.id] = "group \(group), tag \(note.tag)\(isSelected ? " selected" : ""), born \(stateIdentity)"
            let _ = model.limits[note.id] = limit
            HStack {
                if note.id == 5 { TextField("", text: .constant("text")).frame(width: 60) }
                Spacer()
            }
            .frame(height: 40 + CGFloat(note.tag) * 10)
            .background(note.id == 5 ? Color(red: 1, green: 0, blue: 0) : .white)
            .onAppear { if stateIdentity == 0 { model.issuedIdentityCount += 1; stateIdentity = model.issuedIdentityCount } }
        }
    }

    /// As high as the row in it and 5 more.
    struct OtherRow: View {
        let row: NoteRow
        var body: some View { row.padding(.bottom, 5) }
    }

    struct NoteListView: View {
        let model: NoteListModel
        let state: DragState<Int, Int>
        var heading: CGFloat = 36
        var scrollTarget: ScrollTarget?
        /// Whether each row has an id of the app's own.
        var hasOwnIDs = false
        /// Tied to `scrollPosition(id:)`.
        var position: ScrollTarget?
        /// The control: the same list without the library.
        var isWithoutLibrary = false
        /// Sections by their place: when groups are swapped, each comes into the views of the other.
        var isByIndex = false
        /// The app gives a binding to its items.
        var isBound = false
        /// The second group has things of its own around its rows.
        var hasModifiersAroundSecondGroup = false
        /// The second group has rows of another type.
        var hasOtherRows = false

        var body: some View {
            ScrollViewReader { reader in
                let list = ScrollView {
                    LazyVStack(spacing: 0) {
                        if isByIndex {
                            ForEach(model.groups.indices, id: \.self) { index in
                                Color.gray.frame(height: heading)
                                if isBound {
                                    LazyReorderForEach(Bindable(model).groups[index].items, in: model.groups[index].id) { $note in row(note, model.groups[index]) }
                                } else {
                                    rows(model.groups[index])
                                }
                            }
                        } else if isBound {
                            ForEach(Bindable(model).groups) { $group in
                                Color.gray.frame(height: heading)
                                if isWithoutLibrary {
                                    ForEach($group.items) { $note in row(note, group) }
                                } else {
                                    LazyReorderForEach($group.items, in: group.id) { $note in row(note, group) }
                                }
                            }
                        } else {
                            ForEach(model.groups) { group in
                                if heading > 0 { Color.gray.frame(height: heading) }
                                if hasOtherRows, group.id == 1 {
                                    LazyReorderForEach(group.items, in: group.id) { note in OtherRow(row: row(note, group)) }
                                } else if hasModifiersAroundSecondGroup, group.id == 1 {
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
                    .onChange(of: scrollTarget?.item) { if let item = $1 { if hasOwnIDs { reader.scrollTo("own \(item)", anchor: .top) } else { reader.scrollTo(item, anchor: .top) } } }
            }
            .modifier(ReorderContainer<Note, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: model.apply, preview: nil, state: state))
        }

        @ViewBuilder private func rows(_ group: NoteGroup) -> some View {
            if isWithoutLibrary {
                ForEach(group.items) { row($0, group) }
            } else if hasOwnIDs {
                LazyReorderForEach(group.items, in: group.id) { note in row(note, group).id("own \(note.id)") }
            } else {
                // Not this view: it has the container's state, which an app never does.
                LazyReorderForEach(group.items, in: group.id) { [model] note in Self.row(note, group, model) }
            }
        }

        private func row(_ note: Note, _ group: NoteGroup) -> NoteRow { Self.row(note, group, model) }

        private static func row(_ note: Note, _ group: NoteGroup, _ model: NoteListModel) -> NoteRow {
            model.asked += 1
            return NoteRow(note: note, group: group.id, model: model, isSelected: model.selection == note.id)
        }
    }

    private struct HiddenWindowNoteList {
        let model: NoteListModel
        let state = DragState<Int, Int>()
        let window: NSWindow

        init(_ groups: [[Int]], _ make: (NoteListModel, DragState<Int, Int>) -> NoteListView = { NoteListView(model: $0, state: $1) }) {
            model = NoteListModel(groups)
            window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: make(model, state))
            host.sizingOptions = []
            window.contentView = host
            // A list without the library tells the state nothing: it has the rows it was asked for to tell.
            turnUntil("the rows are placed", stillTurns: 20, snapshot: { [state] in DragSnapshot(state) }, condition: { [state, model] in !state.rowRecords.isEmpty || !state.emptyGroups.isEmpty || model.asked > 0 }) { [window] in
                window.contentView?.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0.003, false)
            }
        }

        func layOut() { window.contentView?.layoutSubtreeIfNeeded() }
        /// One turn of the main thread: what is shown then is the next frame.
        func turn() { layOut(); CFRunLoopRunInMode(.defaultMode, 0, false); layOut() }
        func waitUntilStill(_ turns: Int = 6) { turnUntil(stillTurns: turns, snapshot: { DragSnapshot(state) }) { layOut(); CFRunLoopRunInMode(.defaultMode, 0.003, false) } }
        func close() { window.contentView = nil }
        func y(_ id: Int) -> CGFloat? { state.rowRecords[id]?.row?.frame.minY }

        /// Takes an item 10 below its top.
        func hold(_ id: Int, at y: CGFloat) throws {
            let from = try #require(self.y(id)) + 10
            for _ in 0..<2 { state.drag(from: CGPoint(x: 200, y: from), to: CGPoint(x: 200, y: y), takesPicture: true) }
            #expect(state.heldItemID == id)
        }
        func drop(_ y: CGFloat) { state.drop(at: CGPoint(x: 200, y: y), move: model.apply) }

        var scrollView: NSScrollView? {
            func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
            return window.contentView.flatMap(firstScrollView)
        }
        func scroll(to y: CGFloat) {
            guard let scrollView else { return }
            scrollView.contentView.scroll(to: CGPoint(x: 0, y: y))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            waitUntilStill(2)
        }

        var field: NSTextField? {
            func firstTextField(in view: NSView) -> NSTextField? { (view as? NSTextField) ?? view.subviews.lazy.compactMap(firstTextField).first }
            return window.contentView.flatMap(firstTextField)
        }
        var focused: NSView? { (window.firstResponder as? NSTextView)?.delegate as? NSView }

        /// The rows of pixels of item 5.
        func pixelRowsOfItem5() -> ClosedRange<Int>? {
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
        let list = HiddenWindowNoteList([[5, 1], [2], [], [3]])
        defer { list.close() }
        // 5 at 36, 1 at 76, 2 at 152, the empty group at 228, 3 at 296.
        list.model.tag = 2
        try list.hold(5, at: 160)
        list.drop(160)
        list.turn()
        #expect(list.pixelRowsOfItem5() == 112...171 && list.model.shown[5]?.hasPrefix("group 1, tag 2") == true, "\(list.model.shown[5] ?? "-")")
        list.model.groups[1].items[0].tag = 4
        list.turn()
        #expect(list.pixelRowsOfItem5() == 112...191)
        list.waitUntilStill()
        // On into the empty group: 5 leaves 112, so 2 is at 112 and the group at 188.
        list.model.tag = 1
        try list.hold(5, at: try #require(list.state.emptyGroups[2]?.emptyGroup?.frame.midY))
        list.drop(try #require(list.state.emptyGroups[2]?.emptyGroup?.frame.midY))
        list.turn()
        #expect(list.model.order == [[1], [2], [5], [3]] && list.pixelRowsOfItem5() == 188...237 && list.model.shown[5]?.hasPrefix("group 2, tag 1") == true)
        // The only row of its group.
        list.model.groups[2].items[0].tag = 3
        list.turn()
        #expect(list.pixelRowsOfItem5() == 188...257)
        list.waitUntilStill()
        // Back to where it began, and out again.
        list.model.tag = 0
        try list.hold(5, at: 40)
        list.drop(40)
        list.turn()
        #expect(list.model.order == [[5, 1], [2], [], [3]] && list.pixelRowsOfItem5() == 36...75 && list.model.shown[5]?.hasPrefix("group 0, tag 0") == true)
        list.model.groups[0].items[0].tag = 1
        list.turn()
        #expect(list.pixelRowsOfItem5() == 36...85)
        list.waitUntilStill()
        // Moved by the app, as an undo does.
        var groups = list.model.groups
        groups[1].items.append(groups[0].items.removeFirst())
        list.model.groups = groups
        list.turn()
        #expect(list.pixelRowsOfItem5() == 152...201 && list.model.shown[5]?.hasPrefix("group 1, tag 1") == true && list.state.rowRecords[5]?.row?.group == 1)
        // Its first group goes.
        list.model.groups.removeFirst()
        list.waitUntilStill()
        list.model.groups[0].items[1].tag = 0
        list.waitUntilStill()
        #expect(list.pixelRowsOfItem5() == 76...115 && list.state.rowRecords[5]?.row?.group == 1)
        try list.hold(5, at: 40)
        list.drop(40)
        #expect(list.model.order.first == [5, 2])
    }

    /// Two that change places in one update: each comes into a group where no other row is.
    @Test func twoRowsThatChangeGroupsAtOnceShowTheirOwn() {
        let list = HiddenWindowNoteList([[5], [2]])
        defer { list.close() }
        list.model.groups = [NoteGroup(id: 0, items: [Note(id: 2, tag: 1)]), NoteGroup(id: 1, items: [Note(id: 5, tag: 3)])]
        list.turn()
        #expect(list.model.shown[2]?.hasPrefix("group 0, tag 1") == true && list.model.shown[5]?.hasPrefix("group 1, tag 3") == true)
        #expect(list.pixelRowsOfItem5() == 122...191 && list.state.rowRecords[5]?.row?.group == 1 && list.state.rowRecords[2]?.row?.group == 0)
    }

    /// With no heading the end of one group and the start of the next are the same place: no frame changes.
    @Test func aRowThatOnlyChangesItsGroupShowsIt() throws {
        let list = HiddenWindowNoteList([[1, 5], [2]]) { NoteListView(model: $0, state: $1, heading: 0) }
        defer { list.close() }
        try list.hold(5, at: 85)
        list.drop(85)
        list.turn()
        #expect(list.model.order == [[1], [5, 2]] && list.pixelRowsOfItem5() == 40...79 && list.model.shown[5]?.hasPrefix("group 1") == true, "\(list.model.shown[5] ?? "-")")
        #expect(list.state.rowRecords[5]?.row?.group == 1)
    }

    /// Out of sight while its item changes, or goes to another group.
    @Test func aRowThatWasOutOfSightShowsWhatItsItemIsNow() throws {
        let list = HiddenWindowNoteList([[5, 1], [2], Array(100..<300)])
        defer { list.close() }
        try list.hold(5, at: 160)
        list.drop(160)
        list.waitUntilStill()
        list.scroll(to: 4_000)
        #expect(list.state.rowRecords[5] == nil)
        list.model.groups[1].items[0].tag = 2
        list.waitUntilStill()
        list.scroll(to: 0)
        list.waitUntilStill()
        #expect(list.pixelRowsOfItem5() == 112...171)
        list.scroll(to: 4_000)
        var groups = list.model.groups
        groups[0].items.insert(groups[1].items.removeFirst(), at: 0)
        groups[0].items[0].tag = 1
        list.model.groups = groups
        list.waitUntilStill()
        list.scroll(to: 0)
        list.waitUntilStill()
        #expect(list.pixelRowsOfItem5() == 36...85 && list.state.rowRecords[5]?.row?.group == 0 && list.model.shown[5]?.hasPrefix("group 0, tag 1") == true)
    }

    @Test func focusAndStateStayInARowThatGoesToAnotherGroup() async throws {
        let focusLock = try await KeyboardFocusLock.acquire()
        defer { focusLock.release() }
        let list = HiddenWindowNoteList([[5, 1], [2], [], [3]])
        defer { list.close() }
        let field = try #require(list.field)
        #expect(list.window.makeFirstResponder(field) && list.focused === field)
        let identity = try #require(list.model.shown[5]?.split(separator: ",").last)
        for y in [160.0, 235, 40] {
            try list.hold(5, at: y)
            list.drop(y)
            list.waitUntilStill()
            #expect(list.focused === field && list.field === field, "to \(y)")
            #expect(list.model.shown[5]?.split(separator: ",").last == identity, "to \(y): \(list.model.shown[5] ?? "-")")
        }
        #expect(list.model.moves.map(\.destination.groupID) == [1, 2, 0])
    }

    // MARK: Groups that change places

    /// Sections by their place, two groups of different lengths: each comes into the views of the other. A row that
    /// was moved before and one that never was both show their own item, then and later.
    @Test(arguments: [false, true]) func rowsOfGroupsThatChangePlacesShowTheirOwn(isBound: Bool) throws {
        let list = HiddenWindowNoteList([[5], [1, 2, 3], [4]]) { NoteListView(model: $0, state: $1, isByIndex: true, isBound: isBound) }
        defer { list.close() }
        // 5 between 2 and 3: they stand at 112, 152 and 192, and the pointer is over the upper half of 3.
        try list.hold(5, at: 200)
        list.drop(200)
        list.waitUntilStill()
        #expect(list.model.order == [[], [1, 2, 5, 3], [4]])
        func check(_ tags: [Int: Int], _ comment: String) {
            for group in list.model.groups { for note in group.items {
                #expect(list.model.shown[note.id]?.hasPrefix("group \(group.id), tag \(tags[note.id] ?? 0),") == true, "\(comment): \(note.id) shows \(list.model.shown[note.id] ?? "-")")
                #expect(list.state.rowRecords[note.id]?.row?.group == group.id, "\(comment): \(note.id)")
            } }
        }
        check([:], "moved")
        list.model.groups.swapAt(1, 2)
        list.waitUntilStill()
        check([:], "swapped")
        for (number, id) in [5, 3, 4].enumerated() {
            for group in list.model.groups.indices {
                if let item = list.model.groups[group].items.firstIndex(where: { $0.id == id }) { list.model.groups[group].items[item].tag = 1 }
            }
            list.waitUntilStill()
            check(Dictionary(uniqueKeysWithValues: [5, 3, 4].prefix(number + 1).map { ($0, 1) }), "changed \(id)")
        }
        // Both can still be dragged, and are told in the group they are in.
        try list.hold(3, at: 40)
        list.drop(40)
        #expect(list.model.order == [[3], [4], [1, 2, 5]] && list.model.moves.last?.itemID == 3)
    }

    /// Where the row was is past the end now, or another item is there. The binding is read as it is then.
    @Test func aGroupThatGetsShorterIsNotReadPastItsEnd() throws {
        let list = HiddenWindowNoteList([[5], [1, 2, 3], [4]]) { NoteListView(model: $0, state: $1, isByIndex: true, isBound: true) }
        defer { list.close() }
        try list.hold(5, at: 230)
        list.drop(230)
        list.waitUntilStill()
        #expect(list.model.order == [[], [1, 2, 3, 5], [4]])
        list.model.groups[1].items.removeFirst(2)
        list.waitUntilStill()
        #expect(list.model.shown[5]?.hasPrefix("group 1, tag 0") == true && list.state.rowRecords[5]?.row?.frame.minY == 144)
        list.model.selection = 5
        list.model.groups[1].items = [Note(id: 5, tag: 2)]
        list.waitUntilStill()
        #expect(list.model.shown[5]?.hasPrefix("group 1, tag 2 selected") == true && list.pixelRowsOfItem5() == 104...163)
        list.model.selection = nil
        list.model.groups[1].items = []
        list.waitUntilStill()
        #expect(list.pixelRowsOfItem5() == nil && list.state.rowRecords[5] == nil && list.state.emptyGroups[1] != nil)
    }

    /// SwiftUI may evaluate the row before anybody told it of its new place.
    @Test func aRowFindsItsItemInABindingThatHasChanged() throws {
        var notes = [Note(id: 1), Note(id: 2), Note(id: 5, tag: 1)]
        let show = LazyReorderForEach<Binding<[Note]>, Int, NoteRow, EmptyView>.makeShowContent(Binding(get: { notes }, set: { notes = $0 })) { [model = NoteListModel([])] note in
            NoteRow(note: note.wrappedValue, group: 1, model: model)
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
    func aDeletedGroupTakesItsMovedRowWithIt(isWithoutLibrary: Bool, isByIndex: Bool, isBound: Bool) {
        let list = HiddenWindowNoteList([[5], [1], [2, 3]]) { NoteListView(model: $0, state: $1, isWithoutLibrary: isWithoutLibrary, isByIndex: isByIndex, isBound: isBound) }
        defer { list.close() }
        var groups = list.model.groups
        groups[2].items.append(groups[0].items.removeFirst())
        list.model.groups = groups
        list.waitUntilStill()
        #expect(isWithoutLibrary || list.state.rowRecords[5]?.row?.group == 2)
        list.model.groups.removeLast()
        list.waitUntilStill()
        #expect(list.pixelRowsOfItem5() == nil && list.model.order == [[], [1]])
    }

    /// The same view tells of another group now, and the group it told of before is out of sight, so nobody tells of that.
    @Test func aViewThatTellsOfAnotherGroupIsNotTakenForTheOldOne() {
        let state = DragState<Int, String>()
        state.updateGroupOrder(["a", "b", "c"])
        let a = GroupRecord(GroupItems([Note(id: 5)])), view = GroupRecord(GroupItems([Note(id: 1)]))
        state.updateItems(a, for: "a")
        state.updateItems(view, for: "b")
        let row = RowRecord<Int, String>()
        row.moveToGroup("a", a)
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: "a", frame: CGRect(x: 0, y: 0, width: 100, height: 40), viewport: nil), row)
        view.items = GroupItems([Note(id: 5)])
        state.updateItems(view, for: "c")
        a.items = GroupItems([Note]())
        state.updateItems(a, for: "a")
        state.updateRowsThatChangedGroup()
        #expect(state.groupRecords["b"] == nil && row.row?.group == "c")
    }

    /// Nobody tells of a group that is out of view, so what it told last may still have an item that has left it.
    /// 40 of them here: chance does not find the right one.
    @Test func aGroupThatWasJustToldOfComesBeforeOthers() {
        let state = DragState<Int, Int>()
        state.updateGroupOrder(Array(0..<42))
        for old in 2..<42 { state.updateItems(GroupItems([Note(id: 5)]), for: old) }
        let b = GroupRecord(GroupItems([Note(id: 5)])), c = GroupRecord(GroupItems([Note(id: 1)]))
        state.updateItems(b, for: 0)
        state.updateItems(c, for: 1)
        let row = RowRecord<Int, Int>()
        row.moveToGroup(0, b)
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: 0, frame: CGRect(x: 0, y: 0, width: 100, height: 40), viewport: nil), row)
        state.updateRowsThatChangedGroup()
        #expect(row.row?.group == 0)
        b.items = GroupItems([Note]())
        c.items = GroupItems([Note(id: 1), Note(id: 5)])
        state.updateItems(b, for: 0)
        state.updateItems(c, for: 1)
        state.updateRowsThatChangedGroup()
        #expect(row.row?.group == 1 && row.groupRecord === c)
    }

    /// Two sections by their place were swapped: the view that a kept row knows tells of the other group by now.
    @Test func aRowThatComesBackDoesNotTellOfAnotherGroupsItems() {
        let state = DragState<Int, String>()
        state.updateGroupOrder(["b", "c"])
        let first = GroupRecord(GroupItems([Note(id: 5)])), second = GroupRecord(GroupItems([Note(id: 1)]))
        state.updateItems(first, for: "b")
        state.updateItems(second, for: "c")
        let row = RowRecord<Int, String>()
        row.moveToGroup("b", first)
        state.appeared(5, row)
        state.placed(RowFrame(id: 5, group: "b", frame: CGRect(x: 0, y: 0, width: 100, height: 40), viewport: nil), row)
        state.disappeared(5, row)
        first.items = GroupItems([Note(id: 1)])
        state.updateItems(first, for: "c")
        #expect(state.groupRecords["b"] == nil)
        state.appeared(5, row)
        #expect(state.groupRecords["b"] == nil && state.groupRecords["c"] === first)
        // Told of now, the row is found in it.
        second.items = GroupItems([Note(id: 5)])
        state.updateItems(second, for: "b")
        state.updateRowsThatChangedGroup()
        #expect(row.row?.group == "b" && row.groupRecord === second)
    }

    /// First it is added to the new group, and taken out of the old one in a later update.
    @Test func anItemThatIsInBothGroupsForAWhileIsInTheNewOneThen() throws {
        let list = HiddenWindowNoteList([[5, 1], [2]])
        defer { list.close() }
        list.model.groups[1].items.insert(Note(id: 5), at: 0)
        list.waitUntilStill()
        list.model.groups[0].items.removeFirst()
        list.waitUntilStill()
        #expect(list.state.rowRecords[5]?.row?.group == 1 && list.model.shown[5]?.hasPrefix("group 1") == true, "\(list.model.shown[5] ?? "-")")
        list.model.groups[1].items[0].tag = 2
        list.waitUntilStill()
        #expect(list.pixelRowsOfItem5() == 112...171)
        try list.hold(5, at: 40)
        list.drop(40)
        #expect(list.model.order == [[5, 1], [2]])
    }

    /// The app changes nothing of the items, only something its closure reads: a selection, for example.
    @Test func whatTheAppsClosureReadsIsFollowed() throws {
        let list = HiddenWindowNoteList([[5, 1], [2, 3], [4]])
        defer { list.close() }
        try list.hold(5, at: 160)
        list.drop(160)
        list.waitUntilStill()
        #expect(list.model.order == [[1], [5, 2, 3], [4]])
        for (now, last) in [(5, nil), (2, 5), (5, 2), (nil, 5)] as [(Int?, Int?)] {
            list.model.evaluated = []
            list.model.selection = now
            list.waitUntilStill()
            for id in 1...5 { #expect(list.model.shown[id]?.contains("selected") == (id == now), "\(id) with \(String(describing: now))") }
            #expect(Set(list.model.evaluated) == Set([now, last].compactMap { $0 }) && list.model.evaluated.count <= 2, "\(list.model.evaluated)")
        }
        // Still so when its item has changed since, and after another move.
        list.model.groups[1].items[0].tag = 1
        list.waitUntilStill()
        try list.hold(5, at: 40)
        list.drop(40)
        list.waitUntilStill()
        list.model.selection = 5
        list.waitUntilStill()
        #expect(list.model.shown[5]?.hasPrefix("group 0, tag 1 selected") == true, "\(list.model.shown[5] ?? "-")")
    }

    /// Nothing of a list that was closed is kept, also not by a row that was moved.
    @Test func aClosedListIsNotKept() async throws {
        weak var state: DragState<Int, Int>?
        weak var model: NoteListModel?
        try autoreleasepool {
            let list = HiddenWindowNoteList([[5, 1], [2], []])
            (state, model) = (list.state, list.model)
            try list.hold(5, at: 160)
            list.drop(160)
            list.waitUntilStill()
            #expect(list.model.order == [[1], [5, 2], []] && state != nil && model != nil)
            list.close()
        }
        func isLetGo() -> Bool { state == nil && model == nil }
        try await sleepUntil("the closed list and its model are let go", interval: .milliseconds(5), snapshot: isLetGo, condition: isLetGo)
        #expect(state == nil && model == nil)
    }

    // MARK: What a group puts around its rows

    /// A line limit and a space at the left, around the second group only. A lazy stack leaves a row that it keeps in
    /// those of its old group, with and without the library. The docs of `row:` say so: when this fails, they can change.
    @Test(arguments: [true, false]) func aMovedRowKeepsWhatWasAroundIt(isWithoutLibrary: Bool) {
        let list = HiddenWindowNoteList([[5, 1], [2, 3]]) { NoteListView(model: $0, state: $1, isWithoutLibrary: isWithoutLibrary, hasModifiersAroundSecondGroup: true) }
        defer { list.close() }
        #expect(list.model.limits == [5: nil, 1: nil, 2: 7, 3: 7])
        list.model.groups = [NoteGroup(id: 0, items: [Note(id: 3), Note(id: 1)]), NoteGroup(id: 1, items: [Note(id: 5), Note(id: 2)])]
        list.waitUntilStill()
        #expect(list.model.limits == [5: nil, 1: nil, 2: 7, 3: 7])
        guard !isWithoutLibrary else { return }
        #expect(list.state.rowRecords.mapValues { $0.row?.frame.minX } == [5: 0, 1: 0, 2: 20, 3: 20])
        #expect(list.model.shown[5]?.hasPrefix("group 1") == true && list.model.shown[3]?.hasPrefix("group 0") == true)
    }

    /// The rows of the second group are of another type. The lazy stack keeps the row, which can show views of its own
    /// type only: the app is told. The item can still be moved, and is right again in a group with rows of its type.
    @Test func aRowInAGroupWithRowsOfAnotherTypeIsToldOf() throws {
        let list = HiddenWindowNoteList([[5, 1], [2, 3]]) { NoteListView(model: $0, state: $1, hasOtherRows: true) }
        defer { list.close() }
        #expect(list.state.rowRecords[1]?.row?.frame.height == 40 && list.state.rowRecords[2]?.row?.frame.height == 45)
        try list.hold(5, at: 160)
        #expect(!list.state.hasWarnedOfOtherRowType)
        list.drop(160)
        list.waitUntilStill()
        list.model.groups[1].items[0].tag = 1
        list.waitUntilStill()
        #expect(list.model.order == [[1], [5, 2, 3]] && list.state.hasWarnedOfOtherRowType)
        #expect(list.model.shown[5]?.hasPrefix("group 0, tag 0") == true && list.state.rowRecords[5]?.row?.group == 1)
        try list.hold(5, at: 40)
        list.drop(40)
        list.waitUntilStill()
        #expect(list.model.order == [[5, 1], [2, 3]] && list.state.rowRecords[5]?.row?.group == 0)
        #expect(list.model.shown[5]?.hasPrefix("group 0, tag 1") == true && list.pixelRowsOfItem5() == 36...85)
    }

    // MARK: How much is asked for

    /// Once in its new group, it is evaluated for its own changes only, as any other row is.
    @Test func aMovedRowIsNotEvaluatedForItsNeighbors() throws {
        let list = HiddenWindowNoteList([[5, 1], [2, 3], [4]])
        defer { list.close() }
        try list.hold(5, at: 160)
        list.drop(160)
        list.waitUntilStill()
        #expect(list.model.order == [[1], [5, 2, 3], [4]])
        list.model.evaluated = []
        list.model.groups[1].items[1].tag = 1
        list.waitUntilStill()
        #expect(list.model.evaluated == [2])
        list.model.evaluated = []
        // 3 to before 5: only places change.
        try list.hold(3, at: 115)
        list.drop(115)
        list.waitUntilStill()
        #expect(list.model.order == [[1], [3, 5, 2], [4]] && list.model.evaluated == [], "\(list.model.evaluated)")
        list.model.groups[1].items[1].tag = 2
        list.waitUntilStill()
        #expect(list.model.evaluated == [5] && list.pixelRowsOfItem5() == 152...211)
    }

    /// Two groups of 5,000, 12 rows in view, and one of their items is deleted. Each row in view tells of the change.
    @Test func aDeletedItemIsLookedForOnce() {
        final class Reads { var count = 0 }
        struct ReadCountingItem: Identifiable {
            let number: Int
            let reads: Reads
            var id: Int { reads.count += 1; return number }
        }
        let reads = Reads(), state = DragState<Int, String>()
        var a = (0..<5_000).map { ReadCountingItem(number: $0, reads: reads) }
        let b = GroupRecord(GroupItems((5_000..<10_000).map { ReadCountingItem(number: $0, reads: reads) })), record = GroupRecord(GroupItems(a))
        state.updateGroupOrder(["a", "b"])
        state.updateItems(record, for: "a")
        state.updateItems(b, for: "b")
        var rows: [Int: RowRecord<Int, String>] = [:]
        func show(_ id: Int) {
            let row = rows[id] ?? RowRecord()
            rows[id] = row
            row.moveToGroup("a", record)
            state.appeared(id, row)
            state.placed(RowFrame(id: id, group: "a", frame: CGRect(x: 0, y: CGFloat(id - 4_000) * 40, width: 100, height: 40), viewport: nil), row)
        }
        for id in 4_000..<4_012 { show(id) }
        a.removeAll { $0.number == 4_005 }
        record.items = GroupItems(a)
        state.updateItems(record, for: "a")
        reads.count = 0
        for _ in 0..<12 { state.updateRowsThatChangedGroup() }
        // The first row in view is found from the start of the group, the others beside it, and the deleted one nowhere.
        #expect(reads.count > 5_000 && reads.count < 15_000, "\(reads.count)")
        // Its row is still there when the other group changes: only that one is looked through.
        state.updateItems(b, for: "b")
        reads.count = 0
        state.updateRowsThatChangedGroup()
        #expect(reads.count >= 5_000 && reads.count < 5_100, "\(reads.count)")
        // Rows that come back into view are found beside each other.
        for id in 4_006..<4_012 { state.disappeared(id, rows[id]!) }
        reads.count = 0
        for id in 4_006..<4_012 { show(id) }
        #expect(reads.count < 200, "\(reads.count)")
    }

    /// 10,000 items in 20 groups: the app is asked for the rows near the visible area, never for all.
    @Test func theAppIsAskedForFewRows() throws {
        let scrollTarget = ScrollTarget()
        let list = HiddenWindowNoteList((0..<20).map { group in Array(group * 500 ..< group * 500 + 500) }) { NoteListView(model: $0, state: $1, scrollTarget: scrollTarget) }
        defer { list.close() }
        #expect((9...40).contains(list.model.asked), "\(list.model.asked) at the first show")
        // Into the next group: 490 to 499 at the end of the first one.
        scrollTarget.item = 495
        list.waitUntilStill(20)
        try list.hold(497, at: 250)
        list.waitUntilStill(2)
        list.model.asked = 0
        list.model.evaluated = []
        list.drop(250)
        list.waitUntilStill()
        #expect(list.model.moves.first?.destination.groupID == 1)
        #expect(list.model.asked <= 40, "\(list.model.asked) after a drop")
        // The moved row, and one that comes into view at the edge.
        #expect(list.model.evaluated.count <= 3, "\(list.model.evaluated)")
        list.model.asked = 0
        scrollTarget.item = 7_777
        list.waitUntilStill(20)
        #expect(abs(try #require(list.y(7_777))) < 1)
        #expect(list.model.asked <= 80, "\(list.model.asked) after scrolling to an item")
    }

    // MARK: A group that comes back

    /// Nothing is evaluated then, so its items are known by its rows alone. The drag outlives them.
    @Test(arguments: [[5], [5, 1]]) func anItemOfAGroupThatCameBackIsHeldWhenItsRowsAreGone(items: [Int]) throws {
        let list = HiddenWindowNoteList([items, [2], Array(100..<300)])
        defer { list.close() }
        let first = list.model.groups[0]
        list.model.groups.removeFirst()
        list.waitUntilStill()
        list.model.groups.insert(first, at: 0)
        list.waitUntilStill()
        try list.hold(5, at: 200)
        list.scroll(to: 3_000)
        list.waitUntilStill()
        #expect(list.state.rowRecords[5] == nil && list.state.heldItemID == 5)
        list.drop(200)
        #expect(list.model.moves.map(\.itemID) == [5] && list.model.moves.first?.destination.groupID == 2 && list.model.order[0] == items.filter { $0 != 5 })
        try checkMovedFar(list)
    }

    /// The old group is far out of sight when the item goes from it.
    @Test func aRowThatWentFarFromItsGroupIsInTheNewOne() throws {
        let list = HiddenWindowNoteList([[5, 1], [2], Array(100..<300)])
        defer { list.close() }
        try list.hold(5, at: 200)
        list.scroll(to: 3_000)
        list.waitUntilStill()
        list.drop(200)
        try checkMovedFar(list)
    }

    private func checkMovedFar(_ list: HiddenWindowNoteList) throws {
        list.waitUntilStill()
        #expect(list.state.rowRecords[5]?.row?.group == 2 && list.model.shown[5]?.hasPrefix("group 2, tag 0") == true, "\(list.model.shown[5] ?? "-")")
        let index = try #require(list.model.groups[2].items.firstIndex { $0.id == 5 })
        list.model.groups[2].items[index].tag = 2
        list.waitUntilStill()
        #expect(list.model.shown[5]?.hasPrefix("group 2, tag 2") == true && list.state.rowRecords[5]?.row?.frame.height == 60)
        // Another one to right before it, and then itself one further.
        let other = list.model.groups[2].items[index + 2].id, place = try #require(list.y(5)) + 10
        try list.hold(other, at: place)
        list.drop(place)
        list.waitUntilStill()
        #expect(list.model.order[2][index] == other && list.model.order[2][index + 1] == 5 && list.model.moves.last?.destination.nextItemID == 5)
        let last = list.model.groups[2].items[index + 2].id, end = try #require(list.y(last)) + 30
        try list.hold(5, at: end)
        list.drop(end)
        #expect(list.model.order[2][index + 2] == 5 && list.model.moves.last?.itemID == 5)
    }

    // MARK: The app's own ids

    /// The control of all of these: before it, the item is not there.
    @Test func anAppCanScrollToAnIDOfItsOwn() throws {
        let scrollTarget = ScrollTarget()
        let list = HiddenWindowNoteList([[5, 1], [2], Array(100..<300)]) { NoteListView(model: $0, state: $1, scrollTarget: scrollTarget, hasOwnIDs: true) }
        defer { list.close() }
        // One that is built: SwiftUI knows an id inside a row only then, with or without the library.
        #expect(try #require(list.y(103)) > 100)
        scrollTarget.item = 103
        list.waitUntilStill(20)
        #expect(abs(try #require(list.y(103))) < 1)
        list.scroll(to: 0)
        list.waitUntilStill()
        try list.hold(5, at: try #require(list.y(102)) + 5)
        list.drop(try #require(list.y(102)) + 5)
        list.waitUntilStill()
        scrollTarget.item = 5
        list.waitUntilStill(20)
        #expect(list.model.order[2].prefix(3) == [100, 101, 5])
        #expect(abs(try #require(list.y(5))) < 1)
    }

    @Test(arguments: [true, false]) func aScrollPositionIsAnItemsID(isWithoutLibrary: Bool) throws {
        let scrollTarget = ScrollTarget()
        let list = HiddenWindowNoteList([[5, 1], [2], Array(100..<300)]) {
            NoteListView(model: $0, state: $1, position: scrollTarget, isWithoutLibrary: isWithoutLibrary)
        }
        defer { list.close() }
        // From the app to the list, also to a row never built. The other way needs the user's hand on the wheel.
        for item in [103, 250] {
            scrollTarget.item = item
            list.waitUntilStill(20)
            let scrollOffset = try #require(list.scrollView?.contentView.bounds.minY)
            #expect(item == 103 ? scrollOffset == 348 : scrollOffset > 6_000, "\(item) at \(scrollOffset)")
            if !isWithoutLibrary { #expect(abs(try #require(list.y(item))) < 1, "\(item)") }
        }
    }
}
