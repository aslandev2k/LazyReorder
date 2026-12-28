import Foundation
import Testing
@testable import LazyReorder

/// The drag without any view: rows of 40 points, 1 to 5, in one group.
struct DragStateTests {
    private final class List {
        let state = DragState<Int, String>()
        var order = [1, 2, 3, 4, 5] { didSet { tell() } }
        var moves: [LazyReorderMove<Int, String>] = []
        var records: [Int: RowRecord<Int, String>] = [:]

        init() {
            state.updateGroupOrder(["a"])
            tell()
            state.containerBounds = CGRect(x: 0, y: 0, width: 100, height: 300)
            for id in order { build(id) }
        }

        struct PlainItem: Identifiable { let id: Int }
        private func tell() { state.updateItems(GroupItems(order.map(PlainItem.init)), for: "a") }

        func frame(_ index: Int, height: CGFloat = 40) -> CGRect { CGRect(x: 0, y: CGFloat(index) * 40, width: 100, height: height) }

        func build(_ id: Int, height: CGFloat = 40) {
            let record = records[id] ?? RowRecord()
            records[id] = record
            state.appeared(id, record)
            state.placed(RowFrame(id: id, group: "a", frame: frame(order.firstIndex(of: id) ?? 0, height: height), viewport: state.containerBounds), record)
        }

        func moveRow(_ id: Int, toY y: CGFloat) {
            guard let record = records[id] else { return }
            state.placed(RowFrame(id: id, group: "a", frame: CGRect(x: 0, y: y, width: 100, height: 40), viewport: state.containerBounds), record)
        }

        func takeDown(_ id: Int) { if let record = records[id] { state.disappeared(id, record) } }
        func movePointer(from start: CGFloat, to end: CGFloat) { state.drag(from: CGPoint(x: 10, y: start), to: CGPoint(x: 10, y: end), takesPicture: true) }
        /// Two movements: with the second one the row is dimmed and the line there.
        func hold(from start: CGFloat, at end: CGFloat) { for _ in 0..<2 { movePointer(from: start, to: end) } }
        func drop(_ y: CGFloat, x: CGFloat = 10) { state.drop(at: CGPoint(x: x, y: y)) { self.moves.append($0) } }

        var isDragCleared: Bool { state.heldItemID == nil && state.line == nil && state.heldPicture == nil && records.values.allSatisfy { $0.isDimmed != true } }
    }

    private let list = List()

    /// The turn that takes the picture does not have the work of the row and the line too.
    @Test func dimsAFrameAfterThePictureAlsoWhenThePointerStandsStill() async throws {
        list.movePointer(from: 50, to: 110)
        #expect(list.state.heldItemID == 2 && list.state.heldPicture != nil && list.records[2]?.isDimmed != true && list.state.line == nil)
        try await sleepUntil("the row is dimmed and the line shown with no movement", interval: .milliseconds(5), snapshot: { list.state.line }, condition: { list.state.line != nil })
        #expect(list.records[2]?.isDimmed == true && list.state.line != nil)
        list.drop(110)
        #expect(list.isDragCleared)
        // Let go before that: it lands, and nothing comes later.
        list.movePointer(from: 50, to: 110)
        list.drop(110)
        #expect(list.moves.count == 2)
        // Nothing tells that nothing comes, so this is its time: the library puts the dimming off by 8 ms.
        try await Task.sleep(for: .milliseconds(60))
        #expect(list.isDragCleared)
    }

    @Test func holdsDimsAndDropsOnce() {
        list.hold(from: 50, at: 60)
        #expect(list.state.heldItemID == 2 && list.records[2]?.isDimmed == true && list.state.heldPicture?.grabPoint == CGPoint(x: 10, y: 10))
        #expect(list.records.values.count { $0.isDimmed == true } == 1)
        list.hold(from: 50, at: 125)
        #expect(list.state.line?.midY == 120 && list.moves.isEmpty)
        list.drop(155)
        #expect(list.moves == [MoveEnd(itemID: 2, groupID: "a", nextItemID: 5)])
        #expect(list.isDragCleared)
    }

    @Test(arguments: [45.0, 75, 25, 85]) func itsOwnPlaceIsNoMove(y: CGFloat) {
        list.hold(from: 50, at: 60)
        list.drop(y)
        #expect(list.moves.isEmpty && list.isDragCleared)
    }

    @Test func outsideThereIsNoLineAndNoMove() {
        list.hold(from: 50, at: 180)
        #expect(list.state.line != nil)
        list.hold(from: 50, at: 350)
        #expect(list.state.line == nil && list.state.heldItemID == 2)
        list.drop(20, x: -5)
        #expect(list.moves.isEmpty && list.isDragCleared)
        // The next drag works.
        list.hold(from: 10, at: 100)
        list.drop(190)
        #expect(list.moves.count == 1)
    }

    @Test func aPressBesideTheRowsHoldsNothing() {
        list.hold(from: 250, at: 100)
        #expect(list.isDragCleared)
        // Nor does it take a row that comes under it later.
        list.build(5, height: 140)
        list.hold(from: 250, at: 90)
        #expect(list.isDragCleared)
        list.drop(20)
        #expect(list.moves.isEmpty)
    }

    @Test func aDragThatEndsWithNoReleaseLeavesNothing() {
        list.hold(from: 50, at: 130)
        let press = list.state.pressNumber
        list.state.dragEnded(pressNumber: press)
        #expect(list.isDragCleared && list.moves.isEmpty)
        // The end of the last one, told late, does not end the next.
        list.hold(from: 10, at: 100)
        list.state.dragEnded(pressNumber: press)
        #expect(list.state.heldItemID == 1)
        list.drop(190)
        #expect(list.moves.count == 1)
    }

    @Test func aDeletedItemIsLetGo() {
        list.hold(from: 50, at: 130)
        list.order.removeAll { $0 == 2 }
        list.takeDown(2)
        #expect(list.isDragCleared)
        list.hold(from: 50, at: 150)
        #expect(list.isDragCleared, "the rest of the drag holds nothing")
        list.drop(150)
        #expect(list.moves.isEmpty)
    }

    /// Its row is out of sight, so nothing said that it was deleted.
    @Test func anItemDeletedOutOfSightIsNotMoved() {
        list.hold(from: 50, at: 130)
        list.takeDown(2)
        #expect(list.state.heldItemID == 2)
        list.order.removeAll { $0 == 2 }
        list.drop(130)
        #expect(list.moves.isEmpty && list.isDragCleared)
    }

    @Test func aRowBuiltAgainWhileHeldIsDimmedAndCleared() {
        list.hold(from: 50, at: 130)
        let first = list.records[2]
        list.takeDown(2)
        list.records[2] = nil
        list.build(2)
        #expect(list.records[2]?.isDimmed == true && list.records[2] !== first)
        list.drop(190)
        #expect(list.isDragCleared && first?.isDimmed == false && list.moves.count == 1)
    }

    /// An item that goes to another group: the new row may come before the old one is gone.
    @Test func theNewRowOfAnItemStays() {
        let new = RowRecord<Int, String>(), row = RowFrame(id: 2, group: "b", frame: CGRect(x: 0, y: 220, width: 100, height: 40), viewport: nil)
        list.state.appeared(2, new)
        list.state.placed(row, new)
        list.takeDown(2)
        #expect(list.state.rowRecords[2] === new && list.state.rowRecords[2]?.row == row)
    }

    /// The pointer stands still, the rows do not.
    @Test func theLineFollowsAHeightThatChanges() {
        list.hold(from: 10, at: 125)
        #expect(list.state.line?.midY == 120)
        // The third row grows from 80-120 to 80-160: the pointer is over its lower half now.
        list.build(3, height: 80)
        list.moveRow(4, toY: 160)
        list.moveRow(5, toY: 200)
        #expect(list.state.line?.midY == 160)
        list.drop(125)
        #expect(list.moves.first?.destination.nextItemID == 4)
    }

    /// A row that scrolls in under a pointer that stands still says where it is before it has appeared.
    @Test func aRowThatIsPlacedBeforeItAppearsCounts() {
        list.takeDown(4)
        list.hold(from: 10, at: 125)
        #expect(list.state.line?.midY == 140)
        // The pointer is over its lower half: the line is between it and the row at 160.
        let record = RowRecord<Int, String>()
        list.state.placed(RowFrame(id: 4, group: "a", frame: CGRect(x: 0, y: 122, width: 100, height: 4), viewport: list.state.containerBounds), record)
        list.state.appeared(4, record)
        #expect(list.state.line?.midY == 143)
        list.drop(300, x: -5)
    }

    @Test func theOrderAtTheReleaseCounts() {
        list.hold(from: 50, at: 170)
        list.order = [1, 2, 3, 4, 9, 5]
        list.drop(155)
        #expect(list.moves.first?.destination.nextItemID == 9)
    }

    @Test func theAppsOwnPictureGetsTheItem() {
        list.state.drag(from: CGPoint(x: 10, y: 50), to: CGPoint(x: 10, y: 60), takesPicture: false)
        #expect((list.state.heldPicture?.item as? List.PlainItem)?.id == 2)
    }

    @Test func aListOfOneItemHasNowhereToGo() {
        for id in [2, 3, 4, 5] { list.takeDown(id) }
        list.order = [1]
        list.hold(from: 10, at: 200)
        list.drop(200)
        #expect(list.moves.isEmpty && list.isDragCleared)
    }
}
