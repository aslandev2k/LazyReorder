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
    private func board(_ kind: ShownBoard.Kind = .plain, height: @escaping (Int) -> CGFloat = { _ in 40 }) -> ShownBoard {
        func items(_ ids: Range<Int>) -> [Item] { ids.map { Item(id: $0, height: height($0)) } }
        let model = Model([Part(id: 0, items: [Item(id: 5)] + items(100..<160)), Part(id: 1, items: items(200..<260))])
        let state = DragState<Int, Int>(), rule = ShownBoard.Rule()
        return ShownBoard(model, state, rule, AnyView(ShownBoard.Board(model: model, state: state, kind: kind, rule: rule)))
    }
    private let mixed: (Int) -> CGFloat = { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] }

    private func edges(_ board: ShownBoard) throws -> EdgeScroller { try #require(board.state.stage).edges }
    private func places(_ board: ShownBoard) -> [CGFloat] { board.scrollers.map { $0.contentView.bounds.minY } }
    private func rows(_ board: ShownBoard, in group: Int) -> [Int: CGRect] {
        board.state.links.compactMapValues { $0.row?.group == group ? $0.row?.frame : nil }.filter { $0.value.maxY > 0 && $0.value.minY < 400 }
    }

    /// - Returns: how many steps there were.
    @discardableResult private func scroll(_ board: ShownBoard, frames: Int, seen: () -> Void = {}) throws -> Int {
        let edges = try edges(board)
        var steps = 0
        while steps < frames, edges.isRunning {
            edges.step(seconds: 1 / 120)
            board.turn()
            seen()
            steps += 1
        }
        return steps
    }

    // MARK: Which list

    /// To the other list, back to its own, between them, and to the other one again.
    @Test func onlyTheListUnderThePointerScrollsAndTheOtherStands() throws {
        let board = board()
        defer { board.close() }
        var first: [CGFloat] = []
        for (point, list, isDown) in [(right(397), 1, true), (left(397), 0, true), (right(3), 1, false), (left(3), 0, false), (right(397), 1, true)] {
            let before = places(board)
            board.drag(start, point)
            #expect(try edges(board).isRunning, "\(point)")
            try scroll(board, frames: 1)
            // Not at the speed the last one had.
            first.append(abs(places(board)[list] - before[list]))
            var wrong = 0
            try scroll(board, frames: 80) { if board.state.line?.minX != (list == 0 ? 0 : 260) { wrong += 1 } }
            let after = places(board)
            #expect(isDown ? after[list] > before[list] + 40 : after[list] < before[list] - 40, "\(point): \(before) to \(after)")
            #expect(after[1 - list] == before[1 - list] && wrong == 0, "\(point): \(before) to \(after)")
            // Between the lists nothing scrolls.
            board.drag(start, CGPoint(x: 250, y: point.y))
            try scroll(board, frames: 3)
            #expect(try !edges(board).isRunning && places(board) == after && board.state.line == nil)
        }
        #expect((first.max() ?? 99) < 4, "\(first)")
        // Straight from one edge to the other one: it goes on in the other list, from a slow start.
        board.drag(start, left(397))
        try scroll(board, frames: 60)
        let before = places(board)
        board.drag(start, right(397))
        try scroll(board, frames: 1)
        #expect(places(board)[0] == before[0] && places(board)[1] - before[1] < 4)
        try scroll(board, frames: 60)
        #expect(places(board)[0] == before[0] && places(board)[1] > before[1] + 20 && board.model.moves.isEmpty)
        board.drop(CGPoint(x: 250, y: 200))
        #expect(try !edges(board).isRunning && board.model.moves.isEmpty)
    }

    @Test func theOtherListScrollsToItsVeryEndAndTakesTheItemThere() throws {
        let board = board()
        defer { board.close() }
        board.drag(start, right(397))
        let steps = try scroll(board, frames: 4_000)
        #expect(steps < 4_000 && places(board) == [0, 60 * 40 - 400])
        board.drop(right(397))
        board.turn()
        #expect(board.model.moves == [LazyReorderMove(item: 5, group: 1, before: nil)] && places(board)[0] == 0)
        #expect(board.state.links[5]?.row?.frame == CGRect(x: 260, y: 360, width: 140, height: 40))
        #expect(ShownBoard.area(.red, in: board.picture()) == CGRect(x: 260, y: 360, width: 140, height: 40))
    }

    // MARK: Drops at an edge

    /// The item is seen in the first frame, whole, and nothing moves after that. What is seen of its old list stays where it is.
    @Test(arguments: [true, false], [false, true]) func aDropAtAnEdgeOfTheOtherListIsSeenAtOnce(isLow: Bool, isMixed: Bool) throws {
        for (isGone, frames) in [false, true].flatMap({ isGone in stride(from: 40, through: 140, by: 9).map { (isGone, $0) } }) {
            let board = board(height: isMixed ? mixed : { _ in 40 }), name = "\(frames) frames, \(isGone ? "scrolled away" : "in view")", point = right(isLow ? 397 : 3)
            defer { board.close() }
            if !isLow { board.scroll(1, to: 1_200) }
            board.drag(start, point)
            // The wheel over its own list.
            if isGone {
                board.scroll(0, to: 900)
                board.settle()
                #expect(board.state.links[5] == nil && board.state.held == 5)
            }
            try scroll(board, frames: frames)
            board.drag(start, point)
            let old = rows(board, in: 0), oldPlace = places(board)[1], line = try #require(board.state.line, "\(name)")
            #expect(isLow ? oldPlace > 10 : oldPlace < 1_190)
            // The rows right above and below the line that is seen. One of them may not be built.
            let there = rows(board, in: 1), order = board.order[1]
            let above = there.filter { $0.value.midY <= point.y }.max { $0.value.minY < $1.value.minY }, below = there.filter { $0.value.midY > point.y }.min { $0.value.minY < $1.value.minY }
            let next = try above.map { order[try #require(order.firstIndex(of: $0.key)) + 1] } ?? #require(below).key
            let edge = try #require(above?.value.maxY ?? below?.value.minY)
            #expect(below == nil || below?.key == next, "\(name)")
            #expect(abs(line.midY - min(max(edge, 1), 399)) < 0.1 && line.minX == 260, "\(name): \(line), \(edge)")
            board.drop(point)
            board.turn()
            #expect(board.model.moves == [LazyReorderMove(item: 5, group: 1, before: next)], "\(name)")
            let row = try #require(board.state.links[5]?.row, "\(name): not seen")
            #expect(row.group == 1 && row.frame.height == 40 && row.frame.minY >= -0.6 && row.frame.maxY <= 400.6, "\(name): \(row.frame), line \(line)")
            #expect((ShownBoard.area(.red, in: board.picture())?.height ?? 0) >= 39, "\(name): it is drawn")
            // At the line, or at the edge it was beyond.
            let wanted = isLow ? min(edge, 360) : max(edge, 0)
            #expect(abs(row.frame.minY - wanted) <= 0.6, "\(name): \(row.frame), the line was at \(edge), \(oldPlace) to \(places(board)[1])")
            let now = rows(board, in: 0), way: CGFloat = isGone ? 0 : -40
            #expect(old.filter { $0.key != 5 }.allSatisfy { id, frame in now[id].map { abs($0.minY - frame.minY - way) < 0.6 } ?? (frame.maxY + way <= 0) }, "\(name): its old list")
            board.settle(10)
            #expect(board.state.links[5]?.row?.frame == row.frame && board.state.line == nil, "\(name): nothing moves later")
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
        let model: Model
        let state: DragState<Int, Int>

        var body: some View {
            HStack(spacing: 20) {
                ForEach(model.parts) { part in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            LazyReorderForEach(part.items, in: part.id) { item in
                                if item.id == 5 { Wrapping { Color(red: 1, green: 0, blue: 0) } } else { Color.white.frame(height: item.height) }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .frame(width: part.id == 0 ? 240 : 140)
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groups: model.parts.map(\.id), pulse: false, move: { model.moves.append($0); $0.apply(to: &model.parts, items: \.items) }, picture: nil, state: state
            ))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Its height in the other list is known only once its row is built there, which may be after the list has scrolled to it.
    /// The list moves by the least that shows all of it, in the first frame.
    @Test(arguments: [true, false], [true, false]) func aRowOfAnotherHeightInTheOtherListIsSeenWhole(isLow: Bool, isToNarrow: Bool) throws {
        var unbuilt = 0, built = 0
        for shift in stride(from: CGFloat(0), to: 40, by: 3) {
            let own = [Item(id: 5)], wide = (100..<160).map { Item(id: $0) }, narrow = (200..<260).map { Item(id: $0) }
            let model = Model([Part(id: 0, items: (isToNarrow ? own : []) + wide), Part(id: 1, items: (isToNarrow ? [] : own) + narrow)])
            let state = DragState<Int, Int>(), y: CGFloat = isLow ? 397 : 3, point = isToNarrow ? right(y) : left(y), list = isToNarrow ? 1 : 0
            let board = ShownBoard(model, state, ShownBoard.Rule(), AnyView(WrappingBoard(model: model, state: state)))
            defer { board.close() }
            board.scroll(list, to: 800 + shift)
            board.drag(isToNarrow ? start : right(20), point)
            #expect(state.held == 5 && state.line?.minX == (isToNarrow ? 260 : 0))
            board.drop(point)
            // The first look at the new order: is the row there before the list has scrolled?
            board.view.layoutSubtreeIfNeeded()
            let first = state.links[5]?.row?.group == list ? state.links[5]?.row?.frame : nil, before = places(board)[list]
            if first == nil { unbuilt += 1 } else { built += 1 }
            // Where the list stands at the end of each turn, when it is drawn.
            var drawn: [CGFloat] = []
            let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, true, .max) { _, _ in
                MainActor.assumeIsolated { drawn.append(places(board)[list]) }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
            defer { CFRunLoopObserverInvalidate(observer) }
            board.turn()
            let row = try #require(state.links[5]?.row, "\(shift): not seen"), high: CGFloat = isToNarrow ? 80 : 40, place = places(board)[list]
            #expect(model.moves.count == 1 && row.group == list && row.frame.height == high)
            if let first, first.minY >= 0, first.maxY <= 400 {
                #expect(place == before && row.frame == first, "\(shift): it was in sight")
            } else {
                #expect(abs(isLow ? row.frame.maxY - 400 : row.frame.minY) <= 0.6, "\(shift): \(row.frame), \(first == nil ? "not built" : "built") at first")
            }
            #expect((ShownBoard.area(.red, in: board.picture())?.height ?? 0) >= high - 1, "\(shift): it is drawn")
            board.settle(10)
            #expect(state.links[5]?.row?.frame == row.frame, "\(shift): nothing moves later")
            #expect(!drawn.isEmpty && drawn.allSatisfy { $0 == place }, "\(shift): no other place is drawn: \(drawn)")
        }
        #expect(built > 0 && unbuilt > 0, "built \(built), not built \(unbuilt)")
    }

    /// The pulse is around the row as it is in the other list: narrower, higher, and where the list has scrolled to for it.
    @Test(arguments: [397, 210, 3] as [CGFloat]) func thePulseIsAroundTheRowInTheOtherList(y: CGFloat) async throws {
        let model = Model([Part(id: 0, items: [Item(id: 5)] + (100..<160).map { Item(id: $0) }), Part(id: 1, items: (200..<260).map { Item(id: $0) })])
        let state = DragState<Int, Int>()
        let board = ShownBoard(model, state, ShownBoard.Rule(), AnyView(WrappingBoard(model: model, state: state)))
        defer { board.close() }
        state.showsPulse = true
        board.scroll(1, to: 813)
        board.drag(start, right(y))
        board.drop(right(y))
        board.turn()
        try await board.wait("the pulse of the drop is shown") { state.stage?.pulses.isEmpty == false }
        let pulse = try #require(state.stage?.pulses.first), row = try #require(state.links[5]?.row)
        #expect(row.group == 1 && pulse.row == row.frame && pulse.row.minX == 260 && pulse.row.size == CGSize(width: 140, height: 80))
        #expect(pulse.row.minY >= -0.6 && pulse.row.maxY <= 400.6 && pulse.area == CGRect(x: 260, y: 0, width: 140, height: 400))
        #expect(state.stage?.pulses.count == 1)
    }

    /// The app puts it at the far end of the other list, where no row is built.
    @Test func noPulseWhenTheRowInTheOtherListIsNotBuilt() async throws {
        let board = board()
        defer { board.close() }
        board.state.showsPulse = true
        board.drag(start, right(200))
        board.state.drop(at: right(200)) { move in
            board.model.moves.append(move)
            var parts = board.model.parts
            parts[1].items.append(parts[0].items.removeFirst())
            board.model.parts = parts
        }
        board.turn()
        #expect(board.model.moves.count == 1 && board.order[1].last == 5 && board.state.links[5]?.row?.group != 1)
        // The next drop, to a row that is built, does show one. It is put off after the first one's, so that one would
        // be there by then too.
        board.settle()
        let next = board.order[0][0]
        board.drag(start, right(200))
        board.drop(right(200))
        board.turn()
        try await board.wait("the pulse of the second drop is shown") { board.state.stage?.pulses.isEmpty == false }
        #expect(board.state.links[next]?.row?.group == 1)
        #expect(board.state.stage?.pulses.map(\.row) == [board.state.links[next]?.row?.frame].compactMap(\.self))
    }

    /// The same while its old row is still there: SwiftUI may take that down later. It is told to the state alone.
    @Test(arguments: [false, true]) func noPulseAroundTheOldRowOfAnItemInAnotherList(isBuilt: Bool) async throws {
        struct Thing: Identifiable { let id: Int }
        let state = DragState<Int, Int>(), stage = StageView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        state.stage = stage
        state.showsPulse = true
        state.note(order: [0, 1])
        func note(_ lists: [[Int]]) { for (group, ids) in lists.enumerated() { state.note(GroupItems(ids.map(Thing.init)), for: group) } }
        func row(_ id: Int, _ group: Int, _ y: CGFloat) -> RowLink<Int, Int> {
            let link = RowLink<Int, Int>(), x: CGFloat = group == 0 ? 0 : 260
            if let items = state.groups[group] { link.enter(group, items) }
            state.appeared(id, link)
            state.placed(RowFrame(id: id, group: group, frame: CGRect(x: x, y: y, width: 140, height: 40), visible: CGRect(x: x, y: 0, width: 140, height: 400)), link)
            return link
        }
        note([[5, 1], [2]])
        let links = [row(5, 0, 0), row(1, 0, 40), row(2, 1, 0)]
        for _ in 0..<2 { state.drag(from: CGPoint(x: 20, y: 20), to: right(4), takesPicture: true) }
        #expect(state.held == 5 && state.line?.minX == 260)
        var moves = 0
        state.drop(at: right(4)) { _ in
            moves += 1
            note([[1], [5, 2]])
            state.follow()
        }
        let new = isBuilt ? row(5, 1, 0) : nil
        func turn() { CFRunLoopRunInMode(.defaultMode, 0, false) }
        turn()
        // Nothing tells that no pulse comes, so this is its time: the library puts one off by 8 ms.
        try await Task.sleep(for: .milliseconds(100))
        // On a busy Mac it starts later.
        if isBuilt { try await sleepUntil("the pulse of the new row is shown", every: .milliseconds(10), seen: { stage.pulses.count }, isSo: { !stage.pulses.isEmpty }) }
        #expect(moves == 1 && links[0].isLost && (new == nil ? state.links[5] === links[0] : state.links[5] === new))
        #expect(stage.pulses.map(\.row) == (isBuilt ? [CGRect(x: 260, y: 0, width: 140, height: 40)] : []))
    }

    /// The app shows it taller or lower in the other list, as if its text wrapped there: the list moves by the least that shows the row
    /// as it is now. In its own list it does not, see `ChangedHeightDropTests`.
    @Test(arguments: [(40, 200), (40, 60), (160, 40), (40, 40)] as [(CGFloat, CGFloat)], [350, 397] as [CGFloat])
    func anItemThatGrowsByTheDropIsSeenWhole(heights: (before: CGFloat, after: CGFloat), y: CGFloat) {
        let model = Model([Part(id: 0, items: [Item(id: 5, height: heights.before)] + (100..<160).map { Item(id: $0) }), Part(id: 1, items: (200..<260).map { Item(id: $0) })])
        let state = DragState<Int, Int>(), rule = ShownBoard.Rule()
        let board = ShownBoard(model, state, rule, AnyView(ShownBoard.Board(model: model, state: state, kind: .plain, rule: rule)))
        defer { board.close() }
        board.drag(start, right(y))
        state.drop(at: right(y)) { move in
            var parts = model.parts
            model.moves.append(move)
            move.apply(to: &parts, items: \.items)
            for part in parts.indices { for item in parts[part].items.indices where parts[part].items[item].id == 5 { parts[part].items[item].height = heights.after } }
            model.parts = parts
        }
        board.turn()
        // The first place is at 360, where a row of 40 just fits. The second one is at 400, out of sight: that row
        // is not built yet, and nobody knows its new height before the list has moved to it.
        let row = board.state.links[5]?.row?.frame
        let top: CGFloat = y == 350 ? 360 : 400, place = y == 350 ? heights.after - 40 : heights.after
        #expect(model.moves.count == 1 && places(board) == [0, place] && row?.height == heights.after)
        #expect(row?.minY == top - place, "\(String(describing: row))")
        board.settle(10)
        #expect(places(board) == [0, place] && board.state.links[5]?.row?.frame == row, "nothing moves later")
    }

    /// Away from the edges there is nothing to scroll for.
    @Test(arguments: [false, true]) func aDropInsideTheOtherListScrollsNothing(isMixed: Bool) {
        for y in stride(from: 60.0, through: 300, by: 24) {
            let board = board(height: isMixed ? mixed : { _ in 40 })
            defer { board.close() }
            board.scroll(1, to: 700)
            board.drag(start, right(y))
            let above = rows(board, in: 1).filter { $0.value.maxY <= (board.state.line?.midY ?? 0) + 1 }
            board.drop(right(y))
            board.turn()
            guard let row = board.state.links[5]?.row?.frame else { Issue.record("\(y): not seen"); continue }
            guard row.minY >= 0, row.maxY <= 400 else { continue }
            #expect(above.count > 0 && above.allSatisfy { id, frame in board.state.links[id]?.row.map { abs($0.frame.minY - frame.minY) < 0.6 } ?? false }, "\(y)")
        }
    }

    // MARK: Lists that refuse, and lists that go

    @Test func aListThatRefusesScrollsAllTheSame() throws {
        let board = board()
        defer { board.close() }
        board.rule.refusing = [1]
        board.drag(start, right(397))
        var shown = 0
        try scroll(board, frames: 4_000) { if board.state.line != nil || board.state.area != nil { shown += 1 } }
        #expect(places(board) == [0, 60 * 40 - 400] && shown == 0 && board.rule.asked == ["5 in 1"])
        board.drag(start, right(3))
        try scroll(board, frames: 4_000)
        #expect(places(board) == [0, 0] && board.rule.asked == ["5 in 1"])
        board.drop(right(3))
        #expect(board.model.moves.isEmpty && board.order[0].first == 5)
    }

    /// Its own list with it goes away while the other one scrolls: it is let go, and nothing scrolls on.
    @Test func theOwnListIsTakenAwayWhileTheOtherOneScrolls() async throws {
        let board = board()
        defer { board.close() }
        board.drag(start, right(397))
        try scroll(board, frames: 60)
        #expect(try edges(board).isRunning && places(board)[1] > 20)
        board.model.parts.removeFirst()
        board.settle()
        try await board.wait("the item is let go with its list") { board.state.held == nil }
        #expect(try board.state.held == nil && !edges(board).isRunning && board.state.line == nil)
        board.drop(right(397))
        #expect(board.model.moves.isEmpty)
    }

    /// The other one goes while it scrolls. The item is still held, and its own list goes on as before.
    @Test func theOtherListIsTakenAwayWhileItScrolls() throws {
        let board = board()
        defer { board.close() }
        board.drag(start, right(397))
        try scroll(board, frames: 60)
        board.model.parts.removeLast()
        board.settle()
        board.drag(start, right(397))
        try scroll(board, frames: 3)
        #expect(try board.state.held == 5 && !edges(board).isRunning && board.state.line == nil)
        board.drag(start, left(397))
        try scroll(board, frames: 60)
        #expect(places(board)[0] > 20 && board.state.line?.minX == 0)
    }

    enum Change: CaseIterable { case removed, inserted }

    /// Another list comes under a pointer that stands still: the one under it is taken away, or one is put in before it.
    /// It scrolls at its edge, or is painted as a whole, with no movement.
    @Test(arguments: Change.allCases, [false, true]) func aListThatComesUnderAStillPointerIsKnown(change: Change, isEmpty: Bool) async throws {
        func part(_ id: Int, _ count: Int) -> Part { Part(id: id, items: (0..<count).map { Item(id: id * 100 + $0) }) }
        let next = part(change == .removed ? 2 : 3, isEmpty ? 0 : 60)
        let model = Model([Part(id: 0, items: [Item(id: 5)] + part(1, 60).items), part(2, 60)])
        if change == .removed { model.parts = [model.parts[0], part(4, 60), next] }
        let state = DragState<Int, Int>(), rule = ShownBoard.Rule()
        let board = ShownBoard(model, state, rule, AnyView(ShownBoard.Board(model: model, state: state, kind: .plain, rule: rule)))
        defer { board.close() }
        board.drag(start, right(397))
        // A press looks once more a moment later, with no movement either: that is over before anything changes.
        try await board.rest()
        try scroll(board, frames: 30)
        #expect(try edges(board).isRunning && places(board)[1] > 5)
        if change == .removed { model.parts.remove(at: 1) } else { model.parts.insert(next, at: 1) }
        // No movement from here on.
        if isEmpty {
            try await board.wait("all of the empty list that came under the pointer is painted") { state.area == CGRect(x: 260, y: 0, width: 140, height: 400) }
            #expect(state.area == CGRect(x: 260, y: 0, width: 140, height: 400) && state.line == nil, "\(String(describing: state.area))")
            try scroll(board, frames: 40)
            #expect(try !edges(board).isRunning)
        } else {
            try await board.wait("the line is in the list that came under the pointer, and that list is known") {
                state.line?.minX == 260 && (try? edges(board).stand) != nil && state.links[next.items[0].id]?.row?.frame.minX == 260
            }
            try await board.rest()
            let before = places(board)
            try scroll(board, frames: 60)
            #expect(places(board)[1] > before[1] + 20 && state.line?.minX == 260, "\(before) to \(places(board))")
            #expect(places(board)[0] == before[0] && places(board).last == (change == .removed ? places(board)[1] : before.last), "only that one")
        }
        #expect(state.held == 5)
        board.drop(right(397))
        #expect(model.moves.map(\.group) == [next.id])
    }

    /// Between the lists there is none to know: rows that move there are no reason to look for one again and again.
    @Test func rowsThatMoveWhileThePointerIsBetweenTheListsCostOneSearch() async throws {
        let board = board()
        defer { board.close() }
        board.drag(start, CGPoint(x: 250, y: 200))
        try await board.rest()
        let edges = try edges(board), before = edges.searches, turns = 10
        for turn in 1...turns {
            board.scrollers[1].contentView.scroll(to: CGPoint(x: 0, y: CGFloat(turn) * 30))
            board.scrollers[1].reflectScrolledClipView(board.scrollers[1].contentView)
            try await board.rest()
        }
        #expect(places(board)[1] == 300 && edges.searches - before <= turns * 2, "\(edges.searches - before)")
        // Over a list there is none at all.
        board.drag(start, right(200))
        try await board.rest()
        let known = edges.searches
        for turn in 1...turns { board.scroll(1, to: 300 + CGFloat(turn) * 30); try await board.rest() }
        #expect(edges.searches == known)
    }

    // MARK: An empty list

    /// In its margin too, where the empty group itself says nothing of the pointer.
    @Test(arguments: [3, 397] as [CGFloat]) func theMarginOfAnEmptyListTakesTheItem(y: CGFloat) throws {
        let board = ShownBoard([[5, 1], []], .margins)
        defer { board.close() }
        board.drag(CGPoint(x: 20, y: 30), right(y))
        #expect(board.state.held == 5 && board.state.area == CGRect(x: 260, y: 0, width: 140, height: 400) && board.state.line == nil)
        #expect(try !edges(board).isRunning)
        board.drop(right(y))
        board.turn()
        #expect(board.order == [[1], [5]] && board.state.links[5]?.row?.frame == CGRect(x: 260, y: 10, width: 140, height: 40))
    }
}
