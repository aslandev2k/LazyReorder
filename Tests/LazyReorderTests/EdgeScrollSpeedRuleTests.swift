import CoreGraphics
import Testing
@testable import LazyReorder

/// How far to scroll, with no list: a visible area from 100 to 500, so the areas at its edges are 64 high.
struct EdgeScrollSpeedRuleTests {
    private let visible = CGRect(x: 0, y: 100, width: 300, height: 400)
    private func at(_ y: CGFloat, x: CGFloat = 50) -> CGPoint { CGPoint(x: x, y: y) }

    /// The way of a pointer that stands still.
    private func distance(_ y: CGFloat, seconds: Double, frames: Int = 120, pixel: CGFloat = 0.5) -> CGFloat {
        var rule = EdgeScrollSpeed()
        return (0..<Int((seconds * Double(frames)).rounded())).reduce(0) { total, _ in
            total + rule.step(at: at(y), in: visible, seconds: 1 / Double(frames), pixel: pixel)
        }
    }

    @Test(arguments: [(100, -1), (110, -1), (132, -1), (148, -0.5), (164, 0), (300, 0), (436, 0), (452, 0.5), (468, 1), (499, 1), (500, 0), (99, 0), (900, 0)] as [(CGFloat, CGFloat)])
    func thePullGrowsToTheMiddleOfTheArea(y: CGFloat, pull: CGFloat) {
        #expect(EdgeScrollSpeed.pull(at: at(y), in: visible) == pull)
    }

    @Test func besideTheListThereIsNoPull() {
        #expect(EdgeScrollSpeed.pull(at: at(495, x: -1), in: visible) == 0 && EdgeScrollSpeed.pull(at: at(495, x: 301), in: visible) == 0)
        #expect(EdgeScrollSpeed.pull(at: .zero, in: .zero) == 0)
    }

    /// The measuring run drops 70 points from an edge.
    @Test func seventyPointsFromAnEdgeAreOutsideItsArea() {
        #expect(EdgeScrollSpeed.pull(at: at(70), in: CGRect(x: 0, y: 0, width: 100, height: 640)) == 0)
    }

    @Test(arguments: [0, 1, 40, 100, 128, 255, 256, 640, 4_000] as [CGFloat]) func theAreasNeverMeet(height: CGFloat) {
        let area = EdgeScrollSpeed.edgeZoneHeight(listHeight: height), list = CGRect(x: 0, y: 0, width: 100, height: height)
        #expect(area <= 64 && area <= height / 4)
        #expect(EdgeScrollSpeed.pull(at: at(height / 2), in: list) == 0)
    }

    @Test func itStartsFromNothingAndGetsFasterLater() {
        #expect(EdgeScrollSpeed.speed(after: 0) == 0 && EdgeScrollSpeed.speed(after: 0.2) == 450)
        #expect(EdgeScrollSpeed.speed(after: 0.4) == 900 && EdgeScrollSpeed.speed(after: 2) == 900)
        #expect(EdgeScrollSpeed.speed(after: 4) == 2_250 && EdgeScrollSpeed.speed(after: 6) == 3_600 && EdgeScrollSpeed.speed(after: 60) == 3_600)
        // An item taken near the edge: a tenth of a second is no leap.
        #expect(distance(499, seconds: 0.1) < 12)
        #expect(abs(distance(499, seconds: 0.4) - 180) < 1)
    }

    @Test func upIsAsFarAsDown() {
        #expect(distance(101, seconds: 1) == -distance(499, seconds: 1) && distance(499, seconds: 1) > 700)
        #expect(distance(300, seconds: 1) == 0)
    }

    @Test(arguments: [499, 452, 437] as [CGFloat]) func anyDisplayScrollsAsFast(y: CGFloat) {
        let quick = distance(y, seconds: 3)
        #expect(quick > 0)
        for frames in [60, 100, 240] { #expect(abs(distance(y, seconds: 3, frames: frames) - quick) <= 1, "\(frames) frames a second") }
        // Fractions of a pixel are kept.
        #expect(abs(distance(y, seconds: 3, pixel: 1) - quick) <= 1)
    }

    @Test func aStepIsWholePixels() {
        var rule = EdgeScrollSpeed()
        for _ in 0..<200 {
            let step = rule.step(at: at(440), in: visible, seconds: 1 / 120, pixel: 0.5)
            #expect(step >= 0 && step * 2 == (step * 2).rounded())
        }
    }

    @Test func aLateFrameIsNoLeap() {
        var late = EdgeScrollSpeed(), calm = EdgeScrollSpeed()
        for _ in 0..<60 {
            _ = late.step(at: at(499), in: visible, seconds: 1 / 60, pixel: 0.5)
            _ = calm.step(at: at(499), in: visible, seconds: 1 / 60, pixel: 0.5)
        }
        #expect(late.step(at: at(499), in: visible, seconds: 5, pixel: 0.5) == calm.step(at: at(499), in: visible, seconds: 1 / 60, pixel: 0.5))
        #expect(late.timeAtEdge == calm.timeAtEdge)
        #expect(late.step(at: at(499), in: visible, seconds: -1, pixel: 0.5) == 0)
    }

    /// Away from the edge, or at the other one, it starts again from nothing.
    @Test(arguments: [300, 101, 501] as [CGFloat]) func elsewhereTheTimeStartsAgain(y: CGFloat) {
        var rule = EdgeScrollSpeed()
        for _ in 0..<600 { _ = rule.step(at: at(499), in: visible, seconds: 1 / 120, pixel: 0.5) }
        #expect(rule.timeAtEdge > 4.9)
        #expect(abs(rule.step(at: at(y), in: visible, seconds: 1 / 120, pixel: 0.5)) < 0.5)
        #expect(rule.timeAtEdge < 0.01)
    }
}
