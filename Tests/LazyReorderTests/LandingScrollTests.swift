import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

struct LandingScrollTests {
    private let visible = CGRect(x: 0, y: 0, width: 300, height: 400)
    private func way(_ y: CGFloat, _ height: CGFloat = 40, place: CGFloat? = nil, margin: CGFloat = 0) -> CGFloat {
        LandingScroll.way(
            item: CGRect(x: 0, y: y, width: 300, height: height), visible: visible, seen: visible.insetBy(dx: 0, dy: -margin), place: place
        )
    }

    @Test func nothingScrollsWhileEnoughOfTheItemIsSeen() {
        for y in [0, -32, 100, 360, 392] as [CGFloat] { #expect(way(y) == 0, "\(y)") }
        // All of a lower one.
        #expect(way(0, 5) == 0 && way(395, 5) == 0 && way(-1, 5) == -1)
        // One that is higher than the list.
        #expect(way(-492, 500) == 0 && way(392, 500) == 0)
    }

    @Test func elseItScrollsByTheLeastThatShowsAllOfIt() {
        #expect(way(-33) == -33 && way(-200) == -200)
        #expect(way(393) == 33 && way(500) == 140)
        // Its start.
        #expect(way(-600, 500) == -600 && way(400, 500) == 400)
    }

    @Test func anItemIsSeenInAMarginAndAScrollEndsWithoutIt() {
        #expect(way(-92, margin: 60) == 0 && way(452, margin: 60) == 0 && way(200, place: -60, margin: 60) == 260)
        #expect(way(-93, margin: 60) == -93 && way(453, margin: 60) == 93)
    }

    @Test func afterAJumpTheListIsPutWhereItStood() {
        // Seen where it is, and far from where it would stand.
        #expect(way(200, place: 150) == 50 && way(200, place: -32) == 232)
        #expect(way(200, 500, place: 390) == -190)
        // Out of sight where the list stood: on from there, to show all of it, or its start.
        #expect(way(200, place: -33) == 200 && way(100, place: 396) == -260)
        #expect(way(200, 500, place: 393) == 200)
    }

    private func jumped(
        _ shifts: [CGFloat], of rows: Int? = nil, line: CGFloat = -10, space: CGFloat = 8, moved: CGFloat = 100, came: CGFloat = 208
    ) -> Bool {
        LandingScroll.hasJumped(
            line: line, visible: visible, space: space, moved: moved, shifts: shifts, of: rows ?? shifts.count, left: 48, came: came
        )
    }

    @Test func theListJumpedWhenNoRowThatWasSeenStandsWhereAListThatStandsHasIt() {
        // Where it was, up by what left, down by what came, or both.
        for shift in [0, -48, 208, 160, 1, -49, 161] as [CGFloat] { #expect(!jumped([400, shift]), "\(shift)") }
        // Between those too.
        #expect(jumped([240, 260]) && jumped([-50, -200]) && jumped([2, 100, 158]) && jumped([84], came: 48))
        // All that were seen are gone. With none seen nothing can be told.
        #expect(jumped([], of: 3) && !jumped([], of: 0))
    }

    @Test func onlyAPlaceAtAnEdgeAndAListThatMovedItsOffsetCanHaveJumped() {
        for line in [-100, 0, 8, 392, 400, 500] as [CGFloat] { #expect(jumped([240], line: line), "\(line)") }
        for line in [10, 200, 390] as [CGFloat] { #expect(!jumped([240], line: line), "\(line)") }
        #expect(!jumped([240], line: 1, space: 0) && jumped([240], line: 0, space: 0))
        #expect(!jumped([240], moved: 0) && jumped([240], moved: -84))
    }

    @Test func theOrderSaysWhetherTheItemComesFromAbove() {
        // In one group, by where both are in it.
        #expect(LandingScroll.isFromAbove(item: (0, 2), place: (0, 3)) && !LandingScroll.isFromAbove(item: (0, 4), place: (0, 3)))
        // From another group, by the order of the two alone.
        #expect(LandingScroll.isFromAbove(item: (0, 400), place: (1, 3)) && !LandingScroll.isFromAbove(item: (1, 3), place: (0, 400)))
    }

    @Test(arguments: [0, 8] as [CGFloat]) func whereTheItemStartsInAListThatStands(space: CGFloat) {
        func stood(isAfter: Bool, isFromAbove: Bool) -> CGFloat {
            LandingScroll.stood(line: 100, height: 40, space: space, isAfter: isAfter, isFromAbove: isFromAbove)
        }
        // From above, the rows up to the place move up. A row's end is the line, or the start of the one after it.
        #expect(stood(isAfter: true, isFromAbove: true) == 60 && stood(isAfter: false, isFromAbove: true) == 60 - space)
        // From below, those from the place on move down. Before a row the line is its start, and so is that of an empty group.
        #expect(stood(isAfter: true, isFromAbove: false) == 100 + space && stood(isAfter: false, isFromAbove: false) == 100)
    }
}

extension ShownListTests {
    /// A drop beside a row that is cut off at the upper or lower edge of the list, 400 high.
    @Suite struct CutOffRowDropTests {
        enum Own: String, CaseIterable { case inView, above, below }

        private func place(_ list: ShownList) -> CGFloat { list.scroller?.contentView.bounds.minY ?? -1 }
        private func end(_ list: ShownList) -> CGFloat { (list.scroller?.documentView?.frame.height ?? 0) - ShownList.size.height }
        private func rows(_ list: ShownList) -> [Int: CGRect] { list.state.links.compactMapValues(\.row?.frame) }
        private func seen(_ row: CGRect?) -> CGFloat { row.map { min($0.maxY, 400) - max($0.minY, 0) } ?? -1 }

        /// Holds the row in the middle of the view at the pointer, with its own row where it is wanted, and lets go.
        /// - Parameter show: brings the list to where the drop happens. An item whose row is to be above or below the view
        ///   there is taken 1,200 points before or after it.
        /// - Parameter atRelease: what to expect of the list right before the release.
        /// - Returns: the item, the rows that were seen right before the release, the rows that are built after it, how
        ///   many more rows were evaluated than the ones that came in need, the items of all that were evaluated, and
        ///   those whose rows came in.
        private func drop(
            _ list: ShownList, at y: CGFloat, own: Own, from start: CGFloat = 204, show: () -> Void, atRelease: () -> Void = {}
        ) throws -> (item: Int, before: [Int: CGRect], after: [Int: CGRect], extra: Int, evaluated: [Int], came: Set<Int>) {
            show()
            let there = place(list)
            if own != .inView {
                list.scroll(to: there + (own == .above ? -1_200 : 1_200))
                list.settle()
            }
            // The middle of a row: between two nothing is taken.
            let taken = try #require(rows(list).values.filter { $0.midY > start }.min { $0.minY < $1.minY })
            let from = CGPoint(x: 40, y: taken.midY), point = CGPoint(x: 40, y: y)
            list.drag(from, point)
            let item = try #require(list.state.held)
            if own != .inView {
                list.scroll(to: there)
                show()
                list.drag(from, point)
                #expect(seen(rows(list)[item]) <= 0, "its own row is out of sight: \(rows(list)[item] as Any)")
            }
            let before = rows(list).filter { $0.key != item && seen($0.value) > 0 }, moves = list.model.moves.count
            list.model.evaluated = []
            let built = Set(rows(list).keys)
            atRelease()
            list.drop(point)
            list.turn()
            let after = rows(list), came = Set(after.keys).subtracting(built)
            #expect(list.model.moves.count == moves + 1)
            // Each row that has come in once, and once more as it sets its own state.
            let evaluated = list.model.evaluated, extra = evaluated.count - came.count * 2 - 2
            list.settle(10)
            #expect(list.state.links[item]?.row?.frame == after[item], "nothing moves later")
            return (item, before, after, extra, evaluated, came)
        }

        private func shifts(_ drop: (item: Int, before: [Int: CGRect], after: [Int: CGRect], extra: Int, evaluated: [Int], came: Set<Int>)) -> [CGFloat] {
            drop.before.compactMap { id, old in drop.after[id].map { $0.minY - old.minY } }
        }

        /// Every cut of a row from 1 to 46 points. The list stands, also in a gap right at the edge, where SwiftUI would
        /// keep the item still and move the list by 4 to 5 rows. It scrolls only for an item that would be out of sight
        /// there, and then just far enough to show all of it.
        @Test(arguments: [true, false], Own.allCases) func equalRowsAreSeenAndTheListDoesNotJump(isLow: Bool, own: Own) throws {
            for spacing in [0, 8] as [CGFloat] {
                let list = ShownList(.long(), spacing: spacing)
                defer { list.close() }
                var wrong: [String] = [], many: [Int: (evaluated: [Int], came: Set<Int>)] = [:]
                for cut in 1...46 {
                    let drop = try drop(list, at: isLow ? 397 : 3, own: own) { list.scroll(to: 6_000 + CGFloat(cut)); list.settle() }
                    let row = drop.after[drop.item], others = shifts(drop)
                    // What a list that stands can give, unless it had to go further to show the whole item.
                    let moved = others.filter { shift in ![0, -40 - spacing, 40 + spacing].contains { abs(shift - $0) <= 1 } }
                    let isWhole = row.map { abs(isLow ? $0.maxY - 400 : $0.minY) <= 1 } ?? false
                    if seen(row) < 8 || (!moved.isEmpty && !isWhole) { wrong.append("cut \(cut): \(row as Any), others by \(Set(others))") }
                    if drop.extra > 0 { many[cut] = (drop.evaluated, drop.came) }
                }
                #expect(wrong.isEmpty, "spacing \(spacing): \(wrong)")
                if !many.isEmpty { expectNoneByTheLibraryAlone(many, after: list.steps, spacing: spacing) }
            }
        }

        /// Seen at one cut for each spacing: SwiftUI evaluates the first rows as it takes in the new order, before the
        /// library looks at the list. A list with no library, scrolled where this one was, also by the library's own
        /// scrolls, evaluates the same rows at the same cuts. After a change to the library these rows may come at another
        /// cut, and the plain list may not follow there: then find out whether they are SwiftUI's or the library's own.
        /// - Parameter many: by the cut, where rows were too many: the items of the rows that its drop evaluated, and of
        ///   those that came in.
        /// - Parameter steps: of the list with the library, with one move for each cut.
        private func expectNoneByTheLibraryAlone(_ many: [Int: (evaluated: [Int], came: Set<Int>)], after steps: [ShownList.Step], spacing: CGFloat) {
            let plain = ShownList(.long()) { model, _ in Plain(model: model, spacing: spacing) }
            defer { plain.close() }
            var cut = 0, left = many
            for step in steps where !left.isEmpty {
                if case .move = step {
                    cut += 1
                    plain.model.evaluated = []
                }
                plain.redo(step)
                guard case .turn = step, let ours = left.removeValue(forKey: cut) else { continue }
                let theirs = plain.model.evaluated
                // A row that came in may be evaluated twice, as in the count above: the plain list is put where the
                // library scrolled to only after its turn.
                let alone = Set(ours.evaluated).filter { id in
                    ours.evaluated.count { $0 == id } > max(theirs.count { $0 == id }, ours.came.contains(id) ? 2 : 0)
                }
                #expect(alone.isEmpty, "spacing \(spacing), cut \(cut): only with the library \(alone.sorted()), with none \(theirs.sorted())")
            }
            #expect(left.isEmpty, "not done again: \(left.keys.sorted())")
        }

        /// Item 200 is 160 high, the others 28. It is cut off by each of these, at the upper or lower edge.
        @Test(arguments: [true, false], Own.allCases) func besideAVeryTallRowTheItemIsSeen(isLow: Bool, own: Own) throws {
            for spacing in [0, 8] as [CGFloat] {
                let list = ShownList(.long { $0 == 200 ? 160 : 28 }, spacing: spacing)
                defer { list.close() }
                var wrong: [String] = []
                for cut in stride(from: CGFloat(1), to: 160, by: 13) {
                    let top = isLow ? 240 + cut : -cut
                    // Far from the edge that is tried, and not the tall one.
                    let drop = try drop(list, at: isLow ? 397 : 3, own: own, from: isLow ? 100 : 300) {
                        list.bring(200, to: top, spacing: spacing)
                    } atRelease: {
                        // A check of its own value: one that names the list prints all of it when it fails.
                        let isThere = list.isRow(200, at: top)
                        #expect(isThere, "cut \(cut): at the release \(list.state.links[200]?.row?.frame as Any), not at \(top)")
                    }
                    let row = try #require(drop.after[drop.item], "cut \(cut): not built")
                    // Whole, or as much as is enough where the list stands.
                    if seen(row) < 8 { wrong.append("cut \(cut): \(row)") }
                    // What a list that stands can give, unless it had to go further to show the whole item.
                    let others = shifts(drop).filter { shift in ![0, -28 - spacing, 28 + spacing].contains { abs(shift - $0) <= 1 } }
                    if !others.isEmpty, abs(isLow ? row.maxY - 400 : row.minY) > 1 { wrong.append("cut \(cut): \(row), others by \(Set(others))") }
                }
                #expect(wrong.isEmpty, "spacing \(spacing): \(wrong)")
            }
        }

        /// The list goes to its very start and end, and no further.
        @Test(arguments: [true, false]) func theListIsNotScrolledPastItsEnds(isStart: Bool) throws {
            let list = ShownList(Model([Part(id: 0, items: (0..<60).map { Item(id: $0) })]))
            defer { list.close() }
            for cut in 0...46 {
                let drop = try drop(list, at: isStart ? 3 : 397, own: .inView) {
                    list.scroll(to: isStart ? CGFloat(cut) : end(list) - CGFloat(cut))
                    list.settle()
                }
                #expect(seen(drop.after[drop.item]) >= 8 && place(list) >= 0 && place(list) <= end(list) + 0.5, "cut \(cut): at \(place(list)) of \(end(list))")
            }
        }

        /// Of an empty group of 200 only 20 are seen. Where the space gives way to the item, the item may start above the view.
        @Test(arguments: [true, false], Own.allCases) func inATallEmptyGroupThatIsCutOffTheItemIsSeen(isLow: Bool, own: Own) throws {
            for spacing in [0, 8] as [CGFloat] { try tallEmptyGroup(isLow: isLow, own: own, spacing: spacing) }
        }

        private func tallEmptyGroup(isLow: Bool, own: Own, spacing: CGFloat) throws {
            let list = ShownList(Model([
                Part(id: 0, items: (0..<60).map { Item(id: $0) }), Part(id: 1, items: []), Part(id: 2, items: (100..<160).map { Item(id: $0) }),
            ])) { Spaces(model: $0, state: $1, spacing: spacing) }
            defer { list.close() }
            // The space is after a heading, 60 rows and a heading, and its top is to be at 380, or at -180.
            let before = 2_472 + 62 * spacing, top: CGFloat = isLow ? 380 : -180
            let drop = try drop(list, at: isLow ? 397 : 3, own: own, from: isLow ? 100 : 300) {
                // First to where the space is built, then by where it says it is. SwiftUI guesses what it has not built.
                for off in [0, -200, 200, -400, 400] as [CGFloat] where off == 0 || list.state.spaces[1]?.space == nil {
                    list.scroll(to: before - max(top, 200) + off)
                    list.settle()
                }
                for _ in 0..<3 {
                    guard let space = list.state.spaces[1]?.space?.frame, abs(space.minY - top) > 0.5 else { break }
                    list.scroll(to: place(list) + space.minY - top)
                    list.settle()
                }
                #expect(abs((list.state.spaces[1]?.space?.frame.minY ?? 999) - top) <= 0.5, "\(list.state.spaces[1]?.space?.frame as Any)")
            }
            #expect(list.model.moves.last?.group == 1)
            let row = try #require(drop.after[drop.item], "not built")
            #expect(seen(row) >= 8, "\(row)")
        }

        /// The item lands above what is seen, where its row is not built, and the app makes it higher in that same drop.
        @Test(arguments: [60, 200] as [CGFloat], [0, 8] as [CGFloat]) func anItemTheAppMakesHigherIsSeenByItsNewHeight(height: CGFloat, spacing: CGFloat) throws {
            let list = ShownList(.long { $0 == 200 ? 160 : 40 }, spacing: spacing)
            defer { list.close() }
            var held = -1
            list.model.onMove = { model, move in
                held = move.item
                move.apply(to: &model.parts, items: \.items)
                for part in model.parts.indices { for item in model.parts[part].items.indices where model.parts[part].items[item].id == move.item { model.parts[part].items[item].height = height } }
            }
            // The tall row starts 30 above the view.
            let drop = try drop(list, at: 3, own: .below) { list.scroll(to: 36 + 200 * (40 + spacing) + 30); list.settle() }
            #expect(drop.item == held && drop.before[held] == nil)
            let row = try #require(drop.after[held], "not built")
            #expect(row.height == height && seen(row) >= 8, "\(row)")
        }

        /// The band is around the item where the list left it.
        @Test func thePulseIsAtTheItemAfterTheListWasPutRight() async throws {
            let list = ShownList(.long(), pulse: true)
            defer { list.close() }
            // Without the way back the item stays at about 200.
            list.scroll(to: 6_016)
            list.settle()
            let point = CGPoint(x: 40, y: 3)
            list.drag(CGPoint(x: 40, y: 204), point)
            let item = try #require(list.state.held)
            list.drop(point)
            list.turn()
            let row = try #require(list.state.links[item]?.row?.frame)
            #expect(row.minY >= -32 && row.minY < 8, "\(row)")
            let stage = try #require(list.state.stage)
            try await sleepUntil("the pulse of the drop is there", every: .milliseconds(5), seen: { stage.pulses.count }, isSo: { !stage.pulses.isEmpty })
            #expect(stage.pulses.map(\.row) == [row])
        }
    }
}

extension ShownListTests {
    /// Where a drop must not be taken for a jump, and where a jump must not be missed.
    @Suite struct JumpedListDropTests {
        enum Change: String, CaseIterable {
            case emptyViewReplacesTheItem, addsAbove, removesAbove, removesTheEmptiedGroup, addsAtTheUpperEdge
        }

        private func place(_ list: ShownList) -> CGFloat { list.scroller?.contentView.bounds.minY ?? -1 }
        private func rows(_ list: ShownList) -> [Int: CGRect] { list.state.links.compactMapValues(\.row?.frame) }

        /// The app changes more in its move than the drop: the list stands as when it makes the same change with no drag.
        @Test(arguments: Change.allCases, [0, 8] as [CGFloat]) func aListThatStandsStaysAsWithNoDrag(change: Change, spacing: CGFloat) throws {
            let alone = change == .emptyViewReplacesTheItem || change == .removesTheEmptiedGroup
            let isAtEdge = change == .addsAtTheUpperEdge
            func ended(isDropped: Bool, _ move: LazyReorderMove<Int, Int>?) throws -> (rows: [Int: CGRect], place: CGFloat, move: LazyReorderMove<Int, Int>) {
                let many = Part(id: 1, items: (0..<60).map { Item(id: $0) })
                let model = Model(alone ? [Part(id: 0, items: [Item(id: 500)]), many] : [many])
                model.onMove = { model, move in
                    var parts = model.parts
                    move.apply(to: &parts, items: \.items)
                    let part = parts.count - 1
                    switch change {
                    case .emptyViewReplacesTheItem: break
                    case .addsAbove, .addsAtTheUpperEdge: parts[part].items.insert(contentsOf: (900..<905).map { Item(id: $0) }, at: 0)
                    case .removesAbove: parts[part].items.removeAll { $0.id < 2 }
                    case .removesTheEmptiedGroup: parts.removeFirst()
                    }
                    model.parts = parts
                }
                let list = ShownList(model) { Spaces(model: $0, state: $1, spacing: spacing) }
                defer { list.close() }
                // The first row of the group of many is cut off at the upper edge.
                if isAtEdge { list.scroll(to: 40 + spacing); list.settle() }
                let held = alone ? 500 : isAtEdge ? 5 : 6
                let start = CGPoint(x: 40, y: try #require(rows(list)[held], "\(rows(list))").midY)
                // In the lower half of a row of many in mid view, or in the upper half of the one that is cut off. Where the
                // item replaces the empty view it is the first of them: further down the item would not fit in the view.
                let beside = try #require(rows(list)[isAtEdge || change == .emptyViewReplacesTheItem ? 0 : 1])
                let point = CGPoint(x: 40, y: isAtEdge ? 3 : alone ? beside.midY + 5 : 150)
                list.drag(start, point)
                #expect(list.state.held == held)
                if isDropped { list.drop(point) } else {
                    list.state.cancel()
                    list.model.onMove(list.model, try #require(move))
                }
                list.turn()
                let after = (rows(list), place(list))
                list.settle(10)
                #expect(rows(list) == after.0, "nothing moves later")
                return (after.0, after.1, try #require(isDropped ? list.model.moves.first : move))
            }
            let ours = try ended(isDropped: true, nil), plain = try ended(isDropped: false, ours.move)
            guard isAtEdge else {
                #expect(ours.rows == plain.rows && ours.place == plain.place, "the list is at \(ours.place), with no drag at \(plain.place)")
                return
            }
            // What is added lies above the cut row, and the item with it: there the list goes back by a row, as it does
            // for any item that lands a row out of the view. It is not put to where it stood before the drop.
            let back = plain.place - ours.place, item = try #require(ours.rows[5])
            #expect(back >= 0 && back <= 40 + spacing, "the list is at \(ours.place), with no drag at \(plain.place)")
            #expect(min(item.maxY, 400) - max(item.minY, 0) >= 8, "\(item)")
            #expect(ours.rows.allSatisfy { id, row in plain.rows[id].map { abs($0.minY + back - row.minY) <= 1 } ?? true }, "\(ours.rows)")
        }

        /// How far the app scrolls in one step while the item is held: 30 rows, from one end of 10,000 items to the other,
        /// or into the next group. The item's row is taken down where it was, and says nothing of it.
        enum Leap: CaseIterable { case screens, all, toNextGroup }

        private struct Margins: View {
            let model: Model
            let state: DragState<Int, Int>

            var body: some View {
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(model.parts) { part in LazyReorderForEach(part.items, in: part.id) { TestRow(item: $0, model: model) } } }
                }
                    .contentMargins(.vertical, 60)
                    .scrollIndicators(.never)
                    .modifier(ReorderContainer<Item, Int, EmptyView>(groups: model.parts.map(\.id), pulse: false, move: { _ in }, picture: nil, state: state))
            }
        }

        /// Rows are seen from 0 to 400, and the list is from 60 to 340 without its margins. An item that lands in a margin is
        /// seen there: the list stands as with no drag. At the lower edge after a row that ends at 350, with its own row
        /// below the view, at the upper one before a row that starts at 60, with its own row above.
        @Test(arguments: [true, false], Leap.allCases) func anItemThatIsSeenInAMarginScrollsNothing(isLow: Bool, leap: Leap) throws {
            func ended(isDropped: Bool, _ move: LazyReorderMove<Int, Int>?) throws -> (rows: [Int: CGRect], place: CGFloat, move: LazyReorderMove<Int, Int>) {
                let counts = switch leap {
                case .screens: [200]
                case .all: [10_000]
                // Coming down the item's number in its group is the higher one, coming up the lower one.
                case .toNextGroup: [500, 500]
                }
                let parts = counts.enumerated().map { part, count in Part(id: part, items: (part * 500 ..< part * 500 + count).map { Item(id: $0) }) }
                let list = ShownList(Model(parts)) { Margins(model: $0, state: $1) }
                defer { list.close() }
                list.model.onMove = { model, move in move.apply(to: &model.parts, items: \.items) }
                let top: CGFloat = isLow ? 310 : 60, start = CGPoint(x: 40, y: 200), point = CGPoint(x: 40, y: isLow ? 337 : 63)
                // The row beside which the item is dropped.
                let beside = switch leap {
                case .screens: 100
                case .all: isLow ? 10 : 9_990
                case .toNextGroup: isLow ? 470 : 530
                }
                func show() {
                    list.scroll(to: CGFloat(beside) * 40 - top)
                    list.settle()
                    for _ in 0..<3 {
                        guard let frame = list.state.links[beside]?.row?.frame, abs(frame.minY - top) > 0.5 else { break }
                        list.scroll(to: place(list) + frame.minY - top)
                        list.settle()
                    }
                    #expect(list.state.links[beside]?.row.map { abs($0.frame.minY - top) <= 0.5 } == true, "row \(beside) is not at \(top) after 3 scrolls: \(list.state.links[beside]?.row?.frame as Any)")
                }
                // The item is taken further from the edge that is tried: 30 or 60 rows, or at the other end.
                show()
                let there = place(list)
                switch leap {
                case .screens: list.scroll(to: there + (isLow ? 1_200 : -1_200))
                case .all: list.scroll(to: isLow ? 10_000 * 40 + 60 - 400 : -60)
                case .toNextGroup: list.scroll(to: there + (isLow ? 2_400 : -2_400))
                }
                list.settle(20)
                list.drag(start, point)
                let item = try #require(list.state.held)
                list.scroll(to: there)
                show()
                list.drag(start, point)
                if isDropped { list.drop(point) } else {
                    list.state.cancel()
                    list.model.onMove(list.model, try #require(move))
                }
                list.turn()
                let after = (rows(list), place(list)), row = try #require(after.0[item], "not built")
                list.settle(10)
                #expect(rows(list)[item] == row && place(list) == after.1, "nothing moves later: \(rows(list)[item] as Any), at \(place(list)), was \(row), at \(after.1)")
                #expect(min(row.maxY, 400) - max(row.minY, 0) >= 8 && (isLow ? row.minY >= 340 : row.maxY <= 68), "in the margin: \(row)")
                return (after.0, after.1, try #require(isDropped ? list.model.moves.first : move))
            }
            let ours = try ended(isDropped: true, nil), plain = try ended(isDropped: false, ours.move)
            #expect(ours.rows == plain.rows && ours.place == plain.place, "the list is at \(ours.place), with no drag at \(plain.place)")
        }

        /// Drops at a point, and says by how much the other rows that were seen moved that a list that stands does not give:
        /// there it is nothing, or the height of the item and a space, up or down.
        private func wrongShifts(_ list: ShownList, from start: CGPoint, to point: CGPoint, spacing: CGFloat) throws -> (item: Int, row: CGRect?, shifts: Set<CGFloat>) {
            list.drag(start, point)
            let item = try #require(list.state.held), before = rows(list).filter { $0.key != item && $0.value.maxY > 0 && $0.value.minY < 400 }
            list.drop(point)
            list.turn()
            let after = rows(list), all = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
            #expect(!all.isEmpty, "the rows that were seen are gone")
            return (item, after[item], Set(all.filter { shift in ![0, -40 - spacing, 40 + spacing].contains { abs(shift - $0) <= 1 } }))
        }

        /// The first or last row that is seen, cut off or not, goes to the middle of the view: the list stands.
        @Test(arguments: [true, false], [0, 8] as [CGFloat]) func theRowAtTheEdgeGoesToMidViewAndTheListStands(isLast: Bool, spacing: CGFloat) throws {
            let list = ShownList(.long(), spacing: spacing)
            defer { list.close() }
            var wrong: [String] = []
            for cut in stride(from: CGFloat(0), through: 32, by: 4) {
                list.scroll(to: 36 + spacing + 150 * (40 + spacing) + cut)
                list.settle()
                let seen = rows(list).values.filter { min($0.maxY, 400) - max($0.minY, 0) >= 4 }
                let taken = try #require(isLast ? seen.max { $0.minY < $1.minY } : seen.min { $0.minY < $1.minY })
                // In the upper half of a row in mid view.
                let beside = try #require(seen.first { $0.minY <= 200 && $0.maxY + spacing > 200 })
                let start = CGPoint(x: 40, y: isLast ? max(taken.minY, 0) + 2 : min(taken.maxY, 400) - 2)
                let drop = try wrongShifts(list, from: start, to: CGPoint(x: 40, y: beside.minY + 10), spacing: spacing)
                if !drop.shifts.isEmpty || drop.row == nil { wrong.append("cut \(cut): item \(drop.row as Any), others by \(drop.shifts)") }
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }

        /// A heading is cut off at the edge, and the item goes beside the row next to it: before the first one of its group
        /// at the upper edge, after the last one of the group above at the lower edge.
        @Test(arguments: [true, false], [0, 8] as [CGFloat]) func besideAHeadingThatIsCutOffTheListStands(isLow: Bool, spacing: CGFloat) throws {
            let list = ShownList(.long(), spacing: spacing)
            defer { list.close() }
            var wrong: [String] = []
            for seen in stride(from: CGFloat(2), through: 34, by: 4) {
                let id = isLow ? 499 : 500, top = isLow ? 400 - seen - spacing - 40 : seen + spacing
                func start(_ id: Int) -> CGFloat { CGFloat(id) * (40 + spacing) + CGFloat(id / 500 + 1) * (36 + spacing) }
                list.scroll(to: start(id) - top)
                list.settle()
                // SwiftUI guesses the heights of what it has not built, so a row that is built says how far it is.
                for _ in 0..<4 {
                    guard let near = rows(list).min(by: { abs($0.key - id) < abs($1.key - id) }) else { break }
                    let way = near.value.minY + start(id) - start(near.key) - top
                    guard abs(way) > 0.5 else { break }
                    list.scroll(to: place(list) + way)
                    list.settle()
                }
                let row = try #require(rows(list)[id]), middle = try #require(rows(list).values.first { $0.minY <= 200 && $0.maxY + spacing > 200 })
                #expect(abs(row.minY - top) <= 0.5, "\(row), not at \(top)")
                let drop = try wrongShifts(list, from: CGPoint(x: 40, y: middle.midY), to: CGPoint(x: 40, y: isLow ? row.maxY - 3 : row.minY + 3), spacing: spacing)
                #expect(list.model.moves.last?.group == (isLow ? 0 : 1))
                if !drop.shifts.isEmpty || drop.row == nil { wrong.append("\(seen) seen: item \(drop.row as Any), others by \(drop.shifts)") }
                // Back to the first order, so that each heading is where it was.
                list.model.parts = Model.long().parts
                list.settle()
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }

        /// The held item is 160 high, the others 28. The third row from it toward the edge is cut off there by 10, and the
        /// item is dropped beside that one: where SwiftUI keeps the item still, the rows move by less than it is high.
        @Test(arguments: [true, false], CutOffRowDropTests.Own.allCases) func aTallItemHidesNoJump(isLow: Bool, own: CutOffRowDropTests.Own) throws {
            for spacing in [0, 8] as [CGFloat] {
                let list = ShownList(.long { $0 == 200 ? 160 : 28 }, spacing: spacing)
                defer { list.close() }
                // The row beside which it is dropped, and where that is to start. With the tall one's own row above or
                // below the view it is 40 rows further on.
                let row = (isLow ? 203 : 197) + (own == .above ? 40 : own == .below ? -40 : 0), top: CGFloat = isLow ? 382 : -10, x: CGFloat = 40
                func show(_ row: Int = row, top: CGFloat = top) { list.bring(row, to: top, spacing: spacing) }
                // Where it is taken: three rows from the cut row toward the other edge.
                show(isLow ? 203 : 197, top: top)
                let tall = try #require(rows(list)[200]), start = CGPoint(x: x, y: tall.midY), point = CGPoint(x: x, y: isLow ? 397 : 3)
                list.drag(start, point)
                #expect(list.state.held == 200)
                if own != .inView {
                    list.scroll(to: place(list) + CGFloat(own == .above ? 40 : -40) * (28 + spacing))
                    show()
                    list.drag(start, point)
                    #expect(rows(list)[200].map { $0.maxY <= 0 || $0.minY >= 400 } ?? true, "its own row is out of sight")
                }
                let before = rows(list).filter { $0.key != 200 && $0.value.maxY > 0 && $0.value.minY < 400 }
                let isThere = list.isRow(row, at: top)
                #expect(isThere, "spacing \(spacing): at the release \(rows(list)[row] as Any), not at \(top)")
                list.drop(point)
                list.turn()
                let after = rows(list)
                let now = try #require(after[200], "spacing \(spacing): not built")
                #expect(min(now.maxY, 400) - max(now.minY, 0) >= 8, "spacing \(spacing): \(now)")
                // What a list that stands can give: nothing, or the height of the item and a space, up or down.
                let wrong = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
                    .filter { shift in ![0, -160 - spacing, 160 + spacing].contains { abs(shift - $0) <= 1 } }
                // Unless the list had to go further to show the item.
                #expect(wrong.isEmpty || abs(isLow ? now.maxY - 400 : now.minY) <= 1, "spacing \(spacing): item \(now), others by \(Set(wrong))")
                list.settle(10)
                #expect(list.state.links[200]?.row?.frame == now, "nothing moves later")
            }
        }
    }
}

private extension ShownList {
    func isRow(_ id: Int, at top: CGFloat) -> Bool { state.links[id]?.row.map { abs($0.frame.minY - top) <= 0.5 } ?? false }

    /// Scrolls until a row starts at `top`, in a list as `Model.long` makes it, with headings of 36. SwiftUI guesses the
    /// heights of what it has not built, so where the heights of the rows put a row it may not even be built: the built
    /// row that is nearest to it then says how far it is.
    func bring(_ id: Int, to top: CGFloat, spacing: CGFloat) {
        // Where each row would start if all were built. By the order of the model, which each drop changes.
        var starts: [Int: CGFloat] = [:], y: CGFloat = 0
        for part in model.parts {
            y += 36 + spacing
            for item in part.items { (starts[item.id], y) = (y, y + item.height + spacing) }
        }
        let start = starts[id, default: 0]
        var place: CGFloat { scroller?.contentView.bounds.minY ?? -1 }
        scroll(to: start - top)
        settle()
        turnUntil("row \(id) did not come to \(top)", seen: { place }, isSo: { isRow(id, at: top) }) {
            let built = state.links.compactMap { id, link in link.row.flatMap { row in starts[id].map { (start: $0, top: row.frame.minY) } } }
            if let near = built.min(by: { abs($0.start - start) < abs($1.start - start) }) {
                scroll(to: place + near.top + start - near.start - top)
            }
            settle()
        }
    }
}

/// `TestList` with no library.
private struct Plain: View {
    let model: Model
    let spacing: CGFloat

    var body: some View {
        ScrollView {
            LazyVStack(spacing: spacing) {
                ForEach(model.parts) { part in
                    Color.white.frame(height: 36)
                    ForEach(part.items) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
    }
}

/// Each empty group shows a view 200 high.
private struct Spaces: View {
    let model: Model
    let state: DragState<Int, Int>
    var spacing: CGFloat = 0

    var body: some View {
        ScrollView {
            LazyVStack(spacing: spacing) {
                ForEach(model.parts) { part in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(part.items, in: part.id) { TestRow(item: $0, model: model) } empty: { Color.blue.frame(height: 200) }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(groups: model.parts.map(\.id), pulse: false, move: { _ in }, picture: nil, state: state))
    }
}
