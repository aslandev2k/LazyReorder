import Foundation
import Testing
@testable import LazyReorderDemo

struct MainThreadRulesTests {
    @Test func aTurnCountsWhenItRunsIntoTheTime() {
        let turns = [Turn(start: 0, end: 1, workSeconds: 0.009), Turn(start: 1.9, end: 2.1, workSeconds: 0.005), Turn(start: 2.2, end: 2.3, workSeconds: 0.001), Turn(start: 3, end: 4, workSeconds: 0.1)]
        #expect(Turn.mostWorkSeconds(in: turns, from: 2, to: 2.5) == 0.005)
        #expect(Turn.mostWorkSeconds(in: turns, from: 5, to: 6) == 0)
    }

    /// Frames of length 1. Every tick is served in a short turn, but for those served in `long`.
    private func stalls(_ frames: [Double], long: [ClosedRange<Double>] = [], from: Double = 0, to: Double = 10, until: Double = 12) -> [ClosedRange<Double>] {
        var turns = long.map { Turn(start: $0.lowerBound, end: $0.upperBound, workSeconds: 0) }
        let ticks = frames.map { frame in
            let blocked = long.first { $0.contains(frame + 0.05) }
            if blocked == nil { turns.append(Turn(start: frame + 0.05, end: frame + 0.1, workSeconds: 0)) }
            return Tick(frameStart: frame, servedAt: blocked?.upperBound ?? frame + 0.05)
        }
        return MainThreadStalls.find(turns: turns, ticks: ticks, from: from, to: to, until: until, period: 1)
    }

    private let everyFrame = (-1...12).map(Double.init)

    @Test func aCalmMainThreadIsNeverLate() {
        #expect(stalls(everyFrame).isEmpty)
        #expect(stalls(everyFrame, long: [3.2...3.9]).isEmpty)
    }

    @Test func aTurnLongerThanAFrameIsLateThoughNoTickIsMissing() {
        #expect(stalls(everyFrame, long: [3.2...4.4]).count == 1)
        // Served in time, but its work ends after the frame.
        #expect(stalls(everyFrame, long: [3.0...4.02]).count == 1)
    }

    @Test func aMissingTickIsLateOnceHoweverLong() {
        #expect(stalls([0, 1, 2, 4, 5, 6, 10, 11, 12]).count == 2)
        #expect(stalls([0, 1, 2, 7, 8, 9, 10, 11, 12], long: [2.5...7.01]).count == 1)
    }

    @Test func aStopThatRunsPastTheEndIsSeen() {
        #expect(stalls([-1], until: 14).count == 1)
        #expect(stalls([-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 13, 14], until: 14).count == 1)
        #expect(stalls([], until: 14).count == 1)
        // Before and after the time that counts: not this drop's.
        #expect(stalls([-6, -3, -2, -1] + (0...12).map(Double.init) + [20, 21], until: 21).isEmpty)
    }
}
