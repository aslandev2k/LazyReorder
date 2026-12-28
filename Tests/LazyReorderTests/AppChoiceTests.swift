import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

extension HiddenWindowListTests {
    /// What an app says or leaves out is followed, or it is told why not.
    @Suite struct AppChoiceTests {
        private final class DirectionRecorder { var direction: LayoutDirection? }

        private struct OwnPicture: View {
            let recorder: DirectionRecorder
            @Environment(\.layoutDirection) private var direction

            var body: some View {
                let _ = recorder.direction = direction
                Color(red: 1, green: 0, blue: 0).frame(width: 60, height: 20)
            }
        }

        private func short(_ count: Int = 20) -> ListModel { ListModel([ItemGroup(id: 0, items: (100..<100 + count).map { Item(id: $0) })]) }

        // MARK: The app's own picture

        @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft]) func theOwnPictureRunsAsTheAppDoes(direction: LayoutDirection) throws {
            let recorder = DirectionRecorder(), list = HiddenWindowList(short(), direction: direction, preview: { _ in OwnPicture(recorder: recorder) })
            defer { list.close() }
            // In the middle of the row, so in the middle of the picture too.
            list.hold(from: CGPoint(x: 150, y: 56), at: CGPoint(x: 150, y: 212), takesPicture: false)
            list.waitUntilStill(3)
            #expect(recorder.direction == direction)
            let picture = list.renderedImage()
            #expect(try #require(list.pixelRows(of: .red, x: 150)) == 202...221)
            #expect(list.colors(inPixelColumn: 122, of: picture)[210] == .red && list.colors(inPixelColumn: 178, of: picture)[210] == .red)
            #expect(list.colors(inPixelColumn: 118, of: picture)[210] != .red && list.colors(inPixelColumn: 182, of: picture)[210] != .red)
        }

        @Test func theOwnPictureCanBeAsWideAsTheRow() throws {
            let list = HiddenWindowList(short(), preview: { _ in Color(red: 1, green: 0, blue: 0).frame(maxWidth: .infinity) })
            defer { list.close() }
            list.hold(from: CGPoint(x: 150, y: 56), at: CGPoint(x: 150, y: 212), takesPicture: false)
            list.waitUntilStill(3)
            for x in [2, 297] { #expect(try #require(list.pixelRows(of: .red, x: x)) == 192...231) }
        }

        // MARK: A move the app refuses

        /// The rows of the pulses, some time after a drop. A drop that shows one shows it after 8 ms, and of one that shows
        /// none nothing tells: this is its time.
        private func pulses(_ list: HiddenWindowList) async throws -> [CGRect] {
            for _ in 0..<30 where list.state.overlay?.startedPulses.isEmpty == true { try await Task.sleep(for: .milliseconds(5)); list.waitUntilStill(1) }
            return try #require(list.state.overlay).startedPulses.map(\.row)
        }

        @Test(arguments: [false, true]) func aMoveTheAppRefusesHasNoPulse(refuses: Bool) async throws {
            let model = short()
            if refuses { model.onMove = { _, _ in } }
            let list = HiddenWindowList(model, showsDropPulse: true)
            defer { list.close() }
            list.hold(from: CGPoint(x: 150, y: 96), at: CGPoint(x: 150, y: 230))
            list.drop(CGPoint(x: 150, y: 230))
            #expect(model.moves.count == 1)
            #expect(try await pulses(list) == (refuses ? [] : [CGRect(x: 0, y: 196, width: 300, height: 40)]))
        }

        private struct BoundList: View {
            @Bindable var model: ListModel
            let state: DragState<Int, Int>

            var body: some View {
                ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach($model.groups[0].items, in: 0) { $item in TestRow(item: item, model: model) } } }
                    .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: true, move: { _ in }, preview: nil, state: state))
            }
        }

        /// The same with a list the app gives as a binding, as `$items` is.
        @Test(arguments: [false, true]) func aRefusedMoveOfABoundListHasNoPulse(refuses: Bool) async throws {
            let model = short()
            if refuses { model.onMove = { _, _ in } }
            let list = HiddenWindowList(model) { BoundList(model: $0, state: $1) }
            defer { list.close() }
            list.hold(from: CGPoint(x: 150, y: 60), at: CGPoint(x: 150, y: 190))
            list.drop(CGPoint(x: 150, y: 190))
            #expect(model.moves.count == 1)
            #expect(try await pulses(list).count == (refuses ? 0 : 1))
        }

        /// The app deletes the item above in the same move: the item has the same number as before, and has moved.
        @Test func anItemThatMovedByOneWhileOneAboveItGoesHasAPulse() async throws {
            let model = short()
            model.onMove = { model, move in
                move.apply(to: &model.groups, items: \.items)
                model.groups[0].items.removeFirst()
            }
            let list = HiddenWindowList(model, showsDropPulse: true)
            defer { list.close() }
            list.hold(from: CGPoint(x: 150, y: 96), at: CGPoint(x: 150, y: 150))
            list.drop(CGPoint(x: 150, y: 150))
            #expect(model.groups[0].items.prefix(3).map(\.id) == [102, 101, 103])
            #expect(try await pulses(list).count == 1)
        }

        @Test(arguments: [false, true]) func theOnlyItemOfAGroupHasAPulseOnlyWhenItGoes(refuses: Bool) async throws {
            let model = ListModel([ItemGroup(id: 0, items: [Item(id: 1)]), ItemGroup(id: 1, items: [Item(id: 2), Item(id: 3)])])
            if refuses { model.onMove = { _, _ in } }
            let list = HiddenWindowList(model, showsDropPulse: true)
            defer { list.close() }
            // Headings of 36: item 1 from 36, item 2 from 112, item 3 from 152.
            list.hold(from: CGPoint(x: 150, y: 56), at: CGPoint(x: 150, y: 185))
            list.drop(CGPoint(x: 150, y: 185))
            #expect(model.moves.count == 1)
            #expect(try await pulses(list).count == (refuses ? 0 : 1))
        }

        /// Its own row is long gone at the release.
        @Test(arguments: [false, true]) func anItemFromAGroupFarOutOfViewHasAPulse(refuses: Bool) async throws {
            let model = ListModel((0..<20).map { groupIndex in ItemGroup(id: groupIndex, items: (groupIndex * 50 ..< groupIndex * 50 + 50).map { Item(id: $0) }) })
            if refuses { model.onMove = { _, _ in } }
            let list = HiddenWindowList(model, showsDropPulse: true)
            defer { list.close() }
            let start = CGPoint(x: 150, y: 96)
            list.hold(from: start, at: CGPoint(x: 150, y: 150))
            for y in stride(from: 400, through: 12_000, by: 400) { list.scroll(to: CGFloat(y)) }
            try await list.runDelayedWork()
            list.hold(from: start, at: CGPoint(x: 150, y: 205))
            list.drop(CGPoint(x: 150, y: 205))
            let move = try #require(model.moves.first)
            #expect(move.itemID == 1 && move.destination.groupID > 2)
            #expect(try await pulses(list).count == (refuses ? 0 : 1))
        }

        /// Nobody tells of a group whose view is not evaluated, so it may still list an item that has left it. That is no
        /// refused move.
        @Test func anItemThatItsOldGroupStillListsHasAPulse() async throws {
            let state = DragState<Int, Int>(), stage = DragOverlayView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
            state.overlay = stage
            state.showsPulse = true
            state.updateGroupOrder([0, 1])
            let groups = [[1, 2], [3, 4]].map { GroupRecord(GroupItems($0.map { Item(id: $0) })) }
            for (id, group) in groups.enumerated() { state.updateItems(group, for: id) }
            let rows = (1...4).map { _ in RowRecord<Int, Int>() }
            func place(_ id: Int, _ y: CGFloat) {
                let record = rows[id - 1]
                state.placed(RowFrame(id: id, group: record.groupID ?? 0, frame: CGRect(x: 0, y: y, width: 300, height: 40), viewport: nil), record)
            }
            for id in 1...4 {
                rows[id - 1].moveToGroup((id - 1) / 2, groups[(id - 1) / 2])
                state.appeared(id, rows[id - 1])
                place(id, CGFloat(id - 1) * 40)
            }
            for _ in 0..<2 { state.drag(from: CGPoint(x: 9, y: 20), to: CGPoint(x: 9, y: 130), takesPicture: false) }
            state.drop(at: CGPoint(x: 9, y: 130)) { move in
                #expect(move.itemID == 1 && move.destination.groupID == 1 && move.destination.nextItemID == 4)
                groups[1].items = GroupItems([3, 1, 4].map { Item(id: $0) })
                state.updateItems(groups[1], for: 1)
            }
            // Its row is in the new group, and where it stands now.
            rows[0].moveToGroup(1, groups[1])
            place(1, 80)
            try await sleepUntil("the pulse of the drop is there", interval: .milliseconds(5), snapshot: { stage.startedPulses.count }, condition: { !stage.startedPulses.isEmpty })
            #expect(state.groupRecords[0]?.items?.id(0) == 1)
            #expect(stage.startedPulses.map(\.row) == [CGRect(x: 0, y: 80, width: 300, height: 40)])
        }

        // MARK: Two groups that are one

        private struct TwoGroupsInOneList: View {
            let model: ListModel
            let state: DragState<Int, Int>
            /// The group of the second one.
            let second: Int

            var body: some View {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(model.groups[0].items, in: 0) { TestRow(item: $0, model: model) }
                        LazyReorderForEach(model.groups[1].items, in: second) { TestRow(item: $0, model: model) }
                    }
                }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            }
        }

        /// The app is told a while later, or never: that it is not told, this time and half a second more has to show.
        private func isTold(_ state: DragState<Int, Int>) async throws -> Bool {
            let end = ContinuousClock.now + DragState<Int, Int>.sharedGroupWarningDelay + .milliseconds(500)
            while !state.hasWarnedOfSharedGroup, .now < end { try await Task.sleep(for: .milliseconds(10)) }
            return state.hasWarnedOfSharedGroup
        }

        /// - Parameter from: a row of the first or of the second one.
        @Test(arguments: [0, 1], [20.0, 140.0]) func twoGroupsWithOneIDAreTold(second: Int, from: Double) async throws {
            let model = ListModel([ItemGroup(id: 0, items: [Item(id: 1), Item(id: 2)]), ItemGroup(id: 1, items: [Item(id: 3), Item(id: 4)])])
            let list = HiddenWindowList(model) { TwoGroupsInOneList(model: $0, state: $1, second: second) }
            defer { list.close() }
            let to = from < 80 ? 140.0 : 20
            list.hold(from: CGPoint(x: 150, y: from), at: CGPoint(x: 150, y: to))
            list.drop(CGPoint(x: 150, y: to))
            #expect(model.moves.count == (second == 0 ? 0 : 1))
            #expect(try await isTold(list.state) == (second == 0))
        }

        /// Nothing is pinned yet: the empty group of the first one is 32 high, and takes the item for the second one.
        @Test(arguments: [0, 1]) func anEmptyGroupWithTheIDOfAnotherIsTold(second: Int) async throws {
            let model = ListModel([ItemGroup(id: 0, items: []), ItemGroup(id: 1, items: [Item(id: 3), Item(id: 4)])])
            // Told of the group of the second one, an app would change nothing in the first.
            model.onMove = { _, _ in }
            let list = HiddenWindowList(model) { TwoGroupsInOneList(model: $0, state: $1, second: second) }
            defer { list.close() }
            list.hold(from: CGPoint(x: 150, y: 52), at: CGPoint(x: 150, y: 10))
            list.drop(CGPoint(x: 150, y: 10))
            #expect(model.moves.map(\.destination.groupID) == [0])
            #expect(try await isTold(list.state) == (second == 0))
        }

        /// While an app goes from one list to another with an animation, the rows of the first are still there.
        @Test(arguments: [false, true]) func aListThatIsOnItsWayOutIsNotTold(goes: Bool) async throws {
            let state = DragState<Int, Int>(), old = GroupRecord(GroupItems([Item(id: 1), Item(id: 2)])), row = RowRecord<Int, Int>()
            state.updateGroupOrder([0])
            state.updateItems(old, for: 0)
            row.moveToGroup(0, old)
            state.appeared(1, row)
            state.placed(RowFrame(id: 1, group: 0, frame: CGRect(x: 0, y: 0, width: 300, height: 40), viewport: nil), row)
            state.updateItems(GroupRecord(GroupItems([Item(id: 3)])), for: 0)
            state.drag(from: CGPoint(x: 9, y: 20), to: CGPoint(x: 9, y: 30), takesPicture: false)
            state.cancel()
            if goes { state.disappeared(1, row) }
            #expect(try await isTold(state) == !goes)
        }

        /// A group that is shown by another view from now on is no second one.
        @Test func aGroupThatIsMadeAnewIsNotTold() async throws {
            let model = short()
            let list = HiddenWindowList(model)
            defer { list.close() }
            let old = model.groups
            model.groups = []
            list.waitUntilStill()
            model.groups = old
            list.waitUntilStill()
            try await list.runDelayedWork()
            list.hold(from: CGPoint(x: 150, y: 96), at: CGPoint(x: 150, y: 230))
            list.drop(CGPoint(x: 150, y: 230))
            #expect(model.moves.count == 1)
            #expect(try await !isTold(list.state))
        }
    }
}
