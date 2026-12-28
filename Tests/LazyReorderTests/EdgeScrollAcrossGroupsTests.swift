import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

extension HiddenWindowListTests {
    /// A list with groups, empty ones among them, that scrolls by itself while an item is held. A heading is 36 high,
    /// an empty group 32.
    @Suite struct EdgeScrollAcrossGroupsTests {
        private let pointInItem5 = CGPoint(x: 40, y: 56), atLowerEdge = CGPoint(x: 40, y: 397), atUpperEdge = CGPoint(x: 40, y: 3)

        /// Item 5 is alone in the first group. The next ones have these counts, over and over.
        private func model(_ counts: [Int] = [0, 3, 0, 0, 7, 1, 0, 12], groups: Int = 60, height: (Int) -> CGFloat = { _ in 40 }) -> ListModel {
            var next = 10
            return ListModel([ItemGroup(id: 0, items: [Item(id: 5, height: 40)])] + (1..<groups).map { group in
                defer { next += counts[group % counts.count] }
                return ItemGroup(id: group, items: (0..<counts[group % counts.count]).map { Item(id: next + $0, height: height(next + $0)) })
            })
        }
        private let mixed: (Int) -> CGFloat = { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] }

        private func edges(_ list: HiddenWindowList) throws -> EdgeScroller { try #require(list.state.overlay).edgeScroller }
        private func scrollOffset(_ list: HiddenWindowList) -> CGFloat { list.scrollView?.contentView.bounds.minY ?? -1 }

        private func runEdgeScroll(_ list: HiddenWindowList, frames: Int, seen: () -> Void = {}) throws {
            let edges = try edges(list)
            for _ in 0..<frames where edges.isRunning {
                edges.step(seconds: 1 / 120)
                list.turn()
                seen()
            }
        }

        /// Scrolls down until item 5 stands where it should.
        private func scrollUntilItem5(_ list: HiddenWindowList, sourceLocation: SourceLocation = #_sourceLocation, _ isGood: (CGRect) -> Bool) {
            for _ in 0..<300 {
                let row = list.state.rowRecords[5]?.row?.frame
                if let row, isGood(row) { return }
                list.scroll(to: scrollOffset(list) + (row == nil ? 200 : 40))
                list.turn()
            }
            Issue.record("item 5 is not where it was wanted after 300 scrolls: \(list.state.rowRecords[5]?.row?.frame as Any), at \(scrollOffset(list))", sourceLocation: sourceLocation)
        }

        /// A row or an empty group, where it stands now.
        private struct Piece { let group: Int, item: Int?, top: CGFloat, bottom: CGFloat }

        /// Worked out from the heights alone, from one row or empty group that is known to be on screen.
        private func pieces(_ list: HiddenWindowList) -> [Piece] {
            var all: [Piece] = [], y: CGFloat = 0
            for group in list.model.groups {
                y += 36
                if group.items.isEmpty { all.append(Piece(group: group.id, item: nil, top: y, bottom: y + 32)); y += 32 }
                for item in group.items { all.append(Piece(group: group.id, item: item.id, top: y, bottom: y + item.height)); y += item.height }
            }
            guard let shift = all.lazy.compactMap({ piece -> CGFloat? in
                let now = piece.item.map { list.state.rowRecords[$0]?.row?.frame } ?? list.state.emptyGroups[piece.group]?.emptyGroup?.frame
                return now.map { $0.minY - piece.top }
            }).first else { return [] }
            return all.map { Piece(group: $0.group, item: $0.item, top: $0.top + shift, bottom: $0.bottom + shift) }
        }

        /// The one a drop at this height means: the nearest, and of two the lower one.
        private func wanted(_ y: CGFloat, _ pieces: [Piece]) -> (piece: Piece, line: CGFloat?, area: ClosedRange<CGFloat>?)? {
            func distance(_ piece: Piece) -> CGFloat { max(piece.top - y, y - piece.bottom, 0) }
            // An empty group of which less than 8 is seen can't be painted.
            let seen = pieces.filter { $0.bottom > 0 && $0.top < 400 && ($0.item != nil || min($0.bottom, 400) - max($0.top, 0) >= 8) }
            guard let piece = seen.min(by: { (distance($0), -$0.top) < (distance($1), -$1.top) }) else { return nil }
            guard piece.item != nil else { return (piece, nil, max(piece.top, 0)...min(piece.bottom, 400)) }
            return (piece, min(max(y >= (piece.top + piece.bottom) / 2 ? piece.bottom : piece.top, 1), 399), nil)
        }

        // MARK: While it scrolls

        /// Down through groups that were never built, and up again: a line beside a row, a background in an empty group, never both.
        @Test(arguments: [false, true]) func theLineOrTheBackgroundIsRightAtEveryStep(isMixed: Bool) throws {
            let list = HiddenWindowList(model(height: isMixed ? mixed : { _ in 40 }))
            defer { list.close() }
            for point in [atLowerEdge, atUpperEdge] {
                list.hold(from: pointInItem5, at: point)
                var wrong: [String] = [], lines = 0, areas = 0, empty: Set<Int> = []
                try runEdgeScroll(list, frames: 500) {
                    let target = wanted(point.y, pieces(list)), line = list.state.line, area = list.state.highlight
                    let isRight = target.map { target in
                        if let wantedArea = target.area {
                            line == nil && area.map { abs($0.minY - wantedArea.lowerBound) < 0.1 && abs($0.maxY - wantedArea.upperBound) < 0.1 } ?? false
                        } else {
                            area == nil && line.map { abs($0.midY - (target.line ?? 0)) < 0.1 } ?? false
                        }
                    } ?? false
                    if !isRight { wrong.append("\(scrollOffset(list)): \(target as Any), line \(line as Any), area \(area as Any)") }
                    if line != nil { lines += 1 }
                    if area != nil { areas += 1; empty.insert(target?.piece.group ?? -1) }
                }
                #expect(wrong.isEmpty, "\(wrong.count): \(wrong.first ?? "")")
                #expect(lines > 50 && areas > 20 && empty.count > 5, "\(lines) lines, \(areas) backgrounds in \(empty.count) groups")
            }
            #expect(scrollOffset(list) < 1 && list.state.heldItemID == 5)
            list.drop(CGPoint(x: 40, y: -10))
            #expect(list.state.highlight == nil && list.model.moves.isEmpty)
        }

        /// Only empty groups are in view: no row says where the list is seen.
        @Test func aListOfEmptyGroupsScrollsToo() throws {
            let list = HiddenWindowList(model([0], groups: 60))
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: 200)
            #expect(scrollOffset(list) > 500 && list.state.rowRecords.isEmpty && list.state.emptyGroups.count >= 5)
            // Out of the list and in again: it is looked for anew.
            list.hold(from: pointInItem5, at: CGPoint(x: -20, y: 397))
            try runEdgeScroll(list, frames: 2)
            #expect(try !edges(list).isRunning)
            let offsetBefore = scrollOffset(list)
            list.hold(from: pointInItem5, at: atLowerEdge)
            #expect(try edges(list).isRunning)
            try runEdgeScroll(list, frames: 60)
            #expect(scrollOffset(list) > offsetBefore + 20)
            try runEdgeScroll(list, frames: 3_000)
            #expect(try !edges(list).isRunning && abs(scrollOffset(list) + 400 - (list.scrollView?.documentView?.frame.height ?? 0)) < 0.6)
            list.drop(atLowerEdge)
            list.waitUntilStill()
            #expect(list.model.moves == [LazyReorderMove(itemID: 5, groupID: 59, nextItemID: nil)] && list.pixelRows(of: .red) == 360...399, "\(list.pixelRows(of: .red) as Any)")
        }

        /// Beside the part that its rows call visible, as in the margin beside a row.
        @Test func anEmptyGroupTakesAnItemInTheMarginOfTheList() throws {
            let state = DragState<Int, Int>(), model = ListModel([ItemGroup(id: 0, items: []), ItemGroup(id: 1, items: [Item(id: 5)]), ItemGroup(id: 2, items: [])])
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: ScrollView {
                LazyVStack(spacing: 0) { ForEach(model.groups) { group in LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) } } }
            }
            .contentMargins(.all, 20)
            .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0, 1, 2], showsDropPulse: false, move: { _ in }, preview: nil, state: state)))
            host.sizingOptions = []
            window.contentView = host
            defer { window.contentView = nil }
            turnUntil("the empty groups are placed", stillTurns: 20, snapshot: { DragSnapshot(state) }, condition: { !state.emptyGroups.isEmpty }) { host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
            #expect(state.emptyGroups.mapValues { $0.emptyGroup?.frame } == [0: CGRect(x: 20, y: 20, width: 260, height: 32), 2: CGRect(x: 20, y: 92, width: 260, height: 32)])
            for (point, group) in [(CGPoint(x: 6, y: 30), 0), (CGPoint(x: 100, y: 5), 0), (CGPoint(x: 294, y: 110), 2), (CGPoint(x: 100, y: 395), 2)] {
                for _ in 0..<2 { state.drag(from: CGPoint(x: 100, y: 70), to: point, takesPicture: true) }
                #expect(state.highlight == state.emptyGroups[group]?.emptyGroup?.frame && state.line == nil, "\(point)")
            }
            var moves: [LazyReorderMove<Int, Int>] = []
            state.drop(at: CGPoint(x: 100, y: 5)) { moves.append($0) }
            #expect(moves == [LazyReorderMove(itemID: 5, groupID: 0, nextItemID: nil)])
        }

        // MARK: Drops at an edge

        /// The item goes into another group, one with rows or an empty one. It is seen in the first frame, and nothing moves after that.
        @Test(arguments: [true, false], [false, true]) func aDropIntoAnotherGroupAtTheEdgeIsSeenAtOnce(isAtLowerEdge: Bool, isMixed: Bool) throws {
            var empty = 0, filled = 0, dropsWithItemNotSeen: [String] = []
            for frames in stride(from: 100, through: 330, by: 10) {
                let list = HiddenWindowList(model(height: isMixed ? mixed : { _ in 40 }))
                defer { list.close() }
                var start = pointInItem5
                if !isAtLowerEdge {
                    // The item is far down, and leaves the view at the bottom.
                    var groups = list.model.groups
                    let item = groups[0].items.removeFirst(), group = 23
                    groups[group].items.insert(item, at: 0)
                    list.model.groups = groups
                    list.waitUntilStill()
                    scrollUntilItem5(list) { $0.minY > 120 && $0.maxY < 380 }
                    start = CGPoint(x: 40, y: try #require(list.state.rowRecords[5]?.row).frame.midY)
                }
                let point = isAtLowerEdge ? atLowerEdge : atUpperEdge
                list.hold(from: start, at: point)
                #expect(list.state.heldItemID == 5)
                try runEdgeScroll(list, frames: frames)
                list.hold(from: start, at: point)
                guard list.state.rowRecords[5] == nil else { continue }
                let target = try #require(wanted(point.y, pieces(list))), own = isAtLowerEdge ? 0 : 23
                guard target.piece.group != own else { continue }
                list.drop(point)
                list.turn()
                let name = "\(frames) frames, \(target.piece)", move = try #require(list.model.moves.first, "\(name)")
                #expect(move.groupID == target.piece.group && list.model.moves.count == 1, "\(name)")
                // Where it starts when the list stands as before, at the lower edge where it ends.
                let edge = target.area == nil ? (point.y >= (target.piece.top + target.piece.bottom) / 2 ? target.piece.bottom : target.piece.top) : target.piece.top
                let old = isAtLowerEdge ? edge - 40 : edge
                guard let row = list.state.rowRecords[5]?.row, min(row.frame.maxY, 400) - max(row.frame.minY, 0) >= 8 else {
                    dropsWithItemNotSeen.append("\(name), before \(old)")
                    continue
                }
                #expect(row.group == target.piece.group && row.frame.height == 40, "\(name)")
                let isWhole = row.frame.minY >= -0.6 && row.frame.maxY <= 400.6
                if old >= 0, old + 40 <= 400 { #expect(isWhole, "\(name): \(row.frame), before \(old)") }
                #expect(!isWhole || (list.pixelRows(of: .red)?.count ?? 0) >= 39, "\(name): it is drawn")
                if target.area == nil { filled += 1 } else { empty += 1 }
                list.waitUntilStill(10)
                #expect(list.state.rowRecords[5]?.row?.frame == row.frame, "\(name): nothing moves later")
                #expect(list.state.highlight == nil && list.state.line == nil)
            }
            #expect(empty >= 2 && filled >= 8, "\(empty) into an empty group, \(filled) beside a row")
            #expect(dropsWithItemNotSeen.isEmpty, "not seen: \(dropsWithItemNotSeen)")
        }

        /// Its row is the same one as in the first group, and is taken down and built again on the way.
        @Test func anItemThatWentToAnotherGroupIsTakenOnOverTheEdges() throws {
            let list = HiddenWindowList(model())
            defer { list.close() }
            // Before the first one of the next group, at 112.
            list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 120))
            list.drop(CGPoint(x: 40, y: 120))
            list.waitUntilStill()
            #expect(list.model.groups[1].items.first?.id == 5)
            for (number, point) in [atLowerEdge, atUpperEdge, atLowerEdge].enumerated() {
                let own = try #require(list.state.rowRecords[5]?.row?.frame, "\(number)"), group = list.state.rowRecords[5]?.row?.group
                list.hold(from: CGPoint(x: 40, y: own.midY), at: point)
                try runEdgeScroll(list, frames: 400)
                list.hold(from: CGPoint(x: 40, y: own.midY), at: point)
                let target = try #require(wanted(point.y, pieces(list)))
                list.drop(point)
                list.turn()
                let row = try #require(list.state.rowRecords[5]?.row, "\(number): not seen")
                #expect(row.group == target.piece.group && row.group != group && row.frame.minY >= -0.6 && row.frame.maxY <= 400.6, "\(number): \(row)")
                #expect((list.pixelRows(of: .red)?.count ?? 0) >= 39)
                list.waitUntilStill(10)
                #expect(list.state.rowRecords[5]?.row?.frame == row.frame, "\(number): nothing moves later")
                #expect(list.model.moves.count == number + 2)
            }
        }

        /// Its row was last seen on the other side than at first. The list has to go back the other way then.
        @Test(arguments: [true, false]) func theSideTheRowWasLastSeenOnCounts(isAtLowerEdge: Bool) throws {
            for frames in stride(from: 0, through: 90, by: 10) {
                let list = HiddenWindowList(model([0, 3, 2, 0, 4], groups: 80)), farGroup = 36, first = isAtLowerEdge ? atUpperEdge : atLowerEdge, last = isAtLowerEdge ? atLowerEdge : atUpperEdge
                defer { list.close() }
                var groups = list.model.groups
                let item = groups[0].items.removeFirst()
                groups[farGroup].items.insert(item, at: 1)
                list.model.groups = groups
                list.waitUntilStill()
                func row() -> CGRect? { list.state.rowRecords[5]?.row?.frame }
                scrollUntilItem5(list) { $0.minY > 160 && $0.maxY < 300 }
                let start = CGPoint(x: 40, y: try #require(row()).midY)
                // Out of sight on one side, back through the list, and out on the other one.
                list.hold(from: start, at: first)
                for _ in 0..<400 where row() != nil { try runEdgeScroll(list, frames: 1) }
                try runEdgeScroll(list, frames: 30)
                #expect(row() == nil && list.state.heldItemID == 5, "not out of sight after 400 steps: \(row() as Any), at \(scrollOffset(list))")
                list.hold(from: start, at: last)
                for _ in 0..<400 where row() == nil { try runEdgeScroll(list, frames: 1) }
                #expect(row() != nil, "it did not come back in 400 steps, the list is at \(scrollOffset(list))")
                for _ in 0..<400 where row() != nil { try runEdgeScroll(list, frames: 1) }
                try runEdgeScroll(list, frames: 20 + frames)
                list.hold(from: start, at: last)
                #expect(row() == nil, "not out of sight again: \(row() as Any), at \(scrollOffset(list))")
                let target = try #require(wanted(last.y, pieces(list)))
                list.drop(last)
                list.turn()
                let now = try #require(row(), "\(frames): not seen, \(target.piece)")
                // As a whole, or at its place beside a row that is cut off.
                let edge = target.piece.item == nil || last.y < (target.piece.top + target.piece.bottom) / 2 ? target.piece.top : target.piece.bottom
                #expect(now.minY >= -0.6 && now.maxY <= 400.6 || abs((isAtLowerEdge ? now.maxY : now.minY) - edge) < 0.6, "\(frames): \(now), \(target.piece)")
                #expect(list.model.moves.first?.groupID == target.piece.group)
            }
        }

        // MARK: The app changes the list meanwhile

        /// The app takes all items out of the held item's group, in view or far away: the drag is over, and nothing scrolls on.
        @Test(arguments: [12, 200]) func theGroupOfTheHeldItemIsEmptiedWhileItScrolls(frames: Int) async throws {
            let list = HiddenWindowList(model())
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: frames)
            let edges = try edges(list)
            #expect(edges.isRunning && (list.state.rowRecords[5] == nil) == (frames > 100))
            list.model.groups[0].items = []
            list.waitUntilStill(2)
            try await list.waitForDelayedWork("the item of the emptied group is let go") { list.state.heldItemID == nil }
            #expect(list.state.heldItemID == nil && !edges.isRunning && list.state.line == nil && list.state.highlight == nil)
            let offsetBefore = scrollOffset(list)
            for _ in 0..<20 { edges.step(seconds: 1 / 120); list.turn() }
            #expect(scrollOffset(list) == offsetBefore)
            list.drop(atLowerEdge)
            #expect(list.model.moves.isEmpty)
            // The group is empty now, and takes an item.
            list.scroll(to: 0)
            list.waitUntilStill(20)
            #expect(list.state.emptyGroups[0]?.emptyGroup?.frame == CGRect(x: 0, y: 36, width: 300, height: 32) && list.state.rowRecords[5] == nil)
            let other = try #require(list.state.rowRecords.values.compactMap(\.row).first { $0.group == 1 })
            list.hold(from: CGPoint(x: 40, y: other.frame.midY), at: CGPoint(x: 40, y: 50))
            #expect(list.state.highlight == list.state.emptyGroups[0]?.emptyGroup?.frame)
            list.drop(CGPoint(x: 40, y: 50))
            #expect(list.model.moves == [LazyReorderMove(itemID: other.id, groupID: 0, nextItemID: nil)])
        }

        /// Another group is emptied under the pointer: its background comes, in the same turn as its new view.
        @Test func aGroupThatIsEmptiedAtTheEdgeShowsItsBackground() throws {
            let list = HiddenWindowList(model([3], groups: 40))
            defer { list.close() }
            list.hold(from: pointInItem5, at: atLowerEdge)
            try runEdgeScroll(list, frames: 150)
            let point = CGPoint(x: 40, y: 200)
            list.hold(from: pointInItem5, at: point)
            #expect(list.state.line != nil && list.state.highlight == nil)
            for group in list.model.groups.indices.dropFirst() { list.model.groups[group].items = [] }
            list.waitUntilStill()
            let target = try #require(wanted(200, pieces(list)))
            #expect(target.area != nil && list.state.line == nil && list.state.heldItemID == 5)
            #expect(abs((list.state.highlight?.minY ?? -1) - (target.area?.lowerBound ?? -2)) < 0.1)
            list.drop(point)
            #expect(list.model.moves == [LazyReorderMove(itemID: 5, groupID: target.piece.group, nextItemID: nil)])
        }
    }
}
