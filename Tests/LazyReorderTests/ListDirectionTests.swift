import CoreGraphics
import Testing
@testable import LazyReorder

@Suite struct ListDirectionTests {
    private let point = CGPoint(x: 3, y: 5), area = CGRect(x: 10, y: 20, width: 30, height: 40)

    @Test(arguments: ListDirection.allCases) func whatIsTurnedIntoListSpaceAndBackIsTheSame(direction: ListDirection) {
        #expect(direction.fromListSpace(direction.toListSpace(point)) == point)
        #expect(direction.fromListSpace(direction.toListSpace(area)) == area)
        #expect(direction.toListSpace(direction.toListSpace(area.size)) == area.size)
        // A point of an area is a point of the turned area.
        let turned = direction.toListSpace(area)
        #expect(turned.contains(direction.toListSpace(CGPoint(x: area.midX, y: area.minY + 1))) && turned.width >= 0 && turned.height >= 0)
    }

    @Test func inADownwardListNothingIsTurned() {
        #expect(ListDirection.downward.toListSpace(point) == point && ListDirection.downward.toListSpace(area) == area && ListDirection.downward.toListSpace(area.size) == area.size)
    }

    @Test func theLeftSideOfAListThatRunsRightwardIsItsUpperEdgeInListSpace() {
        #expect(ListDirection.rightward.toListSpace(point) == CGPoint(x: 5, y: 3))
        #expect(ListDirection.rightward.toListSpace(area) == CGRect(x: 20, y: 10, width: 40, height: 30))
    }

    @Test func aListThatRunsLeftwardGoesOnTowardGreaterValuesInListSpace() {
        #expect(ListDirection.leftward.toListSpace(point) == CGPoint(x: 5, y: -3))
        #expect(ListDirection.leftward.toListSpace(area) == CGRect(x: 20, y: -40, width: 40, height: 30))
        #expect(ListDirection.leftward.toListSpace(CGPoint(x: 2, y: 5)).y > ListDirection.leftward.toListSpace(point).y)
    }
}
