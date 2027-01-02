import Foundation
import Testing
@testable import LazyReorderDemo

struct DropPlanTests {
    private let plan = DropPlan(heights: [30, 50, 20, 100, 40], heading: 10)

    @Test func slotIsWhereTheRowStandsAfterTheMove() {
        #expect(plan.slot(from: 1, to: 1) == 40...90)
        #expect(plan.slot(from: 1, to: 3) == 160...210)
        #expect(plan.slot(from: 4, to: 0) == 10...50)
    }

    @Test func dropsStayInsideTheAreaAndGoFarEnough() {
        #expect(plan.destinations(from: 0, within: 0...250) == [2, 3, 4])
        #expect(plan.destinations(from: 0, within: 0...200) == [2])
        #expect(plan.destination(drop: 1, from: 2, within: 100...110) == nil)
        for drop in 1...20 { #expect(plan.destination(drop: drop, from: 0, within: 0...250).map { [2, 3, 4].contains($0) } == true) }
    }

    /// 20 drops as the run does them: every one has a place to go, and they are not all alike.
    @Test(arguments: DemoHeights.allCases) func aWholeRunHasPlacesToGo(heights: DemoHeights) throws {
        var lists = DemoLists.sample(heights: heights), distances: Set<Int> = []
        for drop in 1...20 {
            let items = lists.firstList[0].items, from = try #require(items.firstIndex { $0.id == 5 })
            let to = try #require(DropPlan(heights: items.prefix(60).map(\.height), heading: 36).destination(drop: drop, from: from, within: 70...570))
            distances.insert(to - from)
            let others = items.filter { $0.id != 5 }
            let didMove = lists.move(5, toGroup: 0, before: others[to].id)
            #expect(didMove)
            #expect(lists.firstList[0].items[to].id == 5)
        }
        #expect(distances.count >= 3 && distances.contains { $0 > 0 } && distances.contains { $0 < 0 })
    }

    /// A run with `--list-axis horizontal` drags to the side: cards of 40 after a heading of 88, in the first list.
    @Test func aRunOfAHorizontalListDragsAlongIt() throws {
        let run = MeasureRun(.init(provider: .library, mouse: .queue, listAxis: .horizontal))
        let model = DemoModel(lists: .sample(heights: .same), provider: .library, markedItem: 5, look: DemoLook(listAxis: .horizontal))
        let first = try run.planDrag(number: 1, model: model)
        #expect(first.start == CGPoint(x: 88 + 5.5 * 40, y: 32) && first.rowBeforeDrag == 288...328)
        for number in 1...20 {
            let drag = try run.planDrag(number: number, model: model)
            #expect(drag.end.y == 32 && (70...690).contains(drag.end.x) && drag.end.x != drag.start.x)
        }
    }

    /// There and back in turns, as a run with `--lists across` does.
    @Test(arguments: DemoHeights.allCases) func aRunBetweenTwoListsHasPlacesToGo(heights: DemoHeights) throws {
        let run = MeasureRun(.init(provider: .library, mouse: .queue, heights: heights, goesToOtherList: true))
        let model = DemoModel(lists: .sample(heights: heights), provider: .library, markedItem: 5), height = heights.height(of: 5)
        for drop in 1...45 {
            let plan = try run.planDragToOtherList(number: drop, model: model), isToSecond = !drop.isMultiple(of: 2)
            #expect(plan.groupID == (isToSecond ? model.secondList[0].id : model.firstList[0].id))
            #expect(isToSecond ? plan.start.x == 40 && plan.end.x == 420 : plan.start.x == 420 && plan.end.x == 40)
            let expected = try #require(plan.expected)
            #expect(CGFloat(expected.height) == height && abs(CGFloat(expected.top) - plan.rowBeforeDrag.lowerBound) >= 2 * height)
            let next = try #require(plan.nextItemID)
            #expect(plan.end.y == CGFloat(expected.top) + heights.height(of: next) / 4)
            model.move(5, toGroup: plan.groupID, before: plan.nextItemID)
            let group = try #require((model.firstList + model.secondList).first { $0.id == plan.groupID })
            #expect(group.items[plan.to].id == 5 && Array(group.items.prefix(DragRecorder.orderLength).map(\.id)) == plan.order)
        }
    }

    /// With no room made, the row that stands there says where to let go.
    @Test func thePointerIsWellInsideTheRightHalf() {
        // Rows at 10-40, 40-90, 90-110, 110-210, 210-250.
        #expect(plan.releaseY(from: 0, to: 3) == 185)
        #expect(plan.releaseY(from: 4, to: 1) == 52.5)
    }

    @Test func pathEndsAtTheEndInSmallSteps() {
        let path = DropPlan.path(from: .zero, to: CGPoint(x: 0, y: 10), step: 4)
        #expect(path.count == 3 && path.last == CGPoint(x: 0, y: 10))
        #expect(DropPlan.path(from: .zero, to: .zero, step: 4) == [.zero])
    }
}
