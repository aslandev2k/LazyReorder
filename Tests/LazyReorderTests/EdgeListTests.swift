import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

extension ShownListTests {
    /// Lists in a window that is never shown, 300 wide and 400 high, that scroll by themselves while an item is
    /// held. No display calls for a frame there, so each test makes its own steps: 120 a second.
    @Suite struct EdgeListTests {
        private let five = CGPoint(x: 40, y: 250), low = CGPoint(x: 40, y: 397), high = CGPoint(x: 40, y: 3)
        private let mixed: (Int) -> CGFloat = { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] }

        private func short(_ count: Int = 40, height: (Int) -> CGFloat = { _ in 40 }) -> Model {
            Model([Part(id: 0, items: (0..<count).map { Item(id: $0, height: height($0)) })])
        }
        private func edges(_ list: ShownList) throws -> EdgeScroller { try #require(list.state.stage).edges }
        private func place(_ list: ShownList) -> CGFloat { list.scroller?.contentView.bounds.minY ?? -1 }
        private func end(_ list: ShownList) -> CGFloat { (list.scroller?.documentView?.frame.height ?? 0) - ShownList.size.height }

        private func scroll(_ list: ShownList, frames: Int, seen: () -> Void = {}) throws {
            let edges = try edges(list)
            for _ in 0..<frames where edges.isRunning {
                edges.step(seconds: 1 / 120)
                list.turn()
                seen()
            }
        }

        /// The line the rows on screen ask for, worked out anew.
        private func line(_ list: ShownList, at point: CGPoint) -> CGRect? {
            DropPlace.find(at: point, in: list.state.bounds, rows: list.state.links.values.compactMap(\.row))?.line
        }

        @Test(arguments: [false, true]) func reachesTheVeryEndAndStart(isMixed: Bool) throws {
            let list = ShownList(short(120, height: isMixed ? mixed : { _ in 40 }))
            defer { list.close() }
            list.drag(five, low)
            #expect(try edges(list).isRunning)
            try scroll(list, frames: 2_000)
            #expect(place(list) > 3_000 && abs(place(list) - end(list)) < 0.5)
            let last = try #require(list.state.links[119]?.row?.frame)
            #expect(abs(last.maxY - 400) < 0.5)
            // Nothing left to do: no frame is asked for any more, also when the pointer trembles.
            #expect(try !edges(list).isRunning)
            list.drag(five, CGPoint(x: 41, y: 398))
            #expect(try !edges(list).isRunning)

            list.drag(five, high)
            #expect(try edges(list).isRunning)
            try scroll(list, frames: 2_000)
            #expect(place(list) == 0 && list.state.held != nil)
            #expect(try !edges(list).isRunning)
            list.drop(high)
        }

        @Test func anItemGoesToTheEndAndBackToTheStart() throws {
            let list = ShownList(short())
            defer { list.close() }
            list.drag(five, low)
            try scroll(list, frames: 1_000)
            list.drop(low)
            list.settle()
            #expect(list.model.moves == [LazyReorderMove(item: 5, group: 0, before: nil)])
            #expect(list.rows(.red) == 360...399 && abs(place(list) - end(list)) < 0.5)
            list.drag(CGPoint(x: 40, y: 380), high)
            try scroll(list, frames: 1_000)
            // Over the heading, so before the first one.
            list.drop(high)
            list.settle()
            #expect(list.model.moves.last == LazyReorderMove(item: 5, group: 0, before: 0) && list.model.parts[0].items.map(\.id) == [5, 0, 1, 2, 3, 4] + (6..<40))
            #expect(list.rows(.red) == 36...75 && place(list) == 0)
        }

        /// Down through rows that were never built, and up from the middle through others, of all heights.
        @Test(arguments: [false, true]) func theLineIsRightAtEveryStepAndNoRowJumps(isMixed: Bool) throws {
            let list = ShownList(.long(isMixed ? mixed : { _ in 40 }))
            defer { list.close() }
            list.drag(CGPoint(x: 40, y: 50), CGPoint(x: 40, y: 200))
            // Far down without passing what lies in between.
            list.scroll(to: 90_000)
            list.settle(20)
            for (point, sign) in [(high, -1.0), (low, 1)] {
                list.drag(CGPoint(x: 40, y: 50), point)
                var wrong = 0, jumps = 0, most = 0, steps = 0, way = 0.0
                var before = list.state.links.compactMapValues(\.row?.frame)
                try scroll(list, frames: 400) {
                    let now = list.state.links.compactMapValues(\.row?.frame)
                    if list.state.line == nil || list.state.line != line(list, at: point) { wrong += 1 }
                    // The rows that were seen have all moved by the same, and by no more than one step can be.
                    let moved = before.compactMap { id, old in old.maxY > 0 && old.minY < 400 ? now[id].map { old.minY - $0.minY } : nil }
                    let step = moved.first ?? .infinity
                    if moved.contains(where: { abs($0 - step) > 0.6 }) || step * sign < 0 || abs(step) > 31 { jumps += 1 }
                    way += step
                    most = max(most, list.state.links.count)
                    steps += 1
                    before = now
                }
                #expect(wrong == 0 && jumps == 0 && steps == 400, "\(sign)")
                #expect(way * sign > 2_000, "it did scroll: \(way)")
                #expect(most <= (isMixed ? 20 : 14), "only rows near the visible area are built: \(most)")
            }
            #expect(list.state.held == 0 && list.model.moves.isEmpty)
            list.drop(.zero)
        }

        /// The pointer stands still, the row of the item is taken down and comes back.
        @Test func thePictureStaysAndTheRowComesBackDimmed() throws {
            let list = ShownList(.long())
            defer { list.close() }
            list.drag(five, low)
            let picture = try #require(list.state.stage?.heldLayer), corner = picture.frame.origin
            try scroll(list, frames: 240)
            #expect(list.state.links[5] == nil && list.state.held == 5 && place(list) > 1_000)
            #expect(list.state.stage?.heldLayer === picture && picture.frame.origin == corner)
            list.drag(five, high)
            #expect(picture.frame.origin.y == -11)
            var first: CGRect?, pale = 0, full = 0
            try scroll(list, frames: 1_000) {
                // Below the picture that is held, whole or in part.
                guard let row = list.state.links[5]?.row?.frame, row.maxY > 40, row.minY < 400 else { return }
                first = first ?? row
                let color = list.picture().colorAt(x: 290, y: Int(row.maxY) - 3)
                if abs((color?.alphaComponent ?? 0) - 0.4) < 0.03 { pale += 1 } else { full += 1 }
            }
            #expect((first?.minY ?? 999) < 40 && pale > 20 && full == 0, "first seen at \(first as Any), \(pale) dimmed, \(full) not")
            #expect(place(list) == 0 && list.rows(.pale) != nil)
            list.drop(high)
            list.settle()
            #expect(list.rows(.pale) == nil && list.model.moves == [LazyReorderMove(item: 5, group: 0, before: 0)])
        }

        private final class Reads { var count = 0 }
        private struct Thing: Identifiable {
            let number: Int
            let reads: Reads
            var id: Int { reads.count += 1; return number }
        }

        /// The same pointer moves and the same steps in a list of 200 and one of 20,000: as much is done.
        @Test func noWorkGrowsWithTheList() throws {
            func work(_ count: Int, isFirst: Bool = false) throws -> (evaluated: Int, wrapped: Int, read: Int, searches: Int, built: Int) {
                let list = ShownList(short(count)), reads = Reads()
                defer { list.close() }
                // What the library itself reads of the items, not what SwiftUI does.
                list.state.note(GroupItems((0..<count).map { Thing(number: $0, reads: reads) }), for: 0)
                // The rows look for their items once after a change of the data: here, and not in the next turn.
                list.state.follow()
                list.drag(five, CGPoint(x: 40, y: 200))
                let edges = try edges(list), before = edges.searches
                (list.model.rowsEvaluated, list.state.rowsChecked, reads.count) = (0, 0, 0)
                var built = 0
                for y in 0..<100 { list.drag(five, CGPoint(x: 40, y: 200 + CGFloat(y))); list.turn() }
                let more = isFirst ? 1 : 0
                #expect(list.model.rowsEvaluated <= more && list.state.rowsChecked <= 1 + more, "a pointer move evaluates no row but the held one, to dim it")
                list.drag(five, low)
                try scroll(list, frames: 300) { built = max(built, list.state.links.count) }
                #expect(place(list) > 1_500 && list.state.held == 5)
                let result = (list.model.rowsEvaluated, list.state.rowsChecked, reads.count, edges.searches - before, built)
                list.state.cancel()
                return result
            }
            // In the first list of the process that is dragged, SwiftUI evaluates the first row once more, however long the
            // list is. Which tests ran before is not known, so one list goes ahead.
            _ = try work(200, isFirst: true)
            let few = try work(200), many = try work(20_000)
            #expect(few == many, "\(few) \(many)")
            // About 50 rows have come into view, each once. A row of these tests is evaluated again when it sets its own state.
            #expect((30...80).contains(many.wrapped) && many.evaluated <= many.wrapped * 2 && many.built <= 14)
            // The held item is looked for once, from the start of its group: it is the sixth.
            #expect(many.read <= 12 && many.searches == 0, "the list that was found stays the one: \(many)")
        }

        // MARK: When it stops

        @Test(arguments: ["back into the list", "out below", "out beside"]) func leavingTheEdgeStopsIt(way: String) throws {
            let list = ShownList(.long())
            defer { list.close() }
            list.drag(five, low)
            try scroll(list, frames: 60)
            let there = place(list)
            #expect(there > 50, "it does scroll")
            let point = way == "back into the list" ? CGPoint(x: 40, y: 200) : way == "out below" ? CGPoint(x: 40, y: 405) : CGPoint(x: -5, y: 397)
            list.drag(five, point)
            try scroll(list, frames: 60)
            #expect(place(list) == there && list.state.held == 5)
            #expect(try !edges(list).isRunning)
            // And back: from nothing again.
            list.drag(five, low)
            try scroll(list, frames: 12)
            #expect(place(list) > there && place(list) < there + 12)
            list.drop(.zero)
        }

        /// Out below and back through the edge while the list still scrolls, 4 points at a time. The last of them
        /// goes over the middle of a row, so the line is another one than right before.
        @Test(arguments: 150..<164) func theLineIsForTheLastPointAfterTheEdge(frames: Int) throws {
            let list = ShownList(.long())
            defer { list.close() }
            list.drag(five, low)
            try scroll(list, frames: frames)
            let there = place(list)
            #expect(there > 300, "it does scroll")
            func go(to y: CGFloat) -> CGPoint {
                let point = CGPoint(x: 40, y: y)
                // One movement, and nothing that follows it.
                list.state.drag(from: five, to: point, takesPicture: true)
                return point
            }
            for y in stride(from: 401, through: 429, by: 4) { _ = go(to: CGFloat(y)) }
            for y in stride(from: 429, through: 341, by: -4) {
                let point = go(to: CGFloat(y))
                #expect(list.state.line == line(list, at: point))
                try scroll(list, frames: 1)
            }
            #expect(place(list) > there, "it scrolled again on the way")
            let stands = place(list)
            let row = try #require(list.state.links.values.compactMap { $0.row?.frame }.first { (160..<200).contains($0.midY) })
            for y in stride(from: row.midY + 41, through: row.midY + 1, by: -4) { _ = go(to: y) }
            #expect(abs((list.state.line?.midY ?? 0) - row.maxY) < 0.1, "still in the lower half")
            _ = go(to: row.midY - 3)
            #expect(abs((list.state.line?.midY ?? 0) - row.minY) < 0.1 && place(list) == stands)
            list.turn()
            let green = try #require(list.rows(.green))
            #expect(abs(CGFloat(green.lowerBound + green.upperBound + 1) / 2 - row.minY) <= 1 && place(list) == stands, "it is drawn there: \(green), \(row)")
            list.drop(.zero)
        }

        /// The same with the mouse, through the gesture.
        @Test(arguments: [0, 1, 2, 3]) func theLineIsForTheLastPointOfTheMouse(more: Int) async throws {
            let state = DragState<Int, Int>(), model = Model.long(), host = NSHostingView(rootView: TestList<EmptyView>(model: model, state: state, picture: nil))
            let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            func settle() async throws { for _ in 0..<5 { try await Task.sleep(for: .milliseconds(8)); host.layoutSubtreeIfNeeded() } }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
            }
            try await settle()
            for y in [250, 265, 300, 397, 397] as [CGFloat] { try mouse(y == 250 ? .leftMouseDown : .leftMouseDragged, y); try await settle() }
            let edges = try #require(state.stage).edges
            for _ in 0..<(150 + more) { edges.step(seconds: 1 / 120); host.layoutSubtreeIfNeeded() }
            try await settle()
            #expect(edges.isRunning && state.links[5] == nil && state.held == 5)
            try mouse(.leftMouseDragged, 430)
            for y in stride(from: 398, through: 342, by: -4) { try mouse(.leftMouseDragged, CGFloat(y)); edges.step(seconds: 1 / 120); host.layoutSubtreeIfNeeded() }
            // Away from the edge it stands.
            try mouse(.leftMouseDragged, 260)
            edges.step(seconds: 1 / 120)
            try await settle()
            #expect(!edges.isRunning)
            let row = try #require(state.links.values.compactMap { $0.row?.frame }.first { (160..<200).contains($0.midY) })
            for y in stride(from: row.midY + 41, through: row.midY + 1, by: -4) { try mouse(.leftMouseDragged, y) }
            #expect(abs((state.line?.midY ?? 0) - row.maxY) < 0.1, "still in the lower half")
            try mouse(.leftMouseDragged, row.midY - 3)
            // In the event itself, with no turn after it.
            #expect(abs((state.line?.midY ?? 0) - row.minY) < 0.1, "\(state.line as Any), \(row)")
            try mouse(.leftMouseUp, -30)
            try await settle()
        }

        @Test(arguments: ["drop", "cancel", "delete", "end"]) func itStopsInTheTurnTheDragEnds(how: String) throws {
            let list = ShownList(.long())
            defer { list.close() }
            list.drag(five, low)
            try scroll(list, frames: 100)
            let edges = try edges(list)
            #expect(place(list) > 50 && edges.isRunning)
            switch how {
            case "drop": list.drop(low)
            case "cancel": list.state.cancel()
            case "end": list.state.ended(press: list.state.press)
            default:
                // Out of sight by now or not: the item is gone from its group.
                list.model.parts[0].items.removeAll { $0.id == 5 }
                list.view.layoutSubtreeIfNeeded()
                list.state.letGoIfDeleted()
            }
            #expect(!edges.isRunning && list.state.held == nil)
            // SwiftUI itself keeps the rows that are seen still when one above them is gone: that is drawn with the drop.
            list.turn()
            let there = place(list)
            for _ in 0..<20 { edges.step(seconds: 1 / 120); list.turn() }
            #expect(place(list) == there && list.model.moves.count == (how == "drop" ? 1 : 0))
        }

        /// The item lands at the line that was seen, and is seen itself.
        ///
        /// While the item's own row is in the view the list keeps its place, so the rows between come up. Taken from
        /// above the view, SwiftUI keeps the first row that is seen still, and the item comes in below the line.
        @Test(arguments: [40, 77, 130, 260], [397, 210] as [CGFloat]) func aDropWhileItScrollsLandsAtTheLine(frames: Int, y: CGFloat) throws {
            let list = ShownList(.long()), point = CGPoint(x: 40, y: y)
            defer { list.close() }
            list.drag(five, low)
            try scroll(list, frames: frames)
            list.drag(five, point)
            let rows = list.state.links.compactMapValues(\.row?.frame), order = list.model.parts[0].items.map(\.id)
            // The rows right above and below the place.
            let above = try #require(rows.filter { $0.key != 5 && $0.value.midY <= y }.max { $0.value.minY < $1.value.minY })
            #expect(place(list) > 20 && abs((list.state.line?.midY ?? 0) - min(above.value.maxY, 399)) < 0.1)
            list.drop(point)
            list.turn()
            let next = order[(order.firstIndex(of: above.key) ?? 0) + 1]
            #expect(list.model.moves == [LazyReorderMove(item: 5, group: 0, before: next)])
            // As they stood, or all higher by the least that shows the item: its row is 40 high.
            let row = try #require(list.state.links[5]?.row?.frame), wasSeen = rows[5] != nil
            #expect(row.minY >= 0 && row.maxY <= max(400, above.value.maxY), "the item is seen: \(row)")
            let moved = above.value.maxY - row.minY
            #expect(wasSeen ? moved == 40 : moved == max(0, min(40, above.value.maxY + 40 - 400)), "moved by \(moved)")
            for (id, frame) in rows where id != 5 && frame.minY < 360 && frame.minY > 80 {
                let shift = wasSeen ? (id > above.key ? 0 : id > 5 ? 40 : 0) : (id > above.key ? moved - 40 : moved)
                if frame.offsetBy(dx: 0, dy: -shift).minY < 360 { #expect(list.state.links[id]?.row?.frame == frame.offsetBy(dx: 0, dy: -shift), "\(id)") }
            }
            let first = list.state.links.compactMapValues(\.row?.frame)
            list.settle(10)
            #expect(list.state.links.compactMapValues(\.row?.frame) == first, "nothing moves after the first frame")
            #expect(list.state.links.values.allSatisfy { $0.isDimmed != true } && list.rows(.green) == nil)
        }

        /// At the lower edge with the item's own row above the view, and at the upper one with it below. The first
        /// picture shows the item at the line, and the list is no further than it was right before, unless the item
        /// would be out of sight there.
        @Test(arguments: [true, false], [(false, 0), (true, 0), (true, 12)] as [(Bool, CGFloat)]) func aDropAtTheEdgeIsSeenAtOnce(isLow: Bool, rowsAre: (isMixed: Bool, spacing: CGFloat)) throws {
            let (isMixed, spacing) = rowsAre, height = isMixed ? mixed : { _ in 40 }
            var passedOver: [String] = []
            for frames in stride(from: 130, through: 290, by: 10) {
                let list = ShownList(.long(height), spacing: spacing)
                defer { list.close() }
                if !isLow { list.scroll(to: 6_000); list.settle(20) }
                try dropAtTheEdge(list, from: isLow ? five : CGPoint(x: 40, y: 300), isLow: isLow, frames: frames, spacing: spacing, height: height, passedOver: &passedOver)
            }
            #expect(passedOver.isEmpty, "\(passedOver)")
        }

        /// The same with rows that end between two pixels: the list goes back by the least that shows the item.
        @Test(arguments: [true, false], [1.0, 2]) func aDropAtTheEdgeBetweenRowsThatEndBetweenPixelsIsSeenAtOnce(isLow: Bool, scale: CGFloat) throws {
            for heights in [[30.6], [28.25], [30.6, 28.25]] as [[CGFloat]] { for spacing in [0, 7.3] as [CGFloat] {
                let height: (Int) -> CGFloat = { heights[$0 % heights.count] }
                var passedOver: [String] = []
                for frames in [150, 187, 230, 262] {
                    let list = ShownList(.long(height), spacing: spacing, scale: scale)
                    defer { list.close() }
                    if !isLow { list.scroll(to: 6_000); list.settle(20) }
                    let start = try #require(list.state.links.values.compactMap { $0.row?.frame }.filter { $0.minY > 200 }.min { $0.minY < $1.minY })
                    try dropAtTheEdge(list, from: CGPoint(x: 40, y: start.midY), isLow: isLow, frames: frames, spacing: spacing, height: height, isTight: true, passedOver: &passedOver)
                }
                #expect(passedOver.isEmpty, "\(heights) by \(spacing): \(passedOver)")
            } }
        }

        /// The same far down in 10,000 rows from 28 to 1,600 high. There SwiftUI guesses the heights of most of them,
        /// and the offset may grow by thousands while the rows that are seen stand still. Every drop is checked by what a
        /// list that stands can give.
        @Test(arguments: [true, false], [(share: 200, seed: 4), (200, 8)]) func aDropBetweenRowsOfAllHeightsIsSeenAtOnce(isLow: Bool, rowsAre: (share: Int, seed: UInt64)) throws {
            var random = rowsAre.seed &* 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                random ^= random << 13
                random ^= random >> 7
                random ^= random << 17
                return Int(random % 1_000)
            }
            // So many of 1,000 are from 100 to 1,600 high, the others from 28 to 100.
            let heights = (0..<997).map { _ in next() < rowsAre.share ? CGFloat(100 + next() * 3 / 2) : CGFloat(28 + next() % 73) }
            let height: (Int) -> CGFloat = { heights[$0 % heights.count] }
            #expect((heights.min() ?? 0) == 28 && (1_500...1_600).contains(heights.max() ?? 0))
            let point = isLow ? low : high, count = 12
            var passedOver: [String] = [], marked: [Int] = [], dropped = 0
            for number in 0..<count {
                func farDown() -> (list: ShownList, start: CGPoint?) {
                    let list = ShownList(.long(height))
                    list.scroll(to: 100_000 + CGFloat(number) * 30_333)
                    // One that is no taller than the list.
                    var row: CGRect?
                    for _ in 0..<20 where row == nil {
                        list.settle(5)
                        let rows = list.state.links.values.compactMap { $0.row?.frame }.sorted { $0.minY < $1.minY }
                        row = rows.first { row in row.height <= 100 && row.minY > 80 && row.maxY < 320 }
                        if row == nil { list.scroll(to: place(list) + 100) }
                    }
                    return (list, row.map { CGPoint(x: 40, y: $0.midY) })
                }
                // Without a drop first: the app makes the same move by itself. Between such rows the first row that is seen
                // does not always stay where it was. Those drops are marked, and checked like the others.
                let (plain, from) = farDown(), frames = 150 + number * 9
                defer { plain.close() }
                guard let from else { continue }
                plain.drag(from, point)
                try scroll(plain, frames: frames)
                plain.drag(from, point)
                let item = try #require(plain.state.held), rows = plain.state.links.values.compactMap(\.row).sorted { $0.frame.minY < $1.frame.minY }
                let line = try #require(DropPlace.find(at: point, in: nil, rows: rows)), first = try #require(rows.first { $0.frame.maxY > 0 })
                let order = plain.model.parts.flatMap { $0.items.map(\.id) }, index = try #require(order.firstIndex(of: line.row))
                plain.state.cancel()
                let before = line.isAfter ? order[index + 1] : line.row
                LazyReorderMove(item: item, group: before / 500, before: before).apply(to: &plain.model.parts, items: \.items)
                plain.turn()
                let now = plain.state.links[first.id]?.row?.frame.minY
                if now.map({ abs($0 - first.frame.minY) >= 0.6 }) ?? true { marked.append(number) }

                let (list, _) = farDown()
                defer { list.close() }
                // A wide limit for a list that has lost its place, so that a slow Mac does not decide.
                list.state.searchTime = 10
                dropped += 1
                try dropAtTheEdge(list, from: from, isLow: isLow, frames: frames, spacing: 0, height: height, isCounted: false, isEveryRowChecked: true, passedOver: &passedOver)
            }
            // Said also when all is well, so that none is left out in silence.
            let told = "seed \(rowsAre.seed), low \(isLow): \(dropped) of \(count) drops, with the first row moved without one in \(marked)"
            print(told)
            #expect(dropped >= count / 2 && passedOver.isEmpty, "\(told), not seen: \(passedOver)")
        }

        /// - Parameters:
        ///   - isTight: whether the list has to go back by the least that shows the item, to a point.
        ///   - isEveryRowChecked: whether each row that was seen has to be where a list that stands has it.
        ///   - passedOver: gets the drops after which the item is not seen.
        private func dropAtTheEdge(_ list: ShownList, from start: CGPoint, isLow: Bool, frames: Int, spacing: CGFloat, height heightOf: (Int) -> CGFloat, isCounted: Bool = true, isTight: Bool = false, isEveryRowChecked: Bool = false, passedOver: inout [String]) throws {
            let point = isLow ? low : high
            list.drag(start, point)
            let item = try #require(list.state.held)
            try scroll(list, frames: frames)
            list.drag(start, point)
            let rows = list.state.links.compactMapValues(\.row?.frame), order = list.model.parts.flatMap { $0.items.map(\.id) }
            #expect(rows[item] == nil, "its own row is out of sight")
            list.model.rowsEvaluated = 0
            list.drop(point)
            list.turn()
            // Each row that has come in once, and once more as it sets its own state.
            let new = list.state.links.keys.count { rows[$0] == nil }
            if isCounted { #expect(list.model.rowsEvaluated <= new * 2 + 2, "\(frames) frames: \(list.model.rowsEvaluated) rows evaluated, \(new) are new") }
            let move = try #require(list.model.moves.first), name = "\(frames) frames, item \(item) before \(move.before ?? -1)"
            let height = heightOf(item)
            let next = try #require(move.before), last = order[(order.firstIndex(of: next) ?? 1) - 1]
            // Where the line was, also when that is outside of the view.
            let above = rows[last]?.maxY, below = rows[next]?.minY
            // Where the item is when the list stands as before: it ends at the line at the lower edge, and starts there at the upper one.
            let edge = try #require(isLow ? above ?? below.map { $0 - spacing } : below ?? above.map { $0 + spacing })
            let old = isLow ? edge - height ... edge : edge ... edge + height
            guard let row = list.state.links[item]?.row?.frame, min(row.maxY, 400) - max(row.minY, 0) >= min(height, 8) - 0.01 else {
                passedOver.append("\(name), the line was at \(edge)")
                return
            }
            #expect(abs(row.height - height) < 0.01)
            if isEveryRowChecked {
                let others = rows.filter { $0.key != item && $0.value.maxY > 0 && $0.value.minY < 400 }
                let shifts = others.compactMap { id, old in list.state.links[id]?.row.map { $0.frame.minY - old.minY } }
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
                let wanted = isLow ? [max(edge, min(edge + spacing + height, 400))] : [edge, min(edge, max(edge - spacing - height, 0))]
                #expect(wanted.contains { abs((isLow ? row.maxY : row.minY) - $0) <= 1.01 }, "\(name): \(row), the line at \(edge), wanted \(wanted)")
            }
            if min(old.upperBound, 400) - max(old.lowerBound, 0) >= min(height, 8) {
                // At most as far as where the list stood, and at most a row and a space from it.
                #expect(isWhole || abs(row.minY - old.lowerBound) <= spacing + 0.6, "\(name): \(row), before \(old)")
                if old.lowerBound >= 0, old.upperBound <= 400 { #expect(isWhole, "\(name): \(row), before \(old)") }
                let way = isLow ? row.minY - old.lowerBound : old.lowerBound - row.minY
                #expect(way >= -spacing - 0.6 && way <= height + spacing + 0.6, "\(name): \(row), before \(old)")
            }
            if item == 5, isWhole { #expect(list.rows(.red).map { $0.count } ?? 0 >= Int(height) - 1, "\(name)") }
            list.settle(10)
            #expect(list.state.links[item]?.row?.frame == row, "\(name): nothing moves later")
        }

        /// The app has an order of its own, or takes no move: then the list stands as it does without the library.
        @Test(arguments: [true, false], ["further on in the group", "in another group", "where it was"])
        func anItemThatIsPutElsewhereScrollsNothing(isLow: Bool, to: String) throws {
            for (isMixed, frames) in [(false, 130), (false, 201), (true, 150), (true, 222), (true, 260)] {
                func rows(_ isDropped: Bool) throws -> (rows: [Int: CGRect], place: CGFloat) {
                    let list = ShownList(.long(isMixed ? mixed : { _ in 40 })), start = isLow ? five : CGPoint(x: 40, y: 300), point = isLow ? low : high
                    defer { list.close() }
                    if !isLow { list.scroll(to: 15_000); list.settle(20) }
                    list.drag(start, point)
                    try scroll(list, frames: frames)
                    list.drag(start, point)
                    let item = try #require(list.state.held)
                    #expect(list.state.links[item] == nil, "its own row is out of sight")
                    let part = try #require(list.model.parts.firstIndex { $0.items.contains { $0.id == item } })
                    // Past the place, and out of sight too.
                    let aim: (part: Int, before: Int)? = switch to {
                    case "further on in the group": (part, part * 500 + (isLow ? 450 : 1))
                    case "in another group": (part + 2, (part + 2) * 500 + 7)
                    default: nil
                    }
                    list.model.onMove = { model, _ in
                        guard let aim else { return }
                        LazyReorderMove(item: item, group: aim.part, before: aim.before).apply(to: &model.parts, items: \.items)
                    }
                    if isDropped { list.drop(point) } else {
                        list.state.cancel()
                        list.model.onMove(list.model, LazyReorderMove(item: item, group: 0, before: nil))
                    }
                    list.turn()
                    #expect(list.model.moves.count == (isDropped ? 1 : 0))
                    return (list.state.links.compactMapValues(\.row?.frame), place(list))
                }
                let ours = try rows(true), plain = try rows(false)
                #expect(ours.rows == plain.rows && ours.place == plain.place, "\(frames): the list is at \(ours.place), without the library at \(plain.place)")
            }
        }

        /// Well inside the view it is the same as when the app makes the move by itself, with no drag.
        @Test(arguments: [false, true]) func aDropInsideMovesNothingMore(isMixed: Bool) throws {
            for frames in [40, 77, 130, 200, 260] {
                func rows(_ isDropped: Bool) throws -> (rows: [Int: CGRect], place: CGFloat, evaluated: Int) {
                    let list = ShownList(.long(isMixed ? mixed : { _ in 40 })), point = CGPoint(x: 40, y: 200)
                    defer { list.close() }
                    list.drag(five, low)
                    try scroll(list, frames: frames)
                    list.drag(five, point)
                    list.settle(2)
                    list.model.rowsEvaluated = 0
                    if isDropped { list.drop(point) } else {
                        let line = try #require(list.state.line).midY, order = list.model.parts[0].items.map(\.id)
                        let last = try #require(list.state.links.compactMapValues(\.row?.frame).first { abs($0.value.maxY - line) < 0.6 }).key
                        let item = try #require(list.state.held)
                        list.state.cancel()
                        LazyReorderMove(item: item, group: 0, before: order[(order.firstIndex(of: last) ?? 0) + 1]).apply(to: &list.model.parts, items: \.items)
                    }
                    list.turn()
                    return (list.state.links.compactMapValues(\.row?.frame), place(list), list.model.rowsEvaluated)
                }
                let ours = try rows(true), plain = try rows(false)
                #expect(ours.rows == plain.rows && ours.place == plain.place && ours.evaluated <= plain.evaluated, "\(frames): \(ours.place) \(plain.place), \(ours.evaluated) \(plain.evaluated)")
            }
        }

        /// The whole way with the mouse: the release itself comes from the gesture.
        @Test(arguments: [0, 1, 2, 3, 4, 5], [0, 12] as [CGFloat]) func aDropAtTheEdgeWithTheMouseIsSeenAtOnce(more: Int, spacing: CGFloat) async throws {
            let state = DragState<Int, Int>(), model = Model.long(), host = NSHostingView(rootView: TestList<EmptyView>(model: model, state: state, spacing: spacing, picture: nil))
            let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            func settle() async throws { for _ in 0..<5 { try await Task.sleep(for: .milliseconds(8)); host.layoutSubtreeIfNeeded() } }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
            }
            try await settle()
            for y in [225, 240, 300, 397, 397] as [CGFloat] { try mouse(y == 225 ? .leftMouseDown : .leftMouseDragged, y); try await settle() }
            let edges = try #require(state.stage).edges, item = try #require(state.held)
            // Its own row is out of sight, and then one step of 7.5 more each time.
            var steps = 0
            for _ in 0..<400 where edges.isRunning && steps <= more {
                edges.step(seconds: 1 / 120)
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(1))
                if state.links[item] == nil { steps += 1 }
            }
            #expect(state.held == item && state.links[item] == nil)
            let place = try #require(DropPlace.find(at: CGPoint(x: 40, y: 397), in: nil, rows: state.links.values.compactMap(\.row)))
            let beside = try #require(state.links[place.row]?.row?.frame), line = place.isAfter ? beside.maxY : beside.minY
            // What is there when the main thread is about to sleep for the first time after the release: it is drawn then.
            var first: CGRect?
            let sleeps = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, false, 0) { _, _ in
                MainActor.assumeIsolated { first = state.links[item]?.row?.frame }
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
            try await settle()
            #expect(state.links[item]?.row?.frame == row, "nothing moves later")
        }

        @Test func aListThatIsAllSeenNeverScrolls() throws {
            let list = ShownList(short(6))
            defer { list.close() }
            for point in [low, high] {
                list.drag(five, point)
                #expect(try !edges(list).isRunning)
                for _ in 0..<30 { try edges(list).step(seconds: 1 / 120); list.turn() }
                #expect(place(list) == 0)
            }
            list.drop(.zero)
        }

        /// An item comes in at the end while the list waits there.
        @Test func whatIsAddedAtTheEndIsScrolledToToo() throws {
            let list = ShownList(short())
            defer { list.close() }
            list.drag(five, low)
            try scroll(list, frames: 1_000)
            let there = place(list)
            #expect(try !edges(list).isRunning)
            list.model.parts[0].items += (100..<110).map { Item(id: $0) }
            list.settle()
            try scroll(list, frames: 1_000)
            #expect(abs(place(list) - there - 400) < 0.5 && list.state.links[109] != nil)
            list.drop(.zero)
        }

        /// A drag that is not told its end when the list is taken away leaves nothing running.
        @Test func aListThatGoesAwayStops() throws {
            let list = ShownList(.long())
            list.drag(five, low)
            let edges = try edges(list)
            #expect(edges.isRunning)
            list.close()
            #expect(!edges.isRunning)
        }

        // MARK: Which list

        /// Any view in a window that is never shown.
        private func shown(_ view: some View, size: CGSize = CGSize(width: 600, height: 400), style: NSWindow.StyleMask = [.titled]) -> (window: NSWindow, view: NSHostingView<AnyView>) {
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: style, backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: AnyView(view))
            host.sizingOptions = []
            host.sceneBridgingOptions = [.all]
            window.contentView = host
            for _ in 0..<20 { host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
            return (window, host)
        }

        private func scrollers(_ view: NSView) -> [NSScrollView] {
            ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollers)
        }

        private func rows(_ ids: Range<Int>, in group: Int = 0) -> some View {
            LazyVStack(spacing: 0) {
                LazyReorderForEach(ids.map { Item(id: $0) }, in: group) { Text("\($0.id)").frame(maxWidth: .infinity).frame(height: 40) }
            }
        }

        private func container(_ state: DragState<Int, Int>) -> ReorderContainer<Item, Int, EmptyView> {
            ReorderContainer(groups: [0, 1], pulse: false, move: { _ in }, picture: nil, state: state)
        }

        /// Holds the item under one point at another one for half a second.
        private func hold(_ state: DragState<Int, Int>, _ from: CGPoint, at point: CGPoint, in view: NSView) throws {
            let edges = try #require(state.stage).edges
            for _ in 0..<2 { state.drag(from: from, to: point, takesPicture: true) }
            for _ in 0..<60 where edges.isRunning {
                edges.step(seconds: 1 / 120)
                view.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0, false)
            }
        }

        @Test func onlyTheListUnderThePointerScrolls() throws {
            let state = DragState<Int, Int>()
            let (window, view) = shown(HStack(spacing: 0) { ScrollView { rows(0..<100) }; ScrollView { rows(100..<200, in: 1) } }.modifier(container(state)))
            defer { window.contentView = nil }
            let lists = scrollers(view).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            #expect(lists.count == 2)
            func places() -> [CGFloat] { lists.map { $0.contentView.bounds.minY } }
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 100, y: 397), in: view)
            let first = places()
            #expect(first[0] > 100 && first[1] == 0)
            // Straight from one edge to the other: from nothing again, not at the speed of the first.
            for _ in 0..<2 { state.drag(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 500, y: 397), takesPicture: true) }
            for _ in 0..<6 { state.stage?.edges.step(seconds: 1 / 120) }
            #expect(places()[1] > 0 && places()[1] < 6, "\(places())")
            // Over the other one, in one movement.
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 500, y: 397), in: view)
            #expect(places()[0] == first[0] && places()[1] > 100)
            state.cancel()
        }

        /// The container inside the scroll view: that one is the app's, not the list's.
        @Test func aScrollViewAroundTheContainerIsLeftAlone() throws {
            let state = DragState<Int, Int>()
            let (window, view) = shown(ScrollView { rows(0..<100).modifier(container(state)) })
            defer { window.contentView = nil }
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 100, y: 397), in: view)
            #expect(state.held == 5 && state.line != nil && scrollers(view).map { $0.contentView.bounds.minY } == [0])
            #expect(state.stage?.edges.isRunning == false)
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
            let (window, view) = shown(list.modifier(container(state)))
            defer { window.contentView = nil }
            let all = scrollers(view)
            #expect(all.count > 3, "each text has one")
            try hold(state, CGPoint(x: 100, y: 150), at: CGPoint(x: 100, y: 390), in: view)
            #expect(state.held == 1 && all[0].contentView.bounds.minY > 100 && all.dropFirst().allSatisfy { $0.contentView.bounds.minY <= 0 })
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
            let (window, view) = shown(list.modifier(container(state)))
            defer { window.contentView = nil }
            let all = scrollers(view), before = all.map { $0.contentView.bounds.minY }
            #expect(all.count == 4 && all.dropFirst().allSatisfy { ($0.documentView?.frame.height ?? 0) > 200 })
            for y in [325, 225, 5] as [CGFloat] {
                try hold(state, CGPoint(x: 100, y: 150), at: CGPoint(x: 100, y: y), in: view)
                #expect(all.map { $0.contentView.bounds.minY } == before, "at \(y)")
            }
            #expect(state.held == 1)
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
            let (window, view) = shown(Locked(lock: lock, content: ScrollView { rows(0..<100) }.modifier(container(state))))
            defer { window.contentView = nil }
            let clip = scrollers(view)[0].contentView, start = CGPoint(x: 100, y: 200), end = CGPoint(x: 100, y: 397)
            func set(_ isOn: Bool) {
                lock.isOn = isOn
                for _ in 0..<6 { view.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
            }
            try hold(state, start, at: end, in: view)
            #expect(clip.bounds.minY == 0 && state.line != nil && state.stage?.edges.isRunning == false)
            // Unlocked while the item is held at the edge, and locked again.
            set(false)
            #expect(state.stage?.edges.isRunning == true)
            try hold(state, start, at: end, in: view)
            let there = clip.bounds.minY
            #expect(there > 100)
            set(true)
            try hold(state, start, at: end, in: view)
            #expect(clip.bounds.minY == there && state.stage?.edges.isRunning == false)
            state.cancel()
        }

        /// Rows are seen in the margins too: held there it is as at the edge of the rows beside it.
        @Test(arguments: [Edge.Set.vertical, .all]) func theMarginsBelongToTheList(margins: Edge.Set) throws {
            let state = DragState<Int, Int>()
            var moves: [LazyReorderMove<Int, Int>] = []
            let list = ScrollView { rows(0..<60) }.contentMargins(margins, 20)
            let (window, view) = shown(list.modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0], pulse: false, move: { moves.append($0) }, picture: nil, state: state)))
            defer { window.contentView = nil }
            let stage = try #require(state.stage), height = stage.bounds.height, x: CGFloat = margins == .all ? 6 : 100
            let start = CGPoint(x: 100, y: 200)
            #expect(state.links.values.first?.row?.visible?.minY == 20)
            try hold(state, start, at: CGPoint(x: x, y: height / 2), in: view)
            #expect(state.line != nil, "also beside the rows")
            let searches = stage.edges.searches
            for y in stride(from: height - 18, to: height - 1, by: 0.5) {
                state.drag(from: start, to: CGPoint(x: x, y: y), takesPicture: true)
                #expect(state.line != nil && stage.edges.isRunning, "at \(y)")
            }
            #expect(stage.edges.searches <= searches + 1, "looked for once, not at every move")
            for _ in 0..<40 { try hold(state, start, at: CGPoint(x: x, y: height - 2), in: view) }
            #expect(abs((state.links[59]?.row?.frame.maxY ?? 0) - (height - 20)) < 0.6 && !stage.edges.isRunning, "to the end")
            #expect(abs((state.line?.maxY ?? 0) - (height - 20)) < 0.6)
            for _ in 0..<40 { try hold(state, start, at: CGPoint(x: x, y: 2), in: view) }
            #expect(state.links[0]?.row?.frame.minY == 20 && !stage.edges.isRunning, "to the start")
            // The last point may be told with the release only.
            state.drop(at: CGPoint(x: x, y: 3)) { moves.append($0) }
            #expect(moves == [LazyReorderMove(item: 4, group: 0, before: 0)])
        }

        /// What lies over the list is not the list, also when the list has margins, and whether it catches clicks or not.
        @Test(arguments: ["bar", "clear bar", "overlay"]) func whatLiesOverTheListIsOutside(kind: String) throws {
            let state = DragState<Int, Int>(), list = ScrollView { rows(0..<60) }
            let covered: AnyView = switch kind {
            case "bar": AnyView(list.contentMargins(.vertical, 20).safeAreaInset(edge: .bottom, spacing: 0) { Color.gray.frame(height: 50) })
            case "clear bar": AnyView(list.contentMargins(.vertical, 20).safeAreaInset(edge: .bottom, spacing: 0) { Text("bar").frame(height: 50) })
            default: AnyView(list.contentMargins(.vertical, 50).overlay(alignment: .bottom) { Color.gray.frame(height: 50) })
            }
            let (window, view) = shown(covered.modifier(container(state)))
            defer { window.contentView = nil }
            let stage = try #require(state.stage), clip = scrollers(view)[0].contentView, start = clip.bounds.minY, from = CGPoint(x: 100, y: 200)
            for y in [45, 25, 5] as [CGFloat] {
                try hold(state, from, at: CGPoint(x: 100, y: stage.bounds.height / 2), in: view)
                try hold(state, from, at: CGPoint(x: 100, y: stage.bounds.height - y), in: view)
                #expect(clip.bounds.minY == start && state.line == nil && state.held != nil, "\(y) above the edge")
            }
            // It could have scrolled.
            try hold(state, from, at: CGPoint(x: 100, y: stage.bounds.height - (kind == "overlay" ? 53 : 65)), in: view)
            #expect(clip.bounds.minY > start + 50 && state.line != nil)
            state.cancel()
        }

        @Observable final class OwnPlace { var place = ScrollPosition(idType: Int.self) }
        private struct Placed<Content: View>: View {
            @Bindable var own: OwnPlace
            let content: Content
            var body: some View { content.scrollPosition($own.place) }
        }

        @Test func anAppWithAScrollPositionOfItsOwnWorks() throws {
            let state = DragState<Int, Int>(), own = OwnPlace()
            let (window, view) = shown(Placed(own: own, content: ScrollView { rows(0..<100) }).modifier(container(state)))
            defer { window.contentView = nil }
            try hold(state, CGPoint(x: 100, y: 200), at: CGPoint(x: 100, y: 397), in: view)
            #expect(scrollers(view)[0].contentView.bounds.minY > 100 && state.held == 5 && state.line != nil)
            state.cancel()
            own.place.scrollTo(y: 0)
            for _ in 0..<20 { view.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
            #expect(scrollers(view)[0].contentView.bounds.minY == 0, "the app still scrolls it")
        }

        /// Under a toolbar, beside a sidebar and above a bar of the app: the edges are those that are seen.
        @Test func theEdgesAreWhereTheListIsSeen() throws {
            let state = DragState<Int, Int>()
            let list = ScrollView { rows(0..<60) }.safeAreaInset(edge: .bottom, spacing: 0) { Color.gray.frame(height: 50) }.modifier(container(state))
            let (window, view) = shown(NavigationSplitView { Text("side") } detail: { list.toolbar { Button("One") {} } }, style: [.titled, .fullSizeContentView])
            defer { window.contentView = nil }
            let stage = try #require(state.stage), seen = try #require(state.links.values.first?.row?.visible)
            let clip = try #require(scrollers(view).first { $0.convert($0.bounds, to: stage).intersects(seen) && ($0.documentView?.frame.height ?? 0) > 2_000 }?.contentView)
            #expect(stage.convert(clip.bounds, from: clip).minY < seen.minY && seen.maxY == stage.bounds.maxY - 50, "part of the list is covered")
            let start = CGPoint(x: 100, y: seen.midY)
            try hold(state, start, at: CGPoint(x: 100, y: seen.maxY - 40), in: view)
            let first = clip.bounds.minY
            #expect(first > clip.contentInsets.top * -1 + 20)
            for _ in 0..<40 { try hold(state, start, at: CGPoint(x: 100, y: seen.maxY - 3), in: view) }
            #expect(abs((state.links[59]?.row?.frame.maxY ?? 0) - seen.maxY) < 0.5, "to the end")
            for _ in 0..<40 { try hold(state, start, at: CGPoint(x: 100, y: seen.minY + 3), in: view) }
            #expect(state.links[0]?.row?.frame.minY == seen.minY && state.stage?.edges.isRunning == false, "to the start")
            state.cancel()
        }
    }
}
