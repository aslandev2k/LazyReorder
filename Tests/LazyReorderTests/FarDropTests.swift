import SwiftUI
import Testing
@testable import LazyReorder

/// Lists of 10,000 items: how many ids are read to find the few that a press and a drop need.
enum LongList: String, CaseIterable {
    case one = "one group"
    case groups = "20 groups"
    case uneven = "groups of 10 to 3,000"
    case mixed = "heights from 20 to 100"
    case steep = "the second half three times as high"

    var model: Model {
        switch self {
        case .one: model([10_000]) { _ in 40 }
        case .groups: .long()
        case .uneven: model([10, 3_000, 40, 2_500, 450, 1_000, 3_000]) { _ in 40 }
        case .mixed: model([10_000]) { CGFloat(20 + $0 * 7_919 % 81) }
        case .steep: model([10_000]) { $0 < 5_000 ? 30 : 90 }
        }
    }

    private func model(_ counts: [Int], _ height: (Int) -> CGFloat) -> Model {
        var next = 0
        return Model(counts.enumerated().map { part, count in
            defer { next += count }
            return Part(id: part, items: (next..<next + count).map { Item(id: $0, height: height($0)) })
        })
    }
}

extension ShownListTests {
    /// Searched from where the item was taken, a drop read up to 28,000 ids in a list of 10,000, and 112,000 with two lists.
    struct FarDropTests {
        private nonisolated static let shares: [CGFloat] = [0.2, 0.47, 0.8, 0.95]

        /// Rows of different heights: SwiftUI guesses how high those are that it has not built, and is wrong by some rows.
        private static func most(_ kind: LongList) -> Int { kind == .mixed ? 1_000 : 350 }

        private func reads(_ act: () throws -> Void) rethrows -> Int {
            let before = IDReads.count
            try act()
            return IDReads.count - before
        }

        private func jump(_ list: ShownList, _ share: CGFloat, in scroller: NSScrollView? = nil) throws {
            let scroller = try #require(scroller ?? list.scroller), end = try #require(scroller.documentView).frame.height - ShownList.size.height
            scroller.contentView.scroll(to: CGPoint(x: 0, y: share * end))
            scroller.reflectScrolledClipView(scroller.contentView)
            list.settle(20)
        }

        /// Three movements: with the third one the held item is looked for.
        private func press(_ list: ShownList, at start: CGPoint, to end: CGPoint, takesPicture: Bool = true) {
            for _ in 0..<3 { list.state.drag(from: start, to: end, takesPicture: takesPicture) }
        }

        /// The row at a height, or the next one below it.
        private func row(_ list: ShownList, at y: CGFloat, from x: CGFloat = 0) throws -> RowFrame<Int, Int> {
            try #require(list.state.links.values.compactMap(\.row).filter { $0.frame.minX >= x && $0.frame.maxY > y && $0.frame.minY < 400 }.min { $0.frame.minY < $1.frame.minY })
        }

        /// Drops the held item before a row in the lower half of the view.
        /// - Returns: how many ids were read, and how many rows were looked at for each that is built.
        private func dropLower(_ list: ShownList, from start: CGPoint, x: CGFloat = 40) throws -> (ids: Int, rows: Int) {
            let held = try #require(list.state.held), place = try row(list, at: 300, from: x - 40), end = CGPoint(x: x, y: place.frame.minY + 2)
            press(list, at: start, to: end)
            let looked = list.state.rowsLookedAt, built = list.state.links.count
            let ids = reads { list.drop(end); list.settle() }
            #expect(list.model.moves.last == LazyReorderMove(item: held, group: place.group, before: place.id))
            let items = list.model.parts[place.group].items.map(\.id), now = try #require(items.firstIndex(of: held))
            #expect(items[now + 1] == place.id)
            return (ids, (list.state.rowsLookedAt - looked) / max(built, 1))
        }

        @Test(arguments: LongList.allCases) func aDropFarAwayReadsFewIds(kind: LongList) throws {
            let start = CGPoint(x: 40, y: 60)
            for share in [0] + Self.shares {
                let list = ShownList(kind.model)
                defer { list.close() }
                press(list, at: start, to: CGPoint(x: 40, y: 200))
                try jump(list, share)
                let (ids, rows) = try dropLower(list, from: start)
                #expect(ids <= (share == 0 ? 150 : Self.most(kind)), "\(kind.rawValue), \(share) down: \(ids)")
                // Not once more for each of them: SwiftUI may keep over 100 rows.
                #expect(rows <= 4, "\(kind.rawValue), \(share) down: \(rows)")
            }
        }

        @Test(arguments: LongList.allCases) func aPressFarDownReadsFewIds(kind: LongList) throws {
            for share in Self.shares { for takesPicture in [true, false] {
                let list = ShownList(kind.model, picture: takesPicture ? nil : { _ in Color.blue })
                defer { list.close() }
                try jump(list, share)
                let taken = try row(list, at: 150)
                let ids = reads { press(list, at: CGPoint(x: 40, y: taken.frame.midY), to: CGPoint(x: 40, y: 250), takesPicture: takesPicture) }
                #expect(ids <= Self.most(kind), "\(kind.rawValue), \(share) down: \(ids)")
                #expect(list.state.held == taken.id)
                if !takesPicture { #expect((list.state.picture?.item as? Item)?.id == taken.id) }
            } }
        }

        /// What is known of the place is wrong by thousands then: it costs reads, and nothing else.
        @Test(arguments: [true, false]) func anItemIsFoundAfterTheListChanged(isDrawn: Bool) throws {
            let list = ShownList(LongList.one.model), start = CGPoint(x: 40, y: 60)
            defer { list.close() }
            press(list, at: start, to: CGPoint(x: 40, y: 200))
            let held = try #require(list.state.held)
            try jump(list, 0.8)
            let place = try row(list, at: 300)
            list.model.parts[0].items.removeAll { $0.id != held && $0.id < place.id - 4_000 }
            // Whether the list is drawn before the drop is what the two cases differ in.
            if isDrawn { list.settle(20) }
            _ = try dropLower(list, from: start)
        }

        @Test func theItemsOfABindingAreFoundToo() throws {
            let list = ShownList(LongList.one.model) { model, state in BoundList(model: model, state: state) }, start = CGPoint(x: 40, y: 60)
            defer { list.close() }
            press(list, at: start, to: CGPoint(x: 40, y: 200))
            try jump(list, 0.8)
            let (ids, _) = try dropLower(list, from: start)
            #expect(ids <= 350, "\(ids)")
        }

        /// Taken far down in one list, and dropped far down in the other.
        @Test func twoListsSideBySideReadFewIds() throws {
            let list = ShownList(Model((0..<2).map { part in Part(id: part, items: (part * 10_000 ..< part * 10_000 + 10_000).map { Item(id: $0) }) })) { TwoLists(model: $0, state: $1) }
            defer { list.close() }
            func scrollers(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollers) }
            let both = scrollers(list.view).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            try #require(both.count == 2)
            try jump(list, 0.3, in: both[0])
            try jump(list, 0.8, in: both[1])
            let start = CGPoint(x: 40, y: 60)
            let taken = reads { press(list, at: start, to: CGPoint(x: 190, y: 200)) }
            #expect(taken <= 350, "\(taken)")
            let (ids, rows) = try dropLower(list, from: start, x: 190)
            #expect(ids <= 350 && rows <= 4, "\(ids), \(rows)")
            #expect(list.model.moves.last?.group == 1)
        }
    }
}

private struct BoundList: View {
    @Bindable var model: Model
    let state: DragState<Int, Int>

    var body: some View {
        ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach($model.parts[0].items, in: 0) { TestRow(item: $0.wrappedValue, model: model) } } }
            .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0], pulse: false, move: { _ in }, picture: nil, state: state))
    }
}

private struct TwoLists: View {
    let model: Model
    let state: DragState<Int, Int>

    var body: some View {
        HStack(spacing: 0) {
            ForEach(model.parts) { part in
                ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach(part.items, in: part.id) { TestRow(item: $0, model: model) } } }
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groups: model.parts.map(\.id), pulse: false, move: { _ in }, picture: nil, state: state))
    }
}
