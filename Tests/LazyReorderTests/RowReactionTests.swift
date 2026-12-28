import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What one row was told.
private struct Lit: Equatable, CustomStringConvertible {
    var isNearest = false
    var edge: VerticalEdge?

    static let nothing = Lit(), top = Lit(isNearest: true, edge: .top), bottom = Lit(isNearest: true, edge: .bottom), refused = Lit(isNearest: true)
    var description: String { isNearest ? edge.map { $0 == .top ? "top" : "bottom" } ?? "refused" : edge == nil ? "nothing" : "an edge alone" }
}

/// What the readers of the rows were evaluated with.
private final class RowLog {
    /// By item, also of a row that is out of view.
    var last: [Int: Lit] = [:]
    /// Each evaluation, in order.
    var evaluated: [Int] = []

    func note(_ item: Int, _ lit: Lit) {
        last[item] = lit
        evaluated.append(item)
    }

    /// Those that show something now, by item.
    var shown: [Int: Lit] { last.filter { $0.value != .nothing } }
}

/// How the app animates what a row shows.
private enum Fade: CaseIterable { case none, value, onChange, transition }

/// Green where the line is at the row, red where the row is refused, else nothing.
private struct Paint: View {
    let lit: Lit
    var fade = Fade.none
    @State private var shown = Lit.nothing

    var body: some View {
        switch fade {
        case .none: fill(lit)
        case .value: fill(lit).animation(.linear(duration: 2), value: lit.isNearest)
        case .onChange: fill(shown).onChange(of: lit) { withAnimation(.linear(duration: 2)) { shown = lit } }
        case .transition:
            ZStack {
                if lit.isNearest { fill(lit).transition(.opacity) }
            }
            .animation(.linear(duration: 2), value: lit.isNearest)
        }
    }

    private func fill(_ lit: Lit) -> some View {
        Rectangle().fill(lit.isNearest ? lit.edge != nil ? Color(red: 0, green: 1, blue: 0) : Color(red: 1, green: 0, blue: 0) : Color.clear)
    }
}

/// One list whose rows react, with a heading of 36 and rows of 40: row `i` of the first group from `36 + 40 * i`.
private struct LitList: View {
    let model: ListModel, state: DragState<Int, Int>, log: RowLog
    /// The first index that no item may be moved to. `nil`: every move may be made.
    var refusedFrom: Int?
    var fade = Fade.none

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(group.items, in: group.id) { item in
                        TestRow(item: item, model: model).overlay {
                            LazyReorderRowReader { row in
                                let lit = Lit(isNearest: row.isNearestToPointer, edge: row.dropLineEdge)
                                let _ = log.note(item.id, lit)
                                Paint(lit: lit, fade: fade)
                            }
                            .allowsHitTesting(false)
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) },
            allowsMove: refusedFrom.map { index in { _, move in move.destination.indexInGroup < index } }, preview: nil, state: state
        ))
        .tint(Color(red: 0, green: 0, blue: 1))
    }
}

/// Item 0 is taken at its middle.
private let press = CGPoint(x: 40, y: 56)

/// A point in the upper or the lower half of row `row` of a list that is not scrolled.
private func inRow(_ row: Int, lowerHalf: Bool = false) -> CGPoint { CGPoint(x: 40, y: 36 + 40 * CGFloat(row) + (lowerHalf ? 30 : 10)) }

extension HiddenWindowListTests {
    @Suite(.serialized) struct RowReactionTests {
        private func makeList(_ log: RowLog, items count: Int = 100, firstID: Int = 0, _ configure: (inout LitList) -> Void = { _ in }) -> HiddenWindowList {
            HiddenWindowList(ListModel([ItemGroup(id: 0, items: (firstID..<firstID + count).map { Item(id: $0) })])) { model, state in
                var list = LitList(model: model, state: state, log: log)
                configure(&list)
                return list
            }
        }

        /// With no picture of the library, which would lie over the rows that are looked at.
        private func holdAndWait(_ point: CGPoint, in list: HiddenWindowList) async throws {
            list.hold(from: press, at: point, takesPicture: false)
            try await list.runDelayedWork()
        }

        @Test func aRowIsToldTheEdgeOfTheLine() async throws {
            let log = RowLog(), list = makeList(log)
            defer { list.close() }
            try await holdAndWait(inRow(5), in: list)
            #expect(log.shown == [5: .top] && list.state.line?.midY == 236, "\(log.shown)")
            #expect(list.colors(inPixelColumn: 150)[250] == .green, "not seen")
            try await holdAndWait(inRow(5, lowerHalf: true), in: list)
            #expect(log.shown == [5: .bottom] && list.state.line?.midY == 276, "\(log.shown)")
            // Its own place has a line too.
            try await holdAndWait(inRow(0, lowerHalf: true), in: list)
            #expect(log.shown == [0: .bottom] && list.state.line != nil, "\(log.shown)")
            try await holdAndWait(CGPoint(x: -40, y: 100), in: list)
            #expect(log.shown.isEmpty, "\(log.shown)")
        }

        @Test func aRefusedPlaceHasNoEdge() async throws {
            let log = RowLog(), list = makeList(log) { $0.refusedFrom = 5 }
            defer { list.close() }
            try await holdAndWait(inRow(3), in: list)
            #expect(log.shown == [3: .top], "\(log.shown)")
            try await holdAndWait(inRow(7), in: list)
            #expect(log.shown == [7: .refused] && list.state.line == nil, "\(log.shown)")
            #expect(list.colors(inPixelColumn: 150)[330] == .red, "not seen")
        }

        @Test func theValuesFollowAScrollAndAHeightThatChanges() async throws {
            let log = RowLog(), list = makeList(log)
            defer { list.close() }
            try await holdAndWait(inRow(5), in: list)
            #expect(log.shown == [5: .top], "\(log.shown)")
            // The pointer stands still, at 246: the list goes up under it by two rows.
            list.scroll(to: 80)
            try await list.runDelayedWork()
            #expect(log.shown == [7: .top], "\(log.shown)")
            list.scroll(to: 0)
            try await list.runDelayedWork()
            #expect(log.shown == [5: .top], "\(log.shown)")
            // Row 1 is higher by 40, so row 4 stands where row 5 stood.
            list.model.groups[0].items[1].height = 80
            list.wait("row 4 has gone down") { list.state.rowRecords[4]?.row?.frame.minY == 236 }
            try await list.runDelayedWork()
            #expect(log.shown == [4: .top], "\(log.shown)")
        }

        @Test func aRowThatIsTakenDownIsNotLeftLit() async throws {
            let log = RowLog(), list = makeList(log, items: 500)
            defer { list.close() }
            try await holdAndWait(inRow(5), in: list)
            #expect(log.shown == [5: .top], "\(log.shown)")
            // Out of view, and built again when it comes back, while the pointer is elsewhere.
            list.scroll(to: 8_000)
            try await list.runDelayedWork()
            try await holdAndWait(inRow(2), in: list)
            list.scroll(to: 0)
            try await list.runDelayedWork()
            #expect(log.shown == [2: .top], "\(log.shown)")
            // The row that is told leaves the view, and the drag ends.
            try await holdAndWait(inRow(5), in: list)
            list.scroll(to: 8_000)
            try await list.runDelayedWork()
            list.state.cancel()
            try await list.runDelayedWork()
            log.last = [:]
            list.scroll(to: 0)
            try await list.runDelayedWork()
            #expect(log.shown.isEmpty && list.colors(inPixelColumn: 150).count { $0 == .green } == 0, "\(log.shown)")
        }

        @Test func onlyTheRowThatIsLeftAndTheOneThatIsEnteredAreEvaluated() async throws {
            let log = RowLog(), list = makeList(log)
            defer { list.close() }
            try await holdAndWait(inRow(5), in: list)
            log.evaluated = []
            list.model.evaluatedItemIDs = []
            try await holdAndWait(inRow(7), in: list)
            #expect(Set(log.evaluated) == [5, 7] && log.evaluated.count == 2 && list.model.evaluatedItemIDs.isEmpty, "\(log.evaluated) \(list.model.evaluatedItemIDs)")
            log.evaluated = []
            for step in 0..<8 { try await holdAndWait(CGPoint(x: 40 + CGFloat(step), y: inRow(7).y + CGFloat(step)), in: list) }
            #expect(log.evaluated.isEmpty, "\(log.evaluated)")
        }

        /// How a drag ends.
        enum End: CaseIterable { case drop, dropWithoutMove, cancel, dropOutside, heldItemDeleted }

        /// With the first picture after the end nothing of a reaction is seen, also one the app animates and that is on its
        /// way, in the row the pointer is at and in one it has just left.
        @Test(arguments: End.allCases, [false, true]) func everyWayADragEndsTakesTheRowsReactionAway(end: End, hasJustLeft: Bool) async throws {
            var seen: [String] = []
            for fade in Fade.allCases {
                // No red row: a drop moves rows, and all of them look alike.
                let log = RowLog(), list = makeList(log, firstID: 10) { $0.fade = fade }
                defer { list.close() }
                /// The very colors down one column of the rows, so that a fade shows too.
                func shown() -> [NSColor?] {
                    let picture = list.renderedImage()
                    return stride(from: 40, to: 400, by: 4).map { picture.colorAt(x: 250, y: $0) }
                }
                let rest = shown()
                try await holdAndWait(inRow(3), in: list)
                try await Task.sleep(for: .milliseconds(150))
                if fade == .none { #expect(list.colors(inPixelColumn: 250)[170] == .green, "no reaction was seen") }
                if hasJustLeft {
                    try await holdAndWait(inRow(6), in: list)
                    try await Task.sleep(for: .milliseconds(30))
                }
                switch end {
                case .drop: list.drop(hasJustLeft ? inRow(6) : inRow(3))
                case .dropWithoutMove: list.drop(inRow(0))
                case .cancel: list.state.cancel()
                case .dropOutside: list.drop(CGPoint(x: -40, y: 100))
                case .heldItemDeleted: list.model.groups[0].items.removeFirst()
                }
                list.turn()
                // The rows are all white, so a move shows nothing.
                for frame in 0..<8 {
                    let now = shown()
                    if now != rest { seen.append("\(fade), frame \(frame): \(zip(now, rest).count { $0 != $1 }) places differ") }
                    try await Task.sleep(for: .milliseconds(10))
                    list.turn()
                }
                #expect(list.state.heldItemID == nil && log.shown.isEmpty, "\(fade): \(log.shown)")
            }
            #expect(seen.isEmpty, "\(seen)")
        }
    }
}
