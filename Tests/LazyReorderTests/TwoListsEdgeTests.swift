import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Lists side by side that scroll by themselves while an item is held. The left one is 240 wide, the next one 140, 20 apart.
@Suite(.serialized) struct TwoListsEdgeTests {
    private let start = CGPoint(x: 20, y: 20)
    private func right(_ y: CGFloat) -> CGPoint { CGPoint(x: 300, y: y) }
    private func left(_ y: CGFloat) -> CGPoint { CGPoint(x: 100, y: y) }

    /// Item 5 is the first one on the left. Each list has 60 more.
    private func makeLists(_ kind: HiddenWindowLists.Kind = .plain, height: @escaping (Int) -> CGFloat = { _ in 40 }) -> HiddenWindowLists {
        func items(_ ids: Range<Int>) -> [Item] { ids.map { Item(id: $0, height: height($0)) } }
        let model = ListModel([ItemGroup(id: 0, items: [Item(id: 5)] + items(100..<160)), ItemGroup(id: 1, items: items(200..<260))])
        let state = DragState<Int, Int>(), dropAnswers = HiddenWindowLists.DropAnswers()
        return HiddenWindowLists(model, state, dropAnswers, AnyView(HiddenWindowLists.Board(model: model, state: state, kind: kind, dropAnswers: dropAnswers)))
    }
    private let mixed: (Int) -> CGFloat = { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] }

    private func edges(_ lists: HiddenWindowLists) throws -> EdgeScroller { try #require(lists.state.overlay).edgeScroller }
    private func scrollOffsets(_ lists: HiddenWindowLists) -> [CGFloat] { lists.scrollViews.map { $0.contentView.bounds.minY } }
    private func rows(_ lists: HiddenWindowLists, in group: Int) -> [Int: CGRect] {
        lists.state.rowRecords.compactMapValues { $0.row?.group == group ? $0.row?.frame : nil }.filter { $0.value.maxY > 0 && $0.value.minY < 400 }
    }

    /// - Returns: how many steps there were.
    @discardableResult private func runEdgeScroll(_ lists: HiddenWindowLists, frames: Int, afterEachFrame: () -> Void = {}) throws -> Int {
        let edges = try edges(lists)
        var steps = 0
        while steps < frames, edges.isRunning {
            edges.step(seconds: 1 / 120)
            lists.turn()
            afterEachFrame()
            steps += 1
        }
        return steps
    }

    // MARK: Which list

    /// To the other list, back to its own, between them, and to the other one again.
    @Test func onlyTheListUnderThePointerScrollsAndTheOtherStands() throws {
        let lists = makeLists()
        defer { lists.close() }
        var first: [CGFloat] = []
        for (point, list, isDown) in [(right(397), 1, true), (left(397), 0, true), (right(3), 1, false), (left(3), 0, false), (right(397), 1, true)] {
            let before = scrollOffsets(lists)
            lists.hold(from: start, at: point)
            #expect(try edges(lists).isRunning, "\(point)")
            try runEdgeScroll(lists, frames: 1)
            // Not at the speed the last one had.
            first.append(abs(scrollOffsets(lists)[list] - before[list]))
            var wrong = 0
            try runEdgeScroll(lists, frames: 80) { if lists.state.line?.minX != (list == 0 ? 0 : 260) { wrong += 1 } }
            let after = scrollOffsets(lists)
            #expect(isDown ? after[list] > before[list] + 40 : after[list] < before[list] - 40, "\(point): \(before) to \(after)")
            #expect(after[1 - list] == before[1 - list] && wrong == 0, "\(point): \(before) to \(after)")
            // Between the lists nothing scrolls.
            lists.hold(from: start, at: CGPoint(x: 250, y: point.y))
            try runEdgeScroll(lists, frames: 3)
            #expect(try !edges(lists).isRunning && scrollOffsets(lists) == after && lists.state.line == nil)
        }
        #expect((first.max() ?? 99) < 4, "\(first)")
        // Straight from one edge to the other one: it goes on in the other list, from a slow start.
        lists.hold(from: start, at: left(397))
        try runEdgeScroll(lists, frames: 60)
        let before = scrollOffsets(lists)
        lists.hold(from: start, at: right(397))
        try runEdgeScroll(lists, frames: 1)
        #expect(scrollOffsets(lists)[0] == before[0] && scrollOffsets(lists)[1] - before[1] < 4)
        try runEdgeScroll(lists, frames: 60)
        #expect(scrollOffsets(lists)[0] == before[0] && scrollOffsets(lists)[1] > before[1] + 20 && lists.model.moves.isEmpty)
        lists.drop(CGPoint(x: 250, y: 200))
        #expect(try !edges(lists).isRunning && lists.model.moves.isEmpty)
    }

    @Test func theOtherListScrollsToItsVeryEndAndTakesTheItemThere() throws {
        let lists = makeLists()
        defer { lists.close() }
        lists.hold(from: start, at: right(397))
        let steps = try runEdgeScroll(lists, frames: 4_000)
        #expect(steps < 4_000 && scrollOffsets(lists) == [0, 60 * 40 - 400])
        lists.drop(right(397))
        lists.turn()
        #expect(lists.model.moves == [LazyReorderMove(itemID: 5, groupID: 1, nextItemID: nil)] && scrollOffsets(lists)[0] == 0)
        #expect(lists.state.rowRecords[5]?.row?.frame == CGRect(x: 260, y: 360, width: 140, height: 40))
        #expect(HiddenWindowLists.area(of: .red, in: lists.renderedImage()) == CGRect(x: 260, y: 360, width: 140, height: 40))
    }

    // MARK: Drops at an edge

    /// The item is seen in the first frame, whole, and nothing moves after that. What is seen of its old list stays where it is.
    @Test(arguments: [true, false], [false, true]) func aDropAtAnEdgeOfTheOtherListIsSeenAtOnce(isAtLowerEdge: Bool, isMixed: Bool) throws {
        for (isGone, frames) in [false, true].flatMap({ isGone in stride(from: 40, through: 140, by: 9).map { (isGone, $0) } }) {
            let lists = makeLists(height: isMixed ? mixed : { _ in 40 }), name = "\(frames) frames, \(isGone ? "scrolled away" : "in view")", point = right(isAtLowerEdge ? 397 : 3)
            defer { lists.close() }
            if !isAtLowerEdge { lists.scroll(1, to: 1_200) }
            lists.hold(from: start, at: point)
            // The wheel over its own list.
            if isGone {
                lists.scroll(0, to: 900)
                lists.waitUntilStill()
                #expect(lists.state.rowRecords[5] == nil && lists.state.heldItemID == 5)
            }
            try runEdgeScroll(lists, frames: frames)
            lists.hold(from: start, at: point)
            let old = rows(lists, in: 0), oldScrollOffset = scrollOffsets(lists)[1], line = try #require(lists.state.line, "\(name)")
            #expect(isAtLowerEdge ? oldScrollOffset > 10 : oldScrollOffset < 1_190)
            // The rows right above and below the line that is seen. One of them may not be built.
            let there = rows(lists, in: 1), order = lists.order[1]
            let above = there.filter { $0.value.midY <= point.y }.max { $0.value.minY < $1.value.minY }, below = there.filter { $0.value.midY > point.y }.min { $0.value.minY < $1.value.minY }
            let next = try above.map { order[try #require(order.firstIndex(of: $0.key)) + 1] } ?? #require(below).key
            let edge = try #require(above?.value.maxY ?? below?.value.minY)
            #expect(below == nil || below?.key == next, "\(name)")
            #expect(abs(line.midY - min(max(edge, 1), 399)) < 0.1 && line.minX == 260, "\(name): \(line), \(edge)")
            lists.drop(point)
            lists.turn()
            #expect(lists.model.moves == [LazyReorderMove(itemID: 5, groupID: 1, nextItemID: next)], "\(name)")
            let row = try #require(lists.state.rowRecords[5]?.row, "\(name): not seen")
            #expect(row.group == 1 && row.frame.height == 40 && row.frame.minY >= -0.6 && row.frame.maxY <= 400.6, "\(name): \(row.frame), line \(line)")
            #expect((HiddenWindowLists.area(of: .red, in: lists.renderedImage())?.height ?? 0) >= 39, "\(name): it is drawn")
            // At the line, or at the edge it was beyond.
            let wanted = isAtLowerEdge ? min(edge, 360) : max(edge, 0)
            #expect(abs(row.frame.minY - wanted) <= 0.6, "\(name): \(row.frame), the line was at \(edge), \(oldScrollOffset) to \(scrollOffsets(lists)[1])")
            let now = rows(lists, in: 0), shift: CGFloat = isGone ? 0 : -40
            #expect(old.filter { $0.key != 5 }.allSatisfy { id, frame in now[id].map { abs($0.minY - frame.minY - shift) < 0.6 } ?? (frame.maxY + shift <= 0) }, "\(name): its old list")
            lists.waitUntilStill(10)
            #expect(lists.state.rowRecords[5]?.row?.frame == row.frame && lists.state.line == nil, "\(name): nothing moves later")
        }
    }

    /// A row whose text wraps: 40 high in the wide list and 80 in the narrow one.
    private struct Wrapping: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let width = proposal.width ?? 240
            return CGSize(width: width, height: width < 200 ? 80 : 40)
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
        }
    }

    private struct WrappingBoard: View {
        let model: ListModel
        let state: DragState<Int, Int>

        var body: some View {
            HStack(spacing: 20) {
                ForEach(model.groups) { group in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            LazyReorderForEach(group.items, in: group.id) { item in
                                if item.id == 5 { Wrapping { Color(red: 1, green: 0, blue: 0) } } else { Color.white.frame(height: item.height) }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .frame(width: group.id == 0 ? 240 : 140)
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); $0.apply(to: &model.groups, items: \.items) }, preview: nil, state: state
            ))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Its height in the other list is known only once its row is built there, which may be after the list has scrolled to it.
    /// The list moves by the least that shows all of it, in the first frame.
    @Test(arguments: [true, false], [true, false]) func aRowOfAnotherHeightInTheOtherListIsSeenWhole(isAtLowerEdge: Bool, isToNarrow: Bool) throws {
        var unbuilt = 0, built = 0
        for shift in stride(from: CGFloat(0), to: 40, by: 3) {
            let own = [Item(id: 5)], wide = (100..<160).map { Item(id: $0) }, narrow = (200..<260).map { Item(id: $0) }
            let model = ListModel([ItemGroup(id: 0, items: (isToNarrow ? own : []) + wide), ItemGroup(id: 1, items: (isToNarrow ? [] : own) + narrow)])
            let state = DragState<Int, Int>(), y: CGFloat = isAtLowerEdge ? 397 : 3, point = isToNarrow ? right(y) : left(y), list = isToNarrow ? 1 : 0
            let lists = HiddenWindowLists(model, state, HiddenWindowLists.DropAnswers(), AnyView(WrappingBoard(model: model, state: state)))
            defer { lists.close() }
            lists.scroll(list, to: 800 + shift)
            lists.hold(from: isToNarrow ? start : right(20), at: point)
            #expect(state.heldItemID == 5 && state.line?.minX == (isToNarrow ? 260 : 0))
            lists.drop(point)
            // The first look at the new order: is the row there before the list has scrolled?
            lists.view.layoutSubtreeIfNeeded()
            let first = state.rowRecords[5]?.row?.group == list ? state.rowRecords[5]?.row?.frame : nil, before = scrollOffsets(lists)[list]
            if first == nil { unbuilt += 1 } else { built += 1 }
            // Where the list stands at the end of each turn, when it is drawn.
            var drawn: [CGFloat] = []
            let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, true, .max) { _, _ in
                MainActor.assumeIsolated { drawn.append(scrollOffsets(lists)[list]) }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
            defer { CFRunLoopObserverInvalidate(observer) }
            lists.turn()
            let row = try #require(state.rowRecords[5]?.row, "\(shift): not seen"), high: CGFloat = isToNarrow ? 80 : 40, scrollOffset = scrollOffsets(lists)[list]
            #expect(model.moves.count == 1 && row.group == list && row.frame.height == high)
            if let first, first.minY >= 0, first.maxY <= 400 {
                #expect(scrollOffset == before && row.frame == first, "\(shift): it was in sight")
            } else {
                #expect(abs(isAtLowerEdge ? row.frame.maxY - 400 : row.frame.minY) <= 0.6, "\(shift): \(row.frame), \(first == nil ? "not built" : "built") at first")
            }
            #expect((HiddenWindowLists.area(of: .red, in: lists.renderedImage())?.height ?? 0) >= high - 1, "\(shift): it is drawn")
            lists.waitUntilStill(10)
            #expect(state.rowRecords[5]?.row?.frame == row.frame, "\(shift): nothing moves later")
            #expect(!drawn.isEmpty && drawn.allSatisfy { $0 == scrollOffset }, "\(shift): no other place is drawn: \(drawn)")
        }
        #expect(built > 0 && unbuilt > 0, "built \(built), not built \(unbuilt)")
    }

    /// The pulse is around the row as it is in the other list: narrower, higher, and where the list has scrolled to for it.
    @Test(arguments: [397, 210, 3] as [CGFloat]) func thePulseIsAroundTheRowInTheOtherList(y: CGFloat) async throws {
        let model = ListModel([ItemGroup(id: 0, items: [Item(id: 5)] + (100..<160).map { Item(id: $0) }), ItemGroup(id: 1, items: (200..<260).map { Item(id: $0) })])
        let state = DragState<Int, Int>()
        let lists = HiddenWindowLists(model, state, HiddenWindowLists.DropAnswers(), AnyView(WrappingBoard(model: model, state: state)))
        defer { lists.close() }
        state.showsPulse = true
        lists.scroll(1, to: 813)
        lists.hold(from: start, at: right(y))
        lists.drop(right(y))
        lists.turn()
        try await lists.waitForDelayedWork("the pulse of the drop is shown") { state.overlay?.startedPulses.isEmpty == false }
        let pulse = try #require(state.overlay?.startedPulses.first), row = try #require(state.rowRecords[5]?.row)
        #expect(row.group == 1 && pulse.row == row.frame && pulse.row.minX == 260 && pulse.row.size == CGSize(width: 140, height: 80))
        #expect(pulse.row.minY >= -0.6 && pulse.row.maxY <= 400.6 && pulse.area == CGRect(x: 260, y: 0, width: 140, height: 400))
        #expect(state.overlay?.startedPulses.count == 1)
    }

    /// The app puts it at the far end of the other list, where no row is built.
    @Test func noPulseWhenTheRowInTheOtherListIsNotBuilt() async throws {
        let lists = makeLists()
        defer { lists.close() }
        lists.state.showsPulse = true
        lists.hold(from: start, at: right(200))
        lists.state.drop(at: right(200)) { move in
            lists.model.moves.append(move)
            var groups = lists.model.groups
            groups[1].items.append(groups[0].items.removeFirst())
            lists.model.groups = groups
        }
        lists.turn()
        #expect(lists.model.moves.count == 1 && lists.order[1].last == 5 && lists.state.rowRecords[5]?.row?.group != 1)
        // The next drop, to a row that is built, does show one. It is put off after the first one's, so that one would
        // be there by then too.
        lists.waitUntilStill()
        let next = lists.order[0][0]
        lists.hold(from: start, at: right(200))
        lists.drop(right(200))
        lists.turn()
        try await lists.waitForDelayedWork("the pulse of the second drop is shown") { lists.state.overlay?.startedPulses.isEmpty == false }
        #expect(lists.state.rowRecords[next]?.row?.group == 1)
        #expect(lists.state.overlay?.startedPulses.map(\.row) == [lists.state.rowRecords[next]?.row?.frame].compactMap(\.self))
    }

    /// The same while its old row is still there: SwiftUI may take that down later. It is told to the state alone.
    @Test(arguments: [false, true]) func noPulseAroundTheOldRowOfAnItemInAnotherList(isBuilt: Bool) async throws {
        struct PlainItem: Identifiable { let id: Int }
        let state = DragState<Int, Int>(), stage = DragOverlayView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        state.overlay = stage
        state.showsPulse = true
        state.updateGroupOrder([0, 1])
        func note(_ lists: [[Int]]) { for (group, ids) in lists.enumerated() { state.updateItems(GroupItems(ids.map(PlainItem.init)), for: group) } }
        func row(_ id: Int, _ group: Int, _ y: CGFloat) -> RowRecord<Int, Int> {
            let record = RowRecord<Int, Int>(), x: CGFloat = group == 0 ? 0 : 260
            if let items = state.groupRecords[group] { record.moveToGroup(group, items) }
            state.appeared(id, record)
            state.placed(RowFrame(id: id, group: group, frame: CGRect(x: x, y: y, width: 140, height: 40), viewport: CGRect(x: x, y: 0, width: 140, height: 400)), record)
            return record
        }
        note([[5, 1], [2]])
        let records = [row(5, 0, 0), row(1, 0, 40), row(2, 1, 0)]
        for _ in 0..<2 { state.drag(from: CGPoint(x: 20, y: 20), to: right(4), takesPicture: true) }
        #expect(state.heldItemID == 5 && state.line?.minX == 260)
        var moves = 0
        state.drop(at: right(4)) { _ in
            moves += 1
            note([[1], [5, 2]])
            state.updateRowsThatChangedGroup()
        }
        let new = isBuilt ? row(5, 1, 0) : nil
        func turn() { CFRunLoopRunInMode(.defaultMode, 0, false) }
        turn()
        // Nothing tells that no pulse comes, so this is its time: the library puts one off by 8 ms.
        try await Task.sleep(for: .milliseconds(100))
        // On a busy Mac it starts later.
        if isBuilt { try await sleepUntil("the pulse of the new row is shown", interval: .milliseconds(10), snapshot: { stage.startedPulses.count }, condition: { !stage.startedPulses.isEmpty }) }
        #expect(moves == 1 && records[0].isItemMissing && (new == nil ? state.rowRecords[5] === records[0] : state.rowRecords[5] === new))
        #expect(stage.startedPulses.map(\.row) == (isBuilt ? [CGRect(x: 260, y: 0, width: 140, height: 40)] : []))
    }

    /// The app shows it taller or lower in the other list, as if its text wrapped there: the list moves by the least that shows the row
    /// as it is now. In its own list it does not, see `ChangedHeightDropTests`.
    @Test(arguments: [(40, 200), (40, 60), (160, 40), (40, 40)] as [(CGFloat, CGFloat)], [350, 397] as [CGFloat])
    func anItemThatGrowsByTheDropIsSeenWhole(heights: (before: CGFloat, after: CGFloat), y: CGFloat) {
        let model = ListModel([ItemGroup(id: 0, items: [Item(id: 5, height: heights.before)] + (100..<160).map { Item(id: $0) }), ItemGroup(id: 1, items: (200..<260).map { Item(id: $0) })])
        let state = DragState<Int, Int>(), dropAnswers = HiddenWindowLists.DropAnswers()
        let lists = HiddenWindowLists(model, state, dropAnswers, AnyView(HiddenWindowLists.Board(model: model, state: state, kind: .plain, dropAnswers: dropAnswers)))
        defer { lists.close() }
        lists.hold(from: start, at: right(y))
        state.drop(at: right(y)) { move in
            var groups = model.groups
            model.moves.append(move)
            move.apply(to: &groups, items: \.items)
            for groupIndex in groups.indices { for item in groups[groupIndex].items.indices where groups[groupIndex].items[item].id == 5 { groups[groupIndex].items[item].height = heights.after } }
            model.groups = groups
        }
        lists.turn()
        // The first place is at 360, where a row of 40 just fits. The second one is at 400, out of sight: that row
        // is not built yet, and nobody knows its new height before the list has moved to it.
        let row = lists.state.rowRecords[5]?.row?.frame
        let top: CGFloat = y == 350 ? 360 : 400, place = y == 350 ? heights.after - 40 : heights.after
        #expect(model.moves.count == 1 && scrollOffsets(lists) == [0, place] && row?.height == heights.after)
        #expect(row?.minY == top - place, "\(String(describing: row))")
        lists.waitUntilStill(10)
        #expect(scrollOffsets(lists) == [0, place] && lists.state.rowRecords[5]?.row?.frame == row, "nothing moves later")
    }

    /// Away from the edges there is nothing to scroll for.
    @Test(arguments: [false, true]) func aDropInsideTheOtherListScrollsNothing(isMixed: Bool) {
        for y in stride(from: 60.0, through: 300, by: 24) {
            let lists = makeLists(height: isMixed ? mixed : { _ in 40 })
            defer { lists.close() }
            lists.scroll(1, to: 700)
            lists.hold(from: start, at: right(y))
            let above = rows(lists, in: 1).filter { $0.value.maxY <= (lists.state.line?.midY ?? 0) + 1 }
            lists.drop(right(y))
            lists.turn()
            guard let row = lists.state.rowRecords[5]?.row?.frame else { Issue.record("\(y): not seen"); continue }
            guard row.minY >= 0, row.maxY <= 400 else { continue }
            #expect(above.count > 0 && above.allSatisfy { id, frame in lists.state.rowRecords[id]?.row.map { abs($0.frame.minY - frame.minY) < 0.6 } ?? false }, "\(y)")
        }
    }

    // MARK: Lists that refuse, and lists that go

    @Test func aListThatRefusesScrollsAllTheSame() throws {
        let lists = makeLists()
        defer { lists.close() }
        lists.dropAnswers.refusing = [1]
        lists.hold(from: start, at: right(397))
        var shown = 0
        try runEdgeScroll(lists, frames: 4_000) { if lists.state.line != nil || lists.state.highlight != nil { shown += 1 } }
        #expect(scrollOffsets(lists) == [0, 60 * 40 - 400] && shown == 0 && lists.dropAnswers.asked == ["5 in 1"])
        lists.hold(from: start, at: right(3))
        try runEdgeScroll(lists, frames: 4_000)
        #expect(scrollOffsets(lists) == [0, 0] && lists.dropAnswers.asked == ["5 in 1"])
        lists.drop(right(3))
        #expect(lists.model.moves.isEmpty && lists.order[0].first == 5)
    }

    /// Its own list with it goes away while the other one scrolls: it is let go, and nothing scrolls on.
    @Test func theItemIsLetGoWhenItsOwnListIsTakenAwayWhileTheOtherScrolls() async throws {
        let lists = makeLists()
        defer { lists.close() }
        lists.hold(from: start, at: right(397))
        try runEdgeScroll(lists, frames: 60)
        #expect(try edges(lists).isRunning && scrollOffsets(lists)[1] > 20)
        lists.model.groups.removeFirst()
        lists.waitUntilStill()
        try await lists.waitForDelayedWork("the item is let go with its list") { lists.state.heldItemID == nil }
        #expect(try lists.state.heldItemID == nil && !edges(lists).isRunning && lists.state.line == nil)
        lists.drop(right(397))
        #expect(lists.model.moves.isEmpty)
    }

    /// The other one goes while it scrolls. The item is still held, and its own list goes on as before.
    @Test func theOwnListKeepsScrollingWhenTheOtherListIsTakenAway() throws {
        let lists = makeLists()
        defer { lists.close() }
        lists.hold(from: start, at: right(397))
        try runEdgeScroll(lists, frames: 60)
        lists.model.groups.removeLast()
        lists.waitUntilStill()
        lists.hold(from: start, at: right(397))
        try runEdgeScroll(lists, frames: 3)
        #expect(try lists.state.heldItemID == 5 && !edges(lists).isRunning && lists.state.line == nil)
        lists.hold(from: start, at: left(397))
        try runEdgeScroll(lists, frames: 60)
        #expect(scrollOffsets(lists)[0] > 20 && lists.state.line?.minX == 0)
    }

    enum Change: CaseIterable { case removed, inserted }

    /// Another list comes under a pointer that stands still: the one under it is taken away, or one is put in before it.
    /// It scrolls at its edge, or is painted as a whole, with no movement.
    @Test(arguments: Change.allCases, [false, true]) func aListThatComesUnderAStillPointerIsKnown(change: Change, isEmpty: Bool) async throws {
        func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100 + $0) }) }
        let next = makeGroup(change == .removed ? 2 : 3, isEmpty ? 0 : 60)
        let model = ListModel([ItemGroup(id: 0, items: [Item(id: 5)] + makeGroup(1, 60).items), makeGroup(2, 60)])
        if change == .removed { model.groups = [model.groups[0], makeGroup(4, 60), next] }
        let state = DragState<Int, Int>(), dropAnswers = HiddenWindowLists.DropAnswers()
        let lists = HiddenWindowLists(model, state, dropAnswers, AnyView(HiddenWindowLists.Board(model: model, state: state, kind: .plain, dropAnswers: dropAnswers)))
        defer { lists.close() }
        lists.hold(from: start, at: right(397))
        // A press looks once more a moment later, with no movement either: that is over before anything changes.
        try await lists.runDelayedWork()
        try runEdgeScroll(lists, frames: 30)
        #expect(try edges(lists).isRunning && scrollOffsets(lists)[1] > 5)
        if change == .removed { model.groups.remove(at: 1) } else { model.groups.insert(next, at: 1) }
        // No movement from here on.
        if isEmpty {
            try await lists.waitForDelayedWork("all of the empty list that came under the pointer is painted") { state.highlight == CGRect(x: 260, y: 0, width: 140, height: 400) }
            #expect(state.highlight == CGRect(x: 260, y: 0, width: 140, height: 400) && state.line == nil, "\(String(describing: state.highlight))")
            try runEdgeScroll(lists, frames: 40)
            #expect(try !edges(lists).isRunning)
        } else {
            try await lists.waitForDelayedWork("the line is in the list that came under the pointer, and that list is known") {
                state.line?.minX == 260 && (try? edges(lists).scrolledList) != nil && state.rowRecords[next.items[0].id]?.row?.frame.minX == 260
            }
            try await lists.runDelayedWork()
            let before = scrollOffsets(lists)
            try runEdgeScroll(lists, frames: 60)
            #expect(scrollOffsets(lists)[1] > before[1] + 20 && state.line?.minX == 260, "\(before) to \(scrollOffsets(lists))")
            #expect(scrollOffsets(lists)[0] == before[0] && scrollOffsets(lists).last == (change == .removed ? scrollOffsets(lists)[1] : before.last), "only that one")
        }
        #expect(state.heldItemID == 5)
        lists.drop(right(397))
        #expect(model.moves.map(\.groupID) == [next.id])
    }

    /// Between the lists there is none to know: rows that move there are no reason to look for one again and again.
    @Test func rowsThatMoveWhileThePointerIsBetweenTheListsCostOneSearch() async throws {
        let lists = makeLists()
        defer { lists.close() }
        lists.hold(from: start, at: CGPoint(x: 250, y: 200))
        try await lists.runDelayedWork()
        let edges = try edges(lists), before = edges.searchCount, turns = 10
        for turn in 1...turns {
            lists.scrollViews[1].contentView.scroll(to: CGPoint(x: 0, y: CGFloat(turn) * 30))
            lists.scrollViews[1].reflectScrolledClipView(lists.scrollViews[1].contentView)
            try await lists.runDelayedWork()
        }
        #expect(scrollOffsets(lists)[1] == 300 && edges.searchCount - before <= turns * 2, "\(edges.searchCount - before)")
        // Over a list there is none at all.
        lists.hold(from: start, at: right(200))
        try await lists.runDelayedWork()
        let known = edges.searchCount
        for turn in 1...turns { lists.scroll(1, to: 300 + CGFloat(turn) * 30); try await lists.runDelayedWork() }
        #expect(edges.searchCount == known)
    }

    // MARK: An empty list

    /// In its margin too, where the empty group itself says nothing of the pointer.
    @Test(arguments: [3, 397] as [CGFloat]) func theMarginOfAnEmptyListTakesTheItem(y: CGFloat) throws {
        let lists = HiddenWindowLists([[5, 1], []], .margins)
        defer { lists.close() }
        lists.hold(from: CGPoint(x: 20, y: 30), at: right(y))
        #expect(lists.state.heldItemID == 5 && lists.state.highlight == CGRect(x: 260, y: 0, width: 140, height: 400) && lists.state.line == nil)
        #expect(try !edges(lists).isRunning)
        lists.drop(right(y))
        lists.turn()
        #expect(lists.order == [[1], [5]] && lists.state.rowRecords[5]?.row?.frame == CGRect(x: 260, y: 10, width: 140, height: 40))
    }
}
