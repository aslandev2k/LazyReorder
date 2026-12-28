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

    var model: ListModel {
        switch self {
        case .one: model([10_000]) { _ in 40 }
        case .groups: .twentyGroupsOf500()
        case .uneven: model([10, 3_000, 40, 2_500, 450, 1_000, 3_000]) { _ in 40 }
        case .mixed: model([10_000]) { CGFloat(20 + $0 * 7_919 % 81) }
        case .steep: model([10_000]) { $0 < 5_000 ? 30 : 90 }
        }
    }

    private func model(_ counts: [Int], _ height: (Int) -> CGFloat) -> ListModel {
        var next = 0
        return ListModel(counts.enumerated().map { groupIndex, count in
            defer { next += count }
            return ItemGroup(id: groupIndex, items: (next..<next + count).map { Item(id: $0, height: height($0)) })
        })
    }
}

extension HiddenWindowListTests {
    /// Searched from where the item was taken, a drop read up to 28,000 ids in a list of 10,000, and 112,000 with two lists.
    struct FarDropTests {
        private nonisolated static let scrollFractions: [CGFloat] = [0.2, 0.47, 0.8, 0.95]

        /// Rows of different heights: SwiftUI guesses how high those are that it has not built, and is wrong by some rows.
        private static func maximumIDReads(for kind: LongList) -> Int { kind == .mixed ? 1_000 : 350 }

        private func reads(_ act: () throws -> Void) rethrows -> Int {
            let before = IDReads.count
            try act()
            return IDReads.count - before
        }

        private func scroll(_ list: HiddenWindowList, toFraction fraction: CGFloat, in scrollView: NSScrollView? = nil) throws {
            let scrollView = try #require(scrollView ?? list.scrollView), end = try #require(scrollView.documentView).frame.height - HiddenWindowList.size.height
            scrollView.contentView.scroll(to: CGPoint(x: 0, y: fraction * end))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            list.waitUntilStill(20)
        }

        /// Three movements: with the third one the held item is looked for.
        private func hold(_ list: HiddenWindowList, at start: CGPoint, to end: CGPoint, takesPicture: Bool = true) {
            for _ in 0..<3 { list.state.drag(from: start, to: end, takesPicture: takesPicture) }
        }

        /// The row at a height, or the next one below it.
        private func row(_ list: HiddenWindowList, at y: CGFloat, from x: CGFloat = 0) throws -> RowFrame<Int, Int> {
            try #require(list.state.rowRecords.values.compactMap(\.row).filter { $0.frame.minX >= x && $0.frame.maxY > y && $0.frame.minY < 400 }.min { $0.frame.minY < $1.frame.minY })
        }

        /// Drops the held item before a row in the lower half of the view.
        /// - Returns: how many ids were read, and how many rows were looked at for each that is built.
        private func dropLower(_ list: HiddenWindowList, from start: CGPoint, x: CGFloat = 40) throws -> (ids: Int, rows: Int) {
            let held = try #require(list.state.heldItemID), targetRow = try row(list, at: 300, from: x - 40), end = CGPoint(x: x, y: targetRow.frame.minY + 2)
            hold(list, at: start, to: end)
            let looked = list.state.rowsLookedAt, built = list.state.rowRecords.count
            let ids = reads { list.drop(end); list.waitUntilStill() }
            #expect(list.model.moves.last == MoveEnd(itemID: held, groupID: targetRow.group, nextItemID: targetRow.id))
            let items = list.model.groups[targetRow.group].items.map(\.id), now = try #require(items.firstIndex(of: held))
            #expect(items[now + 1] == targetRow.id)
            return (ids, (list.state.rowsLookedAt - looked) / max(built, 1))
        }

        @Test(arguments: LongList.allCases) func aDropFarAwayReadsFewIds(kind: LongList) throws {
            let start = CGPoint(x: 40, y: 60)
            for fraction in [0] + Self.scrollFractions {
                let list = HiddenWindowList(kind.model)
                defer { list.close() }
                hold(list, at: start, to: CGPoint(x: 40, y: 200))
                try scroll(list, toFraction: fraction)
                let (ids, rows) = try dropLower(list, from: start)
                #expect(ids <= (fraction == 0 ? 150 : Self.maximumIDReads(for: kind)), "\(kind.rawValue), \(fraction) down: \(ids)")
                // Not once more for each of them: SwiftUI may keep over 100 rows.
                #expect(rows <= 4, "\(kind.rawValue), \(fraction) down: \(rows)")
            }
        }

        @Test(arguments: LongList.allCases) func aPressFarDownReadsFewIds(kind: LongList) throws {
            for fraction in Self.scrollFractions { for takesPicture in [true, false] {
                let list = HiddenWindowList(kind.model, preview: takesPicture ? nil : { _ in Color.blue })
                defer { list.close() }
                try scroll(list, toFraction: fraction)
                let taken = try row(list, at: 150)
                let ids = reads { hold(list, at: CGPoint(x: 40, y: taken.frame.midY), to: CGPoint(x: 40, y: 250), takesPicture: takesPicture) }
                #expect(ids <= Self.maximumIDReads(for: kind), "\(kind.rawValue), \(fraction) down: \(ids)")
                #expect(list.state.heldItemID == taken.id)
                if !takesPicture { #expect((list.state.heldPicture?.item as? Item)?.id == taken.id) }
            } }
        }

        /// What is known of the place is wrong by thousands then: it costs reads, and nothing else.
        @Test(arguments: [true, false]) func anItemIsFoundAfterTheListChanged(isDrawn: Bool) throws {
            let list = HiddenWindowList(LongList.one.model), start = CGPoint(x: 40, y: 60)
            defer { list.close() }
            hold(list, at: start, to: CGPoint(x: 40, y: 200))
            let held = try #require(list.state.heldItemID)
            try scroll(list, toFraction: 0.8)
            let targetRow = try row(list, at: 300)
            list.model.groups[0].items.removeAll { $0.id != held && $0.id < targetRow.id - 4_000 }
            // Whether the list is drawn before the drop is what the two cases differ in.
            if isDrawn { list.waitUntilStill(20) }
            _ = try dropLower(list, from: start)
        }

        @Test func theItemsOfABindingAreFoundToo() throws {
            let list = HiddenWindowList(LongList.one.model) { model, state in ListWithBoundItems(model: model, state: state) }, start = CGPoint(x: 40, y: 60)
            defer { list.close() }
            hold(list, at: start, to: CGPoint(x: 40, y: 200))
            try scroll(list, toFraction: 0.8)
            let (ids, _) = try dropLower(list, from: start)
            #expect(ids <= 350, "\(ids)")
        }

        /// Taken far down in one list, and dropped far down in the other.
        @Test func twoListsSideBySideReadFewIds() throws {
            let list = HiddenWindowList(ListModel((0..<2).map { groupIndex in ItemGroup(id: groupIndex, items: (groupIndex * 10_000 ..< groupIndex * 10_000 + 10_000).map { Item(id: $0) }) })) { TwoListsSideBySide(model: $0, state: $1) }
            defer { list.close() }
            func scrollViews(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
            let both = scrollViews(in: list.view).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            try #require(both.count == 2)
            try scroll(list, toFraction: 0.3, in: both[0])
            try scroll(list, toFraction: 0.8, in: both[1])
            let start = CGPoint(x: 40, y: 60)
            let taken = reads { hold(list, at: start, to: CGPoint(x: 190, y: 200)) }
            #expect(taken <= 350, "\(taken)")
            let (ids, rows) = try dropLower(list, from: start, x: 190)
            #expect(ids <= 350 && rows <= 4, "\(ids), \(rows)")
            #expect(list.model.moves.last?.destination.groupID == 1)
        }
    }
}

private struct ListWithBoundItems: View {
    @Bindable var model: ListModel
    let state: DragState<Int, Int>

    var body: some View {
        ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach($model.groups[0].items, in: 0) { TestRow(item: $0.wrappedValue, model: model) } } }
            .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }
}

private struct TwoListsSideBySide: View {
    let model: ListModel
    let state: DragState<Int, Int>

    var body: some View {
        HStack(spacing: 0) {
            ForEach(model.groups) { group in
                ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) } } }
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }
}
