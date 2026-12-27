import Foundation
import Testing
@testable import LazyReorder

/// The drag without any view: rows of 40 points, 1 to 5, in one group.
struct DragStateTests {
    private final class List {
        let state = DragState<Int, String>()
        var order = [1, 2, 3, 4, 5] { didSet { tell() } }
        var moves: [LazyReorderMove<Int, String>] = []
        var links: [Int: RowLink<Int, String>] = [:]

        init() {
            state.note(order: ["a"])
            tell()
            state.bounds = CGRect(x: 0, y: 0, width: 100, height: 300)
            for id in order { build(id) }
        }

        struct Thing: Identifiable { let id: Int }
        private func tell() { state.note(GroupItems(order.map(Thing.init)), for: "a") }

        func frame(_ index: Int, height: CGFloat = 40) -> CGRect { CGRect(x: 0, y: CGFloat(index) * 40, width: 100, height: height) }

        func build(_ id: Int, height: CGFloat = 40) {
            let link = links[id] ?? RowLink()
            links[id] = link
            state.appeared(id, link)
            state.placed(RowFrame(id: id, group: "a", frame: frame(order.firstIndex(of: id) ?? 0, height: height), visible: state.bounds), link)
        }

        func move(_ id: Int, to y: CGFloat) {
            guard let link = links[id] else { return }
            state.placed(RowFrame(id: id, group: "a", frame: CGRect(x: 0, y: y, width: 100, height: 40), visible: state.bounds), link)
        }

        func takeDown(_ id: Int) { if let link = links[id] { state.disappeared(id, link) } }
        func move(_ from: CGFloat, _ to: CGFloat) { state.drag(from: CGPoint(x: 10, y: from), to: CGPoint(x: 10, y: to), takesPicture: true) }
        /// Two movements: with the second one the row is dimmed and the line there.
        func drag(_ from: CGFloat, _ to: CGFloat) { for _ in 0..<2 { move(from, to) } }
        func drop(_ y: CGFloat, x: CGFloat = 10) { state.drop(at: CGPoint(x: x, y: y)) { self.moves.append($0) } }

        var isClean: Bool { state.held == nil && state.line == nil && state.picture == nil && links.values.allSatisfy { $0.isDimmed != true } }
    }

    private let list = List()

    /// The turn that takes the picture does not have the work of the row and the line too.
    @Test func dimsAFrameAfterThePictureAlsoWhenThePointerStandsStill() async throws {
        list.move(50, 110)
        #expect(list.state.held == 2 && list.state.picture != nil && list.links[2]?.isDimmed != true && list.state.line == nil)
        try await sleepUntil("the row is dimmed and the line shown with no movement", every: .milliseconds(5), seen: { list.state.line }, isSo: { list.state.line != nil })
        #expect(list.links[2]?.isDimmed == true && list.state.line != nil)
        list.drop(110)
        #expect(list.isClean)
        // Let go before that: it lands, and nothing comes later.
        list.move(50, 110)
        list.drop(110)
        #expect(list.moves.count == 2)
        // Nothing tells that nothing comes, so this is its time: the library puts the dimming off by 8 ms.
        try await Task.sleep(for: .milliseconds(60))
        #expect(list.isClean)
    }

    @Test func holdsDimsAndDropsOnce() {
        list.drag(50, 60)
        #expect(list.state.held == 2 && list.links[2]?.isDimmed == true && list.state.picture?.grip == CGPoint(x: 10, y: 10))
        #expect(list.links.values.count { $0.isDimmed == true } == 1)
        list.drag(50, 125)
        #expect(list.state.line?.midY == 120 && list.moves.isEmpty)
        list.drop(155)
        #expect(list.moves == [LazyReorderMove(item: 2, group: "a", before: 5)])
        #expect(list.isClean)
    }

    @Test(arguments: [45.0, 75, 25, 85]) func itsOwnPlaceIsNoMove(y: CGFloat) {
        list.drag(50, 60)
        list.drop(y)
        #expect(list.moves.isEmpty && list.isClean)
    }

    @Test func outsideThereIsNoLineAndNoMove() {
        list.drag(50, 180)
        #expect(list.state.line != nil)
        list.drag(50, 350)
        #expect(list.state.line == nil && list.state.held == 2)
        list.drop(20, x: -5)
        #expect(list.moves.isEmpty && list.isClean)
        // The next drag works.
        list.drag(10, 100)
        list.drop(190)
        #expect(list.moves.count == 1)
    }

    @Test func aPressBesideTheRowsHoldsNothing() {
        list.drag(250, 100)
        #expect(list.isClean)
        // Nor does it take a row that comes under it later.
        list.build(5, height: 140)
        list.drag(250, 90)
        #expect(list.isClean)
        list.drop(20)
        #expect(list.moves.isEmpty)
    }

    @Test func aDragThatEndsWithNoReleaseLeavesNothing() {
        list.drag(50, 130)
        let press = list.state.press
        list.state.ended(press: press)
        #expect(list.isClean && list.moves.isEmpty)
        // The end of the last one, told late, does not end the next.
        list.drag(10, 100)
        list.state.ended(press: press)
        #expect(list.state.held == 1)
        list.drop(190)
        #expect(list.moves.count == 1)
    }

    @Test func aDeletedItemIsLetGo() {
        list.drag(50, 130)
        list.order.removeAll { $0 == 2 }
        list.takeDown(2)
        #expect(list.isClean)
        list.drag(50, 150)
        #expect(list.isClean, "the rest of the drag holds nothing")
        list.drop(150)
        #expect(list.moves.isEmpty)
    }

    /// Its row is out of sight, so nothing said that it was deleted.
    @Test func anItemDeletedOutOfSightIsNotMoved() {
        list.drag(50, 130)
        list.takeDown(2)
        #expect(list.state.held == 2)
        list.order.removeAll { $0 == 2 }
        list.drop(130)
        #expect(list.moves.isEmpty && list.isClean)
    }

    @Test func aRowBuiltAgainWhileHeldIsDimmedAndCleared() {
        list.drag(50, 130)
        let first = list.links[2]
        list.takeDown(2)
        list.links[2] = nil
        list.build(2)
        #expect(list.links[2]?.isDimmed == true && list.links[2] !== first)
        list.drop(190)
        #expect(list.isClean && first?.isDimmed == false && list.moves.count == 1)
    }

    /// An item that goes to another group: the new row may come before the old one is gone.
    @Test func theNewRowOfAnItemStays() {
        let new = RowLink<Int, String>(), row = RowFrame(id: 2, group: "b", frame: CGRect(x: 0, y: 220, width: 100, height: 40), visible: nil)
        list.state.appeared(2, new)
        list.state.placed(row, new)
        list.takeDown(2)
        #expect(list.state.links[2] === new && list.state.links[2]?.row == row)
    }

    /// The pointer stands still, the rows do not.
    @Test func theLineFollowsAHeightThatChanges() {
        list.drag(10, 125)
        #expect(list.state.line?.midY == 120)
        // The third row grows from 80-120 to 80-160: the pointer is over its lower half now.
        list.build(3, height: 80)
        list.move(4, to: 160)
        list.move(5, to: 200)
        #expect(list.state.line?.midY == 160)
        list.drop(125)
        #expect(list.moves.first?.before == 4)
    }

    /// A row that scrolls in under a pointer that stands still says where it is before it has appeared.
    @Test func aRowThatIsPlacedBeforeItAppearsCounts() {
        list.takeDown(4)
        list.drag(10, 125)
        #expect(list.state.line?.midY == 140)
        // The pointer is over its lower half: the line is between it and the row at 160.
        let link = RowLink<Int, String>()
        list.state.placed(RowFrame(id: 4, group: "a", frame: CGRect(x: 0, y: 122, width: 100, height: 4), visible: list.state.bounds), link)
        list.state.appeared(4, link)
        #expect(list.state.line?.midY == 143)
        list.drop(300, x: -5)
    }

    @Test func theOrderAtTheReleaseCounts() {
        list.drag(50, 170)
        list.order = [1, 2, 3, 4, 9, 5]
        list.drop(155)
        #expect(list.moves.first?.before == 9)
    }

    @Test func theAppsOwnPictureGetsTheItem() {
        list.state.drag(from: CGPoint(x: 10, y: 50), to: CGPoint(x: 10, y: 60), takesPicture: false)
        #expect((list.state.picture?.item as? List.Thing)?.id == 2)
    }

    @Test func aListOfOneItemHasNowhereToGo() {
        for id in [2, 3, 4, 5] { list.takeDown(id) }
        list.order = [1]
        list.drag(10, 200)
        list.drop(200)
        #expect(list.moves.isEmpty && list.isClean)
    }
}
