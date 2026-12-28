import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Data the rule reads, that tells when it changes.
@Observable private final class Column { var isFull = false }

/// A list as `TestList`, with the app's rule for every place.
private struct RuledList: View {
    let model: ListModel, state: DragState<Int, Int>, allowsMove: (Item, LazyReorderMove<Int, Int>) -> Bool

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0) }, allowsMove: allowsMove, preview: nil, state: state
        ))
    }
}

extension HiddenWindowListTests {
    /// Lists in a window that is never shown, 300 wide and 400 high, that scroll by themselves while an item is
    /// held. No display calls for a frame there, so each test makes its own steps: 120 a second.
    @Suite struct EdgeScrollInListTests {
        let pointInItem5 = CGPoint(x: 40, y: 250), atLowerEdge = CGPoint(x: 40, y: 397), atUpperEdge = CGPoint(x: 40, y: 3)
        let mixed: (Int) -> CGFloat = { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] }

        private func short(_ count: Int = 40, height: (Int) -> CGFloat = { _ in 40 }) -> ListModel {
            ListModel([ItemGroup(id: 0, items: (0..<count).map { Item(id: $0, height: height($0)) })])
        }
        private func edges(_ list: HiddenWindowList) throws -> EdgeScroller { try #require(list.state.overlay).edgeScroller }
        func scrollOffset(_ list: HiddenWindowList) -> CGFloat { list.scrollView?.contentView.bounds.minY ?? -1 }
        private func end(_ list: HiddenWindowList) -> CGFloat { (list.scrollView?.documentView?.frame.height ?? 0) - HiddenWindowList.size.height }

        func runEdgeScroll(_ list: HiddenWindowList, frames: Int, seen: () -> Void = {}) throws {
            let edges = try edges(list)
            for _ in 0..<frames where edges.isRunning {
                edges.step(seconds: 1 / 120)
                list.turn()
                seen()
            }
        }

        /// The line the rows on screen ask for, worked out anew.
        private func line(_ list: HiddenWindowList, at point: CGPoint) -> CGRect? {
            DropPlace.findIgnoringEmptyGroups(at: point, in: list.state.containerBounds, rows: list.state.rowRecords.values.compactMap(\.row))?.line
        }

        @Test(arguments: [false, true]) func reachesTheVeryEndAndStart(isMixed: Bool) throws {
            let list = HiddenWindowList(short(120, height: isMixed ? mixed : { _ in 40 }))
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            #expect(try edges(list).isRunning)
            try runEdgeScroll(list, frames: 2_000)
            #expect(scrollOffset(list) > 3_000 && abs(scrollOffset(list) - end(list)) < 0.5)
            let last = try #require(list.state.rowRecords[119]?.row?.frame)
            #expect(abs(last.maxY - 400) < 0.5)
            // Nothing left to do: no frame is asked for any more, also when the pointer trembles.
            #expect(try !edges(list).isRunning)
            list.hold(from: pointInItem5, at: CGPoint(x: 41, y: 398))
            #expect(try !edges(list).isRunning)

            list.hold(from: pointInItem5, at: atUpperEdge)
            #expect(try edges(list).isRunning)
            try runEdgeScroll(list, frames: 2_000)
            #expect(scrollOffset(list) == 0 && list.state.heldItemID != nil)
            #expect(try !edges(list).isRunning)
            list.drop(atUpperEdge)
        }

        @Test func anItemGoesToTheEndAndBackToTheStart() throws {
            let list = HiddenWindowList(short())
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: 1_000)
            list.drop(atLowerEdge)
            list.waitUntilStill()
            #expect(list.model.moves == [MoveEnd(itemID: 5, groupID: 0, nextItemID: nil)])
            #expect(list.pixelRows(of: .red) == 360...399 && abs(scrollOffset(list) - end(list)) < 0.5)
            list.hold(from: CGPoint(x: 40, y: 380), at: atUpperEdge)
            try runEdgeScroll(list, frames: 1_000)
            // Over the heading, so before the first one.
            list.drop(atUpperEdge)
            list.waitUntilStill()
            #expect(list.model.moves.last == MoveEnd(itemID: 5, groupID: 0, nextItemID: 0) && list.model.groups[0].items.map(\.id) == [5, 0, 1, 2, 3, 4] + (6..<40))
            #expect(list.pixelRows(of: .red) == 36...75 && scrollOffset(list) == 0)
        }

        /// Down through rows that were never built, and up from the middle through others, of all heights.
        @Test(arguments: [false, true]) func theLineIsRightAtEveryStepAndNoRowJumps(isMixed: Bool) throws {
            let list = HiddenWindowList(.twentyGroupsOf500(height: isMixed ? mixed : { _ in 40 }))
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: 50), at: CGPoint(x: 40, y: 200))
            // Far down without passing what lies in between.
            list.scroll(to: 90_000)
            list.waitUntilStill(20)
            for (point, sign) in [(atUpperEdge, -1.0), (atLowerEdge, 1)] {
                list.hold(from: CGPoint(x: 40, y: 50), at: point)
                var wrong = 0, jumps = 0, most = 0, steps = 0, distance = 0.0
                var before = list.state.rowRecords.compactMapValues(\.row?.frame)
                try runEdgeScroll(list, frames: 400) {
                    let now = list.state.rowRecords.compactMapValues(\.row?.frame)
                    if list.state.line == nil || list.state.line != line(list, at: point) { wrong += 1 }
                    // The rows that were seen have all moved by the same, and by no more than one step can be.
                    let moved = before.compactMap { id, old in old.maxY > 0 && old.minY < 400 ? now[id].map { old.minY - $0.minY } : nil }
                    let step = moved.first ?? .infinity
                    if moved.contains(where: { abs($0 - step) > 0.6 }) || step * sign < 0 || abs(step) > 31 { jumps += 1 }
                    distance += step
                    most = max(most, list.state.rowRecords.count)
                    steps += 1
                    before = now
                }
                #expect(wrong == 0 && jumps == 0 && steps == 400, "\(sign)")
                #expect(distance * sign > 2_000, "it did scroll: \(distance)")
                #expect(most <= (isMixed ? 20 : 14), "only rows near the visible area are built: \(most)")
            }
            #expect(list.state.heldItemID == 0 && list.model.moves.isEmpty)
            list.drop(.zero)
        }

        /// The pointer stands still, the row of the item is taken down and comes back.
        @Test func thePictureStaysAndTheRowComesBackDimmed() throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            let picture = try #require(list.state.overlay?.shownPictureLayer), corner = picture.frame.origin
            try runEdgeScroll(list, frames: 240)
            #expect(list.state.rowRecords[5] == nil && list.state.heldItemID == 5 && scrollOffset(list) > 1_000)
            #expect(list.state.overlay?.shownPictureLayer === picture && picture.frame.origin == corner)
            list.hold(from: pointInItem5, at: atUpperEdge)
            #expect(picture.frame.origin.y == -11)
            var first: CGRect?, pale = 0, full = 0
            try runEdgeScroll(list, frames: 1_000) {
                // Below the picture that is held, whole or in part.
                guard let row = list.state.rowRecords[5]?.row?.frame, row.maxY > 40, row.minY < 400 else { return }
                first = first ?? row
                let color = list.renderedImage().colorAt(x: 290, y: Int(row.maxY) - 3)
                if abs((color?.alphaComponent ?? 0) - 0.4) < 0.03 { pale += 1 } else { full += 1 }
            }
            #expect((first?.minY ?? 999) < 40 && pale > 20 && full == 0, "first seen at \(first as Any), \(pale) dimmed, \(full) not")
            #expect(scrollOffset(list) == 0 && list.pixelRows(of: .dimmedRed) != nil)
            list.drop(atUpperEdge)
            list.waitUntilStill()
            #expect(list.pixelRows(of: .dimmedRed) == nil && list.model.moves == [MoveEnd(itemID: 5, groupID: 0, nextItemID: 0)])
        }

        private final class Reads { var count = 0 }
        private struct ReadCountingItem: Identifiable {
            let number: Int
            let reads: Reads
            var id: Int { reads.count += 1; return number }
        }

        /// The same pointer moves and the same steps in a list of 200 and one of 20,000: as much is done.
        @Test func noWorkGrowsWithTheList() throws {
            func work(_ count: Int) throws -> (evaluated: Int, wrapped: Int, read: Int, searches: Int, built: Int) {
                let list = HiddenWindowList(short(count)), reads = Reads()
                defer { list.close() }
                // What the library itself reads of the items, not what SwiftUI does.
                list.state.updateItems(GroupItems((0..<count).map { ReadCountingItem(number: $0, reads: reads) }), for: 0)
                // The rows look for their items once after a change of the data: here. Told of a new list, the wrapper of every
                // row on screen is evaluated again in the next turn. In the first list of a process SwiftUI then runs the body
                // of one row once more, as in a plain list, and at times of all of them. So that turn is made before the counts.
                list.state.updateRowsThatChangedGroup()
                list.turn()
                list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
                let edges = try edges(list), before = edges.searchCount
                (list.model.rowEvaluationCount, list.state.rowEvaluationCount, reads.count) = (0, 0, 0)
                var built = 0
                for y in 0..<100 { list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200 + CGFloat(y))); list.turn() }
                #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount <= 1, "a pointer move evaluates no row but the held one, to dim it")
                list.hold(from: pointInItem5, at: atLowerEdge)
                try runEdgeScroll(list, frames: 300) { built = max(built, list.state.rowRecords.count) }
                #expect(scrollOffset(list) > 1_500 && list.state.heldItemID == 5)
                let result = (list.model.rowEvaluationCount, list.state.rowEvaluationCount, reads.count, edges.searchCount - before, built)
                list.state.cancel()
                return result
            }
            let few = try work(200), many = try work(20_000)
            #expect(few == many, "\(few) \(many)")
            // About 50 rows have come into view, each once. A row of these tests is evaluated again when it sets its own state.
            #expect((30...80).contains(many.wrapped) && many.evaluated <= many.wrapped * 2 && many.built <= 14)
            // The held item is looked for once, from the start of its group: it is the sixth.
            #expect(many.read <= 12 && many.searches == 0, "the list that was found stays the one: \(many)")
        }

        /// The same with a rule for every place: as often asked, as many ids read, and no row evaluated for an answer
        /// that changes.
        @Test func noWorkGrowsWithTheListWithARule() async throws {
            func work(_ count: Int) async throws -> (asked: Int, wrapped: Int, evaluated: Int, read: Int) {
                var asked = 0
                let column = Column(), model = short(count)
                let list = HiddenWindowList(model) { RuledList(model: $0, state: $1) { _, _ in asked += 1; return !column.isFull } }
                defer { list.close() }
                list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
                list.turn()
                (asked, list.model.rowEvaluationCount, list.state.rowEvaluationCount) = (0, 0, 0)
                let read = IDReads.count
                for y in 0..<100 { list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200 + CGFloat(y))); list.turn() }
                // A hundred movements over two and a half rows: in a list on screen too, only a new place is asked about.
                #expect((1...4).contains(asked), "\(asked) asked on the way")
                list.hold(from: pointInItem5, at: atLowerEdge)
                try runEdgeScroll(list, frames: 300)
                #expect(scrollOffset(list) > 1_500 && list.state.line != nil)
                let result = (asked: asked, wrapped: list.state.rowEvaluationCount, evaluated: list.model.rowEvaluationCount, read: IDReads.count - read)
                list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
                list.waitUntilStill()
                (list.model.rowEvaluationCount, list.state.rowEvaluationCount) = (0, 0)
                column.isFull = true
                try await list.waitForDelayedWork("the line goes") { list.state.line == nil }
                #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 0, "no row is evaluated for an answer")
                list.state.cancel()
                return result
            }
            let few = try await work(200), many = try await work(20_000)
            #expect(few == many, "\(few) \(many)")
            // About one question for each change of place, and a few ids for each.
            #expect(many.asked > 30 && many.read < many.asked * 16, "\(many)")
        }

        @Test func aRefusedPlaceDoesNotStopTheScrolling() throws {
            var asked = 0
            let list = HiddenWindowList(short(120)) { RuledList(model: $0, state: $1) { _, _ in asked += 1; return false } }
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            var shown = 0
            try runEdgeScroll(list, frames: 2_000) { if list.state.line != nil { shown += 1 } }
            #expect(abs(scrollOffset(list) - end(list)) < 0.5 && scrollOffset(list) > 3_000)
            #expect(shown == 0 && asked > 50, "\(shown) with a line, \(asked) asked")
            list.drop(atLowerEdge)
            #expect(list.model.moves.isEmpty && list.state.heldItemID == nil)
        }

        // MARK: When it stops

        @Test(arguments: ["back into the list", "out below", "out beside"]) func leavingTheEdgeStopsTheScrolling(way: String) throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: 60)
            let offsetBefore = scrollOffset(list)
            #expect(offsetBefore > 50, "it does scroll")
            let point = way == "back into the list" ? CGPoint(x: 40, y: 200) : way == "out below" ? CGPoint(x: 40, y: 405) : CGPoint(x: -5, y: 397)
            list.hold(from: pointInItem5, at: point)
            try runEdgeScroll(list, frames: 60)
            #expect(scrollOffset(list) == offsetBefore && list.state.heldItemID == 5)
            #expect(try !edges(list).isRunning)
            // And back: from nothing again.
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: 12)
            #expect(scrollOffset(list) > offsetBefore && scrollOffset(list) < offsetBefore + 12)
            list.drop(.zero)
        }

        /// Out below and back through the edge while the list still scrolls, 4 points at a time. The last of them
        /// goes over the middle of a row, so the line is another one than right before.
        @Test(arguments: 150..<164) func theLineIsForTheLastPointAfterTheEdge(frames: Int) throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: frames)
            let offsetAtFirst = scrollOffset(list)
            #expect(offsetAtFirst > 300, "it does scroll")
            func go(to y: CGFloat) -> CGPoint {
                let point = CGPoint(x: 40, y: y)
                // One movement, and nothing that follows it.
                list.state.drag(from: pointInItem5, to: point, takesPicture: true)
                return point
            }
            for y in stride(from: 401, through: 429, by: 4) { _ = go(to: CGFloat(y)) }
            for y in stride(from: 429, through: 341, by: -4) {
                let point = go(to: CGFloat(y))
                #expect(list.state.line == line(list, at: point))
                try runEdgeScroll(list, frames: 1)
            }
            #expect(scrollOffset(list) > offsetAtFirst, "it scrolled again on the way")
            let offsetAfterReturn = scrollOffset(list)
            let row = try #require(list.state.rowRecords.values.compactMap { $0.row?.frame }.first { (160..<200).contains($0.midY) })
            for y in stride(from: row.midY + 41, through: row.midY + 1, by: -4) { _ = go(to: y) }
            #expect(abs((list.state.line?.midY ?? 0) - row.maxY) < 0.1, "still in the lower half")
            _ = go(to: row.midY - 3)
            #expect(abs((list.state.line?.midY ?? 0) - row.minY) < 0.1 && scrollOffset(list) == offsetAfterReturn)
            list.turn()
            let green = try #require(list.pixelRows(of: .green))
            #expect(abs(CGFloat(green.lowerBound + green.upperBound + 1) / 2 - row.minY) <= 1 && scrollOffset(list) == offsetAfterReturn, "it is drawn there: \(green), \(row)")
            list.drop(.zero)
        }

        /// The same with the mouse, through the gesture.
        @Test(arguments: [0, 1, 2, 3]) func theLineIsForTheLastPointOfTheMouse(more: Int) async throws {
            let state = DragState<Int, Int>(), model = ListModel.twentyGroupsOf500(), host = NSHostingView(rootView: TestList<EmptyView>(model: model, state: state, preview: nil))
            let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            // An event tells of no end of its work: the list has to have stood still for some turns.
            func waitUntilStill() async throws { try await sleepUntil(stillTurns: 5, snapshot: { DragSnapshot(state) }, turn: host.layoutSubtreeIfNeeded) }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
            }
            try await waitUntilStill()
            for y in [250, 265, 300, 397, 397] as [CGFloat] { try mouse(y == 250 ? .leftMouseDown : .leftMouseDragged, y); try await waitUntilStill() }
            let edges = try #require(state.overlay).edgeScroller
            for _ in 0..<(150 + more) { edges.step(seconds: 1 / 120); host.layoutSubtreeIfNeeded() }
            try await waitUntilStill()
            #expect(edges.isRunning && state.rowRecords[5] == nil && state.heldItemID == 5)
            try mouse(.leftMouseDragged, 430)
            for y in stride(from: 398, through: 342, by: -4) { try mouse(.leftMouseDragged, CGFloat(y)); edges.step(seconds: 1 / 120); host.layoutSubtreeIfNeeded() }
            // Away from the edge it stands.
            try mouse(.leftMouseDragged, 260)
            edges.step(seconds: 1 / 120)
            try await waitUntilStill()
            #expect(!edges.isRunning)
            let row = try #require(state.rowRecords.values.compactMap { $0.row?.frame }.first { (160..<200).contains($0.midY) })
            for y in stride(from: row.midY + 41, through: row.midY + 1, by: -4) { try mouse(.leftMouseDragged, y) }
            #expect(abs((state.line?.midY ?? 0) - row.maxY) < 0.1, "still in the lower half")
            try mouse(.leftMouseDragged, row.midY - 3)
            // In the event itself, with no turn after it.
            #expect(abs((state.line?.midY ?? 0) - row.minY) < 0.1, "\(state.line as Any), \(row)")
            try mouse(.leftMouseUp, -30)
            try await waitUntilStill()
        }

        @Test(arguments: ["drop", "cancel", "delete", "end"]) func itStopsInTheTurnTheDragEnds(how: String) throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: 100)
            let edges = try edges(list)
            #expect(scrollOffset(list) > 50 && edges.isRunning)
            switch how {
            case "drop": list.drop(atLowerEdge)
            case "cancel": list.state.cancel()
            case "end": list.state.dragEnded(pressNumber: list.state.pressNumber)
            default:
                // Out of sight by now or not: the item is gone from its group.
                list.model.groups[0].items.removeAll { $0.id == 5 }
                list.view.layoutSubtreeIfNeeded()
                list.state.letGoIfDeleted()
            }
            #expect(!edges.isRunning && list.state.heldItemID == nil)
            // SwiftUI itself keeps the rows that are seen still when one above them is gone: that is drawn with the drop.
            list.turn()
            let offsetBefore = scrollOffset(list)
            for _ in 0..<20 { edges.step(seconds: 1 / 120); list.turn() }
            #expect(scrollOffset(list) == offsetBefore && list.model.moves.count == (how == "drop" ? 1 : 0))
        }

        /// The item lands at the line that was seen, and is seen itself.
        ///
        /// While the item's own row is in the view the list keeps its place, so the rows between come up. Taken from
        /// above the view, SwiftUI keeps the first row that is seen still, and the item comes in below the line.
        @Test(arguments: [40, 77, 130, 260], [397, 210] as [CGFloat]) func aDropWhileItScrollsLandsAtTheLine(frames: Int, y: CGFloat) throws {
            let list = HiddenWindowList(.twentyGroupsOf500()), point = CGPoint(x: 40, y: y)
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: frames)
            list.hold(from: pointInItem5, at: point)
            let rows = list.state.rowRecords.compactMapValues(\.row?.frame), order = list.model.groups[0].items.map(\.id)
            // The rows right above and below the place.
            let above = try #require(rows.filter { $0.key != 5 && $0.value.midY <= y }.max { $0.value.minY < $1.value.minY })
            #expect(scrollOffset(list) > 20 && abs((list.state.line?.midY ?? 0) - min(above.value.maxY, 399)) < 0.1)
            list.drop(point)
            list.turn()
            let next = order[(order.firstIndex(of: above.key) ?? 0) + 1]
            #expect(list.model.moves == [MoveEnd(itemID: 5, groupID: 0, nextItemID: next)])
            // As they stood, or all higher by the least that shows the item: its row is 40 high.
            let row = try #require(list.state.rowRecords[5]?.row?.frame), wasSeen = rows[5] != nil
            #expect(row.minY >= 0 && row.maxY <= max(400, above.value.maxY), "the item is seen: \(row)")
            let moved = above.value.maxY - row.minY
            #expect(wasSeen ? moved == 40 : moved == max(0, min(40, above.value.maxY + 40 - 400)), "moved by \(moved)")
            for (id, frame) in rows where id != 5 && frame.minY < 360 && frame.minY > 80 {
                let shift = wasSeen ? (id > above.key ? 0 : id > 5 ? 40 : 0) : (id > above.key ? moved - 40 : moved)
                if frame.offsetBy(dx: 0, dy: -shift).minY < 360 { #expect(list.state.rowRecords[id]?.row?.frame == frame.offsetBy(dx: 0, dy: -shift), "\(id)") }
            }
            let first = list.state.rowRecords.compactMapValues(\.row?.frame)
            list.waitUntilStill(10)
            #expect(list.state.rowRecords.compactMapValues(\.row?.frame) == first, "nothing moves after the first frame")
            #expect(list.state.rowRecords.values.allSatisfy { $0.isDimmed != true } && list.pixelRows(of: .green) == nil)
        }

        /// The same with rows that end between two pixels: the list goes back by the least that shows the item.
        @Test(arguments: [true, false], [1.0, 2]) func aDropAtTheEdgeBetweenRowsThatEndBetweenPixelsIsSeenAtOnce(isAtLowerEdge: Bool, scale: CGFloat) throws {
            for heights in [[30.6], [28.25], [30.6, 28.25]] as [[CGFloat]] { for spacing in [0, 7.3] as [CGFloat] {
                let height: (Int) -> CGFloat = { heights[$0 % heights.count] }
                var dropsWithItemNotSeen: [String] = []
                for frames in [150, 187, 230, 262] {
                    let list = HiddenWindowList(.twentyGroupsOf500(height: height), spacing: spacing, scale: scale)
                    defer { list.close() }
                    if !isAtLowerEdge { list.scroll(to: 6_000); list.waitUntilStill(20) }
                    let start = try #require(list.state.rowRecords.values.compactMap { $0.row?.frame }.filter { $0.minY > 200 }.min { $0.minY < $1.minY })
                    try dropAtTheEdge(list, from: CGPoint(x: 40, y: start.midY), isAtLowerEdge: isAtLowerEdge, frames: frames, spacing: spacing, height: height, isTight: true, dropsWithItemNotSeen: &dropsWithItemNotSeen)
                }
                #expect(dropsWithItemNotSeen.isEmpty, "\(heights) by \(spacing): \(dropsWithItemNotSeen)")
            } }
        }

        /// - Parameters:
        ///   - isTight: whether the list has to go back by the least that shows the item, to a point.
        ///   - isEveryRowChecked: whether each row that was seen has to be where a list that stands has it.
        ///   - dropsWithItemNotSeen: gets the drops after which the item is not seen.
        func dropAtTheEdge(_ list: HiddenWindowList, from start: CGPoint, isAtLowerEdge: Bool, frames: Int, spacing: CGFloat, height heightOf: (Int) -> CGFloat, isCounted: Bool = true, isTight: Bool = false, isEveryRowChecked: Bool = false, dropsWithItemNotSeen: inout [String]) throws {
            let point = isAtLowerEdge ? atLowerEdge : atUpperEdge
            list.hold(from: start, at: point)
            let item = try #require(list.state.heldItemID)
            try runEdgeScroll(list, frames: frames)
            list.hold(from: start, at: point)
            let rows = list.state.rowRecords.compactMapValues(\.row?.frame), order = list.model.groups.flatMap { $0.items.map(\.id) }
            #expect(rows[item] == nil, "its own row is out of sight")
            list.model.rowEvaluationCount = 0
            list.drop(point)
            list.turn()
            // Each row that has come in once, and once more as it sets its own state.
            let new = list.state.rowRecords.keys.count { rows[$0] == nil }
            if isCounted { #expect(list.model.rowEvaluationCount <= new * 2 + 2, "\(frames) frames: \(list.model.rowEvaluationCount) rows evaluated, \(new) are new") }
            let move = try #require(list.model.moves.first), name = "\(frames) frames, item \(item) before \(move.destination.nextItemID ?? -1)"
            let height = heightOf(item)
            let next = try #require(move.destination.nextItemID), last = order[(order.firstIndex(of: next) ?? 1) - 1]
            // Where the line was, also when that is outside of the view.
            let above = rows[last]?.maxY, below = rows[next]?.minY
            // Where the item is when the list stands as before: it ends at the line at the lower edge, and starts there at the upper one.
            let edge = try #require(isAtLowerEdge ? above ?? below.map { $0 - spacing } : below ?? above.map { $0 + spacing })
            let old = isAtLowerEdge ? edge - height ... edge : edge ... edge + height
            guard let row = list.state.rowRecords[item]?.row?.frame, min(row.maxY, 400) - max(row.minY, 0) >= min(height, 8) - 0.01 else {
                dropsWithItemNotSeen.append("\(name), the line was at \(edge)")
                return
            }
            #expect(abs(row.height - height) < 0.01)
            if isEveryRowChecked {
                let others = rows.filter { $0.key != item && $0.value.maxY > 0 && $0.value.minY < 400 }
                let shifts = others.compactMap { id, old in list.state.rowRecords[id]?.row.map { $0.frame.minY - old.minY } }
                // Nothing, or the height of the item and a space, up or down, unless the list had to go further to show
                // all of the item.
                let wrong = shifts.filter { shift in ![0, -height - spacing, height + spacing].contains { abs(shift - $0) <= 1 } }
                // At either edge: beside a row higher than the list the place is not at the pointer's.
                #expect(!shifts.isEmpty && (wrong.isEmpty || abs(row.minY) <= 1 || abs(row.maxY - 400) <= 1), "\(name): \(row), others by \(Set(wrong))")
            }
            // As a whole when it was seen as a whole there.
            let isWhole = row.minY >= -0.6 && row.maxY <= 400.6
            // Out of sight where the list stood: then it goes further, by the least that shows all of the item.
            if min(old.upperBound, 400) - max(old.lowerBound, 0) < min(height, 8) {
                // Or no more than a row and a space from there, where SwiftUI put it: beside a row that fills the view.
                let isAtEdge = abs(old.upperBound < 200 ? row.minY : row.maxY - 400) <= 1.01
                #expect(isWhole && (isAtEdge || abs(row.minY - old.lowerBound) <= height + spacing + 0.6), "\(name): \(row), before \(old)")
            } else if isTight {
                // Below the line, as SwiftUI puts it, or as far up as it takes to be seen. The other way round it is the
                // same above the first row that is seen, and right at the line below that one.
                let wanted = isAtLowerEdge ? [max(edge, min(edge + spacing + height, 400))] : [edge, min(edge, max(edge - spacing - height, 0))]
                #expect(wanted.contains { abs((isAtLowerEdge ? row.maxY : row.minY) - $0) <= 1.01 }, "\(name): \(row), the line at \(edge), wanted \(wanted)")
            }
            if min(old.upperBound, 400) - max(old.lowerBound, 0) >= min(height, 8) {
                // At most as far as where the list stood, and at most a row and a space from it.
                #expect(isWhole || abs(row.minY - old.lowerBound) <= spacing + 0.6, "\(name): \(row), before \(old)")
                if old.lowerBound >= 0, old.upperBound <= 400 { #expect(isWhole, "\(name): \(row), before \(old)") }
                let distance = isAtLowerEdge ? row.minY - old.lowerBound : old.lowerBound - row.minY
                #expect(distance >= -spacing - 0.6 && distance <= height + spacing + 0.6, "\(name): \(row), before \(old)")
            }
            if item == 5, isWhole { #expect(list.pixelRows(of: .red).map { $0.count } ?? 0 >= Int(height) - 1, "\(name)") }
            list.waitUntilStill(10)
            #expect(list.state.rowRecords[item]?.row?.frame == row, "\(name): nothing moves later")
        }

        /// The app has an order of its own, or takes no move: then the list stands as it does without the library.
        @Test(arguments: [true, false], ["further on in the group", "in another group", "where it was"])
        func anItemThatIsPutElsewhereScrollsNothing(isAtLowerEdge: Bool, to: String) throws {
            for (isMixed, frames) in [(false, 130), (false, 201), (true, 150), (true, 222), (true, 260)] {
                func rows(_ isDropped: Bool) throws -> (rows: [Int: CGRect], scrollOffset: CGFloat) {
                    let list = HiddenWindowList(.twentyGroupsOf500(height: isMixed ? mixed : { _ in 40 })), start = isAtLowerEdge ? pointInItem5 : CGPoint(x: 40, y: 300), point = isAtLowerEdge ? atLowerEdge : atUpperEdge
                    defer { list.close() }
                    if !isAtLowerEdge { list.scroll(to: 15_000); list.waitUntilStill(20) }
                    list.hold(from: start, at: point)
                    try runEdgeScroll(list, frames: frames)
                    list.hold(from: start, at: point)
                    let item = try #require(list.state.heldItemID)
                    #expect(list.state.rowRecords[item] == nil, "its own row is out of sight")
                    let groupIndex = try #require(list.model.groups.firstIndex { $0.items.contains { $0.id == item } })
                    // Past the place, and out of sight too.
                    let aim: (groupIndex: Int, before: Int)? = switch to {
                    case "further on in the group": (groupIndex, groupIndex * 500 + (isAtLowerEdge ? 450 : 1))
                    case "in another group": (groupIndex + 2, (groupIndex + 2) * 500 + 7)
                    default: nil
                    }
                    list.model.onMove = { model, _ in
                        guard let aim else { return }
                        MoveEnd(itemID: item, groupID: aim.groupIndex, nextItemID: aim.before).apply(to: &model.groups, items: \.items)
                    }
                    if isDropped { list.drop(point) } else {
                        list.state.cancel()
                        list.model.onMove(list.model, try #require(MoveEnd(itemID: item, groupID: 0, nextItemID: nil).move(in: list.model.groups, items: \.items)))
                    }
                    list.turn()
                    #expect(list.model.moves.count == (isDropped ? 1 : 0))
                    return (list.state.rowRecords.compactMapValues(\.row?.frame), scrollOffset(list))
                }
                let ours = try rows(true), withoutDrag = try rows(false)
                #expect(ours.rows == withoutDrag.rows && ours.scrollOffset == withoutDrag.scrollOffset, "\(frames): the list is at \(ours.scrollOffset), without the library at \(withoutDrag.scrollOffset)")
            }
        }

        /// Well inside the view it is the same as when the app makes the move by itself, with no drag.
        @Test(arguments: [false, true]) func aDropInsideMovesNothingMore(isMixed: Bool) throws {
            for frames in [40, 77, 130, 200, 260] {
                func rows(_ isDropped: Bool) throws -> (rows: [Int: CGRect], scrollOffset: CGFloat, evaluated: Int) {
                    let list = HiddenWindowList(.twentyGroupsOf500(height: isMixed ? mixed : { _ in 40 })), point = CGPoint(x: 40, y: 200)
                    defer { list.close() }
                    list.hold(from: pointInItem5, at: atLowerEdge)
                    try runEdgeScroll(list, frames: frames)
                    list.hold(from: pointInItem5, at: point)
                    list.waitUntilStill(2)
                    list.model.rowEvaluationCount = 0
                    if isDropped { list.drop(point) } else {
                        let line = try #require(list.state.line).midY, order = list.model.groups[0].items.map(\.id)
                        let last = try #require(list.state.rowRecords.compactMapValues(\.row?.frame).first { abs($0.value.maxY - line) < 0.6 }).key
                        let item = try #require(list.state.heldItemID)
                        list.state.cancel()
                        MoveEnd(itemID: item, groupID: 0, nextItemID: order[(order.firstIndex(of: last) ?? 0) + 1]).apply(to: &list.model.groups, items: \.items)
                    }
                    list.turn()
                    return (list.state.rowRecords.compactMapValues(\.row?.frame), scrollOffset(list), list.model.rowEvaluationCount)
                }
                let ours = try rows(true), withoutDrag = try rows(false)
                #expect(ours.rows == withoutDrag.rows && ours.scrollOffset == withoutDrag.scrollOffset && ours.evaluated <= withoutDrag.evaluated, "\(frames): \(ours.scrollOffset) \(withoutDrag.scrollOffset), \(ours.evaluated) \(withoutDrag.evaluated)")
            }
        }

        /// The whole way with the mouse: the release itself comes from the gesture.
        @Test(arguments: [0, 1, 2, 3, 4, 5], [0, 12] as [CGFloat]) func aDropAtTheEdgeWithTheMouseIsSeenAtOnce(more: Int, spacing: CGFloat) async throws {
            let state = DragState<Int, Int>(), model = ListModel.twentyGroupsOf500(), host = NSHostingView(rootView: TestList<EmptyView>(model: model, state: state, spacing: spacing, preview: nil))
            let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            // An event tells of no end of its work: the list has to have stood still for some turns.
            func waitUntilStill() async throws { try await sleepUntil(stillTurns: 5, snapshot: { DragSnapshot(state) }, turn: host.layoutSubtreeIfNeeded) }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
            }
            try await waitUntilStill()
            for y in [225, 240, 300, 397, 397] as [CGFloat] { try mouse(y == 225 ? .leftMouseDown : .leftMouseDragged, y); try await waitUntilStill() }
            let edges = try #require(state.overlay).edgeScroller, item = try #require(state.heldItemID)
            // Its own row is out of sight, and then one step of 7.5 more each time.
            var steps = 0
            for _ in 0..<400 where edges.isRunning && steps <= more {
                edges.step(seconds: 1 / 120)
                host.layoutSubtreeIfNeeded()
                // Not a wait for anything: the thread is SwiftUI's for a moment, as between two frames.
                try await Task.sleep(for: .milliseconds(1))
                if state.rowRecords[item] == nil { steps += 1 }
            }
            #expect(state.heldItemID == item && state.rowRecords[item] == nil, "its row is not out of sight after 400 steps at most: \(steps) past it")
            let place = try #require(DropPlace.findIgnoringEmptyGroups(at: CGPoint(x: 40, y: 397), in: nil, rows: state.rowRecords.values.compactMap(\.row)))
            let beside = try #require(state.rowRecords[place.rowID]?.row?.frame), line = place.isAfter ? beside.maxY : beside.minY
            // What is there when the main thread is about to sleep for the first time after the release: it is drawn then.
            var first: CGRect?
            let sleeps = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, false, 0) { _, _ in
                MainActor.assumeIsolated { first = state.rowRecords[item]?.row?.frame }
            }
            func release() throws {
                try mouse(.leftMouseUp, 397)
                CFRunLoopAddObserver(CFRunLoopGetMain(), sleeps, .commonModes)
                CFRunLoopRunInMode(.defaultMode, 0, false)
            }
            try release()
            let row = try #require(first, "line \(line)")
            #expect(model.moves.count == 1 && row.maxY >= line - spacing - 0.6 && row.minY <= line + spacing + 0.6, "\(row), line \(line)")
            #expect(row.maxY <= max(400, line) + 0.6 && row.minY < 397, "\(row), line \(line)")
            try await waitUntilStill()
            #expect(state.rowRecords[item]?.row?.frame == row, "nothing moves later")
        }

        @Test func aListThatIsAllSeenNeverScrolls() throws {
            let list = HiddenWindowList(short(6))
            defer { list.close() }
            for point in [atLowerEdge, atUpperEdge] {
                list.hold(from: pointInItem5, at: point)
                #expect(try !edges(list).isRunning)
                for _ in 0..<30 { try edges(list).step(seconds: 1 / 120); list.turn() }
                #expect(scrollOffset(list) == 0)
            }
            list.drop(.zero)
        }

        /// An item comes in at the end while the list waits there.
        @Test func whatIsAddedAtTheEndIsScrolledToToo() throws {
            let list = HiddenWindowList(short())
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: 1_000)
            let offsetBefore = scrollOffset(list)
            #expect(try !edges(list).isRunning)
            list.model.groups[0].items += (100..<110).map { Item(id: $0) }
            list.waitUntilStill()
            try runEdgeScroll(list, frames: 1_000)
            #expect(abs(scrollOffset(list) - offsetBefore - 400) < 0.5 && list.state.rowRecords[109] != nil)
            list.drop(.zero)
        }

        /// A drag that is not told its end when the list is taken away leaves nothing running.
        @Test func aListThatGoesAwayStops() throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            list.hold(from: pointInItem5, at: atLowerEdge)
            let edges = try edges(list)
            #expect(edges.isRunning)
            list.close()
            #expect(!edges.isRunning)
        }

        // MARK: Which list

        /// Any view in a window that is never shown.
        private func hostInHiddenWindow(_ view: some View, size: CGSize = CGSize(width: 600, height: 400), style: NSWindow.StyleMask = [.titled]) -> (window: NSWindow, view: NSHostingView<AnyView>) {
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: AnyView(view))
            host.sizingOptions = []
            host.sceneBridgingOptions = [.all]
            window.contentView = host
            turnUntil("the lists are placed", stillTurns: 20, snapshot: { self.scrollViewFrames(host) }, condition: { self.scrollViews(in: host).contains { ($0.documentView?.frame.height ?? 0) > 0 } }) {
                host.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0.003, false)
            }
            return (window, host)
        }

        private func scrollViews(in view: NSView) -> [NSScrollView] {
            ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews)
        }

        /// Where each scroll view stands, and how large what is in it is.
        private func scrollViewFrames(_ view: NSView) -> [CGRect] { scrollViews(in: view).flatMap { [$0.contentView.bounds, $0.documentView?.frame ?? .zero] } }

        /// Holds there until the list scrolls no further.
        private func holdToTheEnd(_ state: DragState<Int, Int>, _ from: CGPoint, at point: CGPoint, in view: NSView, sourceLocation: SourceLocation = #_sourceLocation) throws {
            var last: [CGRect] = []
            for _ in 0..<40 {
                try hold(state, from, at: point, in: view)
                if scrollViewFrames(view) == last { return }
                last = scrollViewFrames(view)
            }
            Issue.record("the list still scrolls after 40 holds of half a second at \(point)", sourceLocation: sourceLocation)
        }

        private func rows(_ ids: Range<Int>, in group: Int = 0) -> some View {
            LazyVStack(spacing: 0) {
                LazyReorderForEach(ids.map { Item(id: $0) }, in: group) { Text("\($0.id)").frame(maxWidth: .infinity).frame(height: 40) }
            }
        }

        private func container(_ state: DragState<Int, Int>) -> ReorderContainer<Item, Int, EmptyView> {
            ReorderContainer(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: nil, state: state)
        }

        /// Holds the item under one point at another one for half a second.
        private func hold(_ state: DragState<Int, Int>, _ from: CGPoint, at point: CGPoint, in view: NSView) throws {
            let edges = try #require(state.overlay).edgeScroller
            for _ in 0..<2 { state.drag(from: from, to: point, takesPicture: true) }
            for _ in 0..<60 where edges.isRunning {
                edges.step(seconds: 1 / 120)
                view.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0, false)
            }
        }

        @Test func onlyTheListUnderThePointerScrolls() throws {
            let state = DragState<Int, Int>()
            let (window, view) = hostInHiddenWindow(HStack(spacing: 0) { ScrollView { rows(0..<100) }; ScrollView { rows(100..<200, in: 1) } }.modifier(container(state)))
            defer { window.contentView = nil }
            let lists = scrollViews(in: view).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            #expect(lists.count == 2)
            func scrollOffsets() -> [CGFloat] { lists.map { $0.contentView.bounds.minY } }
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 100, y: 397), in: view)
            let first = scrollOffsets()
            #expect(first[0] > 100 && first[1] == 0)
            // Straight from one edge to the other: from nothing again, not at the speed of the first.
            for _ in 0..<2 { state.drag(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 500, y: 397), takesPicture: true) }
            for _ in 0..<6 { state.overlay?.edgeScroller.step(seconds: 1 / 120) }
            #expect(scrollOffsets()[1] > 0 && scrollOffsets()[1] < 6, "\(scrollOffsets())")
            // Over the other one, in one movement.
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 500, y: 397), in: view)
            #expect(scrollOffsets()[0] == first[0] && scrollOffsets()[1] > 100)
            state.cancel()
        }

        /// The container inside the scroll view: that one is the app's, not the list's.
        @Test func aScrollViewAroundTheContainerIsLeftAlone() throws {
            let state = DragState<Int, Int>()
            let (window, view) = hostInHiddenWindow(ScrollView { rows(0..<100).modifier(container(state)) })
            defer { window.contentView = nil }
            // It could scroll: what is in it is far longer than what is seen.
            #expect(scrollViews(in: view).map { ($0.documentView?.frame.height ?? 0) > 2_000 } == [true])
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 100, y: 397), in: view)
            #expect(state.heldItemID == 5 && state.line != nil && scrollViews(in: view).map { $0.contentView.bounds.minY } == [0])
            #expect(state.overlay?.edgeScroller.isRunning == false)
            state.cancel()
        }

        /// A row with a scrolling text in it does not catch the pointer.
        @Test func aTextThatScrollsInARowIsNotTheList() throws {
            let state = DragState<Int, Int>(), long = String(repeating: "line\n", count: 60)
            let list = ScrollView {
                LazyVStack(spacing: 0) {
                    LazyReorderForEach((0..<40).map { Item(id: $0) }, in: 0) { _ in TextEditor(text: .constant(long)).frame(height: 100) }
                }
            }
            let (window, view) = hostInHiddenWindow(list.modifier(container(state)))
            defer { window.contentView = nil }
            let all = scrollViews(in: view)
            #expect(all.count > 3, "each text has one")
            try hold(state, CGPoint(x: 100, y: 150), at: CGPoint(x: 100, y: 390), in: view)
            #expect(state.heldItemID == 1 && all[0].contentView.bounds.minY > 100 && all.dropFirst().allSatisfy { $0.contentView.bounds.minY <= 0 })
            state.cancel()
        }

        /// Nor when the list has nothing to scroll and only the text has.
        @Test func aTextInAListThatIsAllSeenStaysWhereItIs() throws {
            let state = DragState<Int, Int>(), long = String(repeating: "line\n", count: 60)
            let list = ScrollView {
                LazyVStack(spacing: 0) {
                    LazyReorderForEach((0..<3).map { Item(id: $0) }, in: 0) { _ in TextEditor(text: .constant(long)).frame(height: 110) }
                }
            }
            let (window, view) = hostInHiddenWindow(list.modifier(container(state)))
            defer { window.contentView = nil }
            let all = scrollViews(in: view), before = all.map { $0.contentView.bounds.minY }
            #expect(all.count == 4 && all.dropFirst().allSatisfy { ($0.documentView?.frame.height ?? 0) > 200 })
            for y in [325, 225, 5] as [CGFloat] {
                try hold(state, CGPoint(x: 100, y: 150), at: CGPoint(x: 100, y: y), in: view)
                #expect(all.map { $0.contentView.bounds.minY } == before, "at \(y)")
            }
            #expect(state.heldItemID == 1)
            state.cancel()
        }

        @Observable final class Lock { var isOn = true }
        private struct Locked<Content: View>: View {
            let lock: Lock
            let content: Content
            var body: some View { content.scrollDisabled(lock.isOn) }
        }

        /// A list the app has locked stays where it is. The container sees it when `scrollDisabled` is around it.
        @Test func aListThatMayNotScrollDoesNot() throws {
            let state = DragState<Int, Int>(), lock = Lock()
            let (window, view) = hostInHiddenWindow(Locked(lock: lock, content: ScrollView { rows(0..<100) }.modifier(container(state))))
            defer { window.contentView = nil }
            let clip = scrollViews(in: view)[0].contentView, start = CGPoint(x: 100, y: 200), end = CGPoint(x: 100, y: 397)
            // Six turns at least: that a locked list does not run has nothing to wait for.
            func set(_ isOn: Bool, until isSo: () -> Bool = { true }) {
                lock.isOn = isOn
                turnUntil("the list scrolls again, unlocked", stillTurns: 6, snapshot: { state.overlay?.edgeScroller.isRunning }, condition: isSo) {
                    view.layoutSubtreeIfNeeded()
                    CFRunLoopRunInMode(.defaultMode, 0.003, false)
                }
            }
            try hold(state, start, at: end, in: view)
            #expect(clip.bounds.minY == 0 && state.line != nil && state.overlay?.edgeScroller.isRunning == false)
            // Unlocked while the item is held at the edge, and locked again.
            set(false) { state.overlay?.edgeScroller.isRunning == true }
            #expect(state.overlay?.edgeScroller.isRunning == true)
            try hold(state, start, at: end, in: view)
            let offsetBefore = clip.bounds.minY
            #expect(offsetBefore > 100)
            set(true)
            try hold(state, start, at: end, in: view)
            #expect(clip.bounds.minY == offsetBefore && state.overlay?.edgeScroller.isRunning == false)
            state.cancel()
        }

        /// Rows are seen in the margins too: held there it is as at the edge of the rows beside it.
        @Test(arguments: [Edge.Set.vertical, .all]) func theMarginsBelongToTheList(margins: Edge.Set) throws {
            let state = DragState<Int, Int>()
            var moves: [LazyReorderMove<Int, Int>] = []
            let list = ScrollView { rows(0..<60) }.contentMargins(margins, 20)
            let (window, view) = hostInHiddenWindow(list.modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { moves.append($0) }, preview: nil, state: state)))
            defer { window.contentView = nil }
            let stage = try #require(state.overlay), height = stage.bounds.height, x: CGFloat = margins == .all ? 6 : 100
            let start = CGPoint(x: 100, y: 200)
            #expect(state.rowRecords.values.first?.row?.viewport?.minY == 20)
            try hold(state, start, at: CGPoint(x: x, y: height / 2), in: view)
            #expect(state.line != nil, "also beside the rows")
            let searches = stage.edgeScroller.searchCount
            for y in stride(from: height - 18, to: height - 1, by: 0.5) {
                state.drag(from: start, to: CGPoint(x: x, y: y), takesPicture: true)
                #expect(state.line != nil && stage.edgeScroller.isRunning, "at \(y)")
            }
            #expect(stage.edgeScroller.searchCount <= searches + 1, "looked for once, not at every move")
            try holdToTheEnd(state, start, at: CGPoint(x: x, y: height - 2), in: view)
            #expect(abs((state.rowRecords[59]?.row?.frame.maxY ?? 0) - (height - 20)) < 0.6 && !stage.edgeScroller.isRunning, "to the end")
            #expect(abs((state.line?.maxY ?? 0) - (height - 20)) < 0.6)
            try holdToTheEnd(state, start, at: CGPoint(x: x, y: 2), in: view)
            #expect(state.rowRecords[0]?.row?.frame.minY == 20 && !stage.edgeScroller.isRunning, "to the start")
            // The last point may be told with the release only.
            state.drop(at: CGPoint(x: x, y: 3)) { moves.append($0) }
            #expect(moves == [MoveEnd(itemID: 4, groupID: 0, nextItemID: 0)])
        }

        /// What lies over the list is not the list, also when the list has margins, and whether it catches clicks or not.
        @Test(arguments: ["bar", "clear bar", "overlay"]) func whatLiesOverTheListIsOutside(kind: String) throws {
            let state = DragState<Int, Int>(), list = ScrollView { rows(0..<60) }
            let covered: AnyView = switch kind {
            case "bar": AnyView(list.contentMargins(.vertical, 20).safeAreaInset(edge: .bottom, spacing: 0) { Color.gray.frame(height: 50) })
            case "clear bar": AnyView(list.contentMargins(.vertical, 20).safeAreaInset(edge: .bottom, spacing: 0) { Text("bar").frame(height: 50) })
            default: AnyView(list.contentMargins(.vertical, 50).overlay(alignment: .bottom) { Color.gray.frame(height: 50) })
            }
            let (window, view) = hostInHiddenWindow(covered.modifier(container(state)))
            defer { window.contentView = nil }
            let stage = try #require(state.overlay), clip = scrollViews(in: view)[0].contentView, start = clip.bounds.minY, from = CGPoint(x: 100, y: 200)
            for y in [45, 25, 5] as [CGFloat] {
                try hold(state, from, at: CGPoint(x: 100, y: stage.bounds.height / 2), in: view)
                try hold(state, from, at: CGPoint(x: 100, y: stage.bounds.height - y), in: view)
                #expect(clip.bounds.minY == start && state.line == nil && state.heldItemID != nil, "\(y) above the edge")
            }
            // It could have scrolled.
            try hold(state, from, at: CGPoint(x: 100, y: stage.bounds.height - (kind == "overlay" ? 53 : 65)), in: view)
            #expect(clip.bounds.minY > start + 50 && state.line != nil)
            state.cancel()
        }

        @Observable final class OwnScrollPosition { var position = ScrollPosition(idType: Int.self) }
        private struct ListWithOwnScrollPosition<Content: View>: View {
            @Bindable var own: OwnScrollPosition
            let content: Content
            var body: some View { content.scrollPosition($own.position) }
        }

        @Test func anAppWithAScrollPositionOfItsOwnWorks() throws {
            let state = DragState<Int, Int>(), own = OwnScrollPosition()
            let (window, view) = hostInHiddenWindow(ListWithOwnScrollPosition(own: own, content: ScrollView { rows(0..<100) }).modifier(container(state)))
            defer { window.contentView = nil }
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 100, y: 397), in: view)
            #expect(scrollViews(in: view)[0].contentView.bounds.minY > 100 && state.heldItemID == 5 && state.line != nil)
            state.cancel()
            own.position.scrollTo(y: 0)
            turnUntil("the app has scrolled to the start", stillTurns: 20, snapshot: { self.scrollViewFrames(view) }, condition: { self.scrollViews(in: view)[0].contentView.bounds.minY == 0 }) {
                view.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0.003, false)
            }
            #expect(scrollViews(in: view)[0].contentView.bounds.minY == 0, "the app still scrolls it")
        }

        /// Under a toolbar, beside a sidebar and above a bar of the app: the edges are those that are seen.
        @Test func theEdgesAreWhereTheListIsSeen() throws {
            let state = DragState<Int, Int>()
            let list = ScrollView { rows(0..<60) }.safeAreaInset(edge: .bottom, spacing: 0) { Color.gray.frame(height: 50) }.modifier(container(state))
            let (window, view) = hostInHiddenWindow(NavigationSplitView { Text("side") } detail: { list.toolbar { Button("One") {} } }, style: [.titled, .fullSizeContentView])
            defer { window.contentView = nil }
            let stage = try #require(state.overlay), seen = try #require(state.rowRecords.values.first?.row?.viewport)
            let clip = try #require(scrollViews(in: view).first { $0.convert($0.bounds, to: stage).intersects(seen) && ($0.documentView?.frame.height ?? 0) > 2_000 }?.contentView)
            #expect(stage.convert(clip.bounds, from: clip).minY < seen.minY && seen.maxY == stage.bounds.maxY - 50, "part of the list is covered")
            let start = CGPoint(x: 100, y: seen.midY)
            try hold(state, start, at: CGPoint(x: 100, y: seen.maxY - 40), in: view)
            let first = clip.bounds.minY
            #expect(first > clip.contentInsets.top * -1 + 20)
            try holdToTheEnd(state, start, at: CGPoint(x: 100, y: seen.maxY - 3), in: view)
            #expect(abs((state.rowRecords[59]?.row?.frame.maxY ?? 0) - seen.maxY) < 0.5, "to the end")
            try holdToTheEnd(state, start, at: CGPoint(x: 100, y: seen.minY + 3), in: view)
            #expect(state.rowRecords[0]?.row?.frame.minY == seen.minY && state.overlay?.edgeScroller.isRunning == false, "to the start")
            state.cancel()
        }
    }
}
