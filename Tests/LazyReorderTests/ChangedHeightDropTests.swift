import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

extension ShownListTests {
    /// The app shows the item taller or lower from the drop on, such as a full row in place of a compact one. A heading
    /// is 36 high, the other rows 40.
    @Suite struct ChangedHeightDropTests {
        struct Case: CustomTestStringConvertible {
            var isFromAbove: Bool, isToOtherGroup: Bool, before: CGFloat, after: CGFloat
            var testDescription: String { "from \(isFromAbove ? "above" : "below"), \(isToOtherGroup ? "to another group" : "in one list"), \(before) to \(after)" }
        }
        nonisolated static let cases = [true, false].flatMap { isFromAbove in
            [true, false].flatMap { isToOtherGroup in
                [(40.0, 200.0), (40, 60), (160, 40), (40, 40)].map { Case(isFromAbove: isFromAbove, isToOtherGroup: isToOtherGroup, before: $0.0, after: $0.1) }
            }
        }

        private func place(_ list: ShownList) -> CGFloat { list.scroller?.contentView.bounds.minY ?? -1 }

        /// Item 5 is the third of the rows at the end it starts from. The other group has 60 rows.
        private func list(_ one: Case) -> ShownList {
            var rows = (100..<160).map { Item(id: $0) }
            let own = Item(id: 5, height: one.before)
            let model: Model
            if one.isToOtherGroup {
                let few = [Item(id: 1), Item(id: 2), own, Item(id: 3)]
                model = Model(one.isFromAbove ? [Part(id: 0, items: few), Part(id: 1, items: rows)] : [Part(id: 0, items: rows), Part(id: 1, items: few + (200..<260).map { Item(id: $0) })])
            } else {
                rows.insert(own, at: one.isFromAbove ? 2 : 25)
                model = Model([Part(id: 0, items: rows)])
            }
            model.onMove = { model, move in
                var parts = model.parts
                move.apply(to: &parts, items: \.items)
                for part in parts.indices { for item in parts[part].items.indices where parts[part].items[item].id == 5 { parts[part].items[item].height = one.after } }
                model.parts = parts
            }
            return ShownList(model)
        }

        /// SwiftUI moves nothing that is seen then, so the list has nothing to go back for.
        @Test(arguments: cases) func theListStaysWhenTheItemWasInSight(one: Case) throws {
            let list = list(one)
            defer { list.close() }
            if !one.isFromAbove {
                for y in stride(from: CGFloat(0), through: 4_000, by: 20) where (list.state.links[5]?.row?.frame.midY ?? 1_000) > 300 { list.scroll(to: y) }
                list.settle()
            }
            let own = try #require(list.state.links[5]?.row?.frame), start = CGPoint(x: 40, y: own.midY), there = place(list)
            // The line nearest to 380, or to 20.
            let edges = list.state.links.values.compactMap(\.row).filter { $0.id != 5 && $0.frame.minY > 0 && $0.frame.maxY < 400 }.map { one.isFromAbove ? $0.frame.maxY : $0.frame.minY }
            let line = try #require(one.isFromAbove ? edges.max() : edges.min()), point = CGPoint(x: 40, y: one.isFromAbove ? line - 4 : line + 4)
            list.drag(start, point)
            #expect(abs((list.state.line?.midY ?? -1) - line) < 0.1)
            list.drop(point)
            list.turn()
            let row = try #require(list.state.links[5]?.row)
            #expect(list.model.moves.count == 1 && row.frame.height == one.after && row.group == (one.isToOtherGroup && one.isFromAbove ? 1 : 0))
            #expect(place(list) == there, "it was in sight, from \(row.frame.minY)")
            #expect(abs(row.frame.minY - (one.isFromAbove ? line - one.before : line)) < 0.1)
            list.settle(10)
            #expect(place(list) == there && list.state.links[5]?.row?.frame == row.frame, "nothing moves later")
        }

        /// The item is far above the view, so SwiftUI does shift the list: it goes back by that, and no further.
        @Test(arguments: [true, false], [60, 200]) func theListGoesBackByWhatItWasShifted(isToOtherGroup: Bool, after: CGFloat) throws {
            let list = list(Case(isFromAbove: true, isToOtherGroup: isToOtherGroup, before: 40, after: after))
            defer { list.close() }
            let start = CGPoint(x: 40, y: try #require(list.state.links[5]?.row).frame.midY), low = CGPoint(x: 40, y: 397)
            list.drag(start, low)
            let edges = try #require(list.state.stage).edges
            for _ in 0..<200 where edges.isRunning { edges.step(seconds: 1 / 120); list.turn() }
            list.drag(start, low)
            #expect(list.state.links[5] == nil && place(list) > 200, "not out of sight after 200 steps: the list is at \(place(list))")
            let line = try #require(list.state.line).midY
            let edge = try #require(list.state.links.values.compactMap(\.row?.frame).flatMap { [$0.minY, $0.maxY] }.min { abs($0 - line) < abs($1 - line) })
            list.drop(low)
            list.turn()
            let row = try #require(list.state.links[5]?.row?.frame)
            #expect(row.height == after && row.minY >= edge - 40.6 && row.minY < 400, "\(row), the place was at \(edge)")
            #expect(row.maxY <= 400.6 || row.minY <= edge - 39.4, "\(row), the place was at \(edge)")
        }
    }
}
