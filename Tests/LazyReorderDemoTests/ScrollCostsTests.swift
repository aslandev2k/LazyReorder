import AppKit
import Testing
@testable import LazyReorderDemo

struct ScrollCostsTests {
    @Test func aTurnCountsForTheStepItWasMadeIn() {
        // Each step is made inside a turn that began before it. The second one has a turn more.
        let turns = [Turn(start: 0.9, end: 1.2, work: 0.002), Turn(start: 1.9, end: 2.3, work: 0.005), Turn(start: 2.5, end: 2.6, work: 0.007), Turn(start: 2.9, end: 3.1, work: 0.001), Turn(start: 4.5, end: 4.6, work: 1)]
        #expect(ScrollCosts.work(of: [1, 2, 3], turns: turns, until: 4) == [2, 7, 1])
        #expect(ScrollCosts.work(of: [], turns: turns, until: 4).isEmpty)
    }

    /// The turn of the second step ends in the time of the third.
    @Test func aStepWithoutATurnIsLeftOutNotCountedAsNothing() {
        let turns = [Turn(start: 0.9, end: 1.2, work: 0.002), Turn(start: 1.9, end: 3.3, work: 0.009)]
        #expect(ScrollCosts.work(of: [1, 2, 3], turns: turns, until: 4) == [2, 9])
        #expect(ScrollCosts.work(of: [1, 2], turns: [], until: 4).isEmpty)
    }

    @Test func aScrollThatWasNotSeenOrBuiltNothingSaysSo() {
        func frames(_ measured: Int, evaluated: Int = 100) -> ScrollCosts.Frames { .init(work: Array(repeating: 1, count: measured), steps: 100, points: 4_000, evaluated: evaluated) }
        #expect(frames(90).problem == nil && frames(89).problem == "only 89 of 100 frames were measured")
        #expect(frames(100).passed == 100 && frames(100, evaluated: 90).problem == nil)
        #expect(frames(100, evaluated: 89).problem == "only 89 rows were evaluated while 100 came into view")
        #expect(ScrollCosts.Frames().problem != nil)
        var all = frames(95)
        all += frames(100, evaluated: 110)
        #expect(all.work.count == 195 && all.steps == 200 && all.points == 8_000 && all.evaluated == 210)
    }

    @Test func movesThatWentElsewhereAreNotCompared() {
        func problem(_ alone: [Int]) -> String? { ScrollCosts.Drops(rows: [9_780, 9_820], aloneRows: alone).problem }
        #expect(problem([9_764, 9_800, 9_836]) == nil && problem([]) != nil && ScrollCosts.Drops(aloneRows: [4]).problem != nil)
        #expect(problem([9_800, 9_763]) == "a move without the library went 9763 rows, and with it 9780 to 9820" && problem([9_837]) != nil)
    }

    @Test func theTextTellsTheKindsApart() {
        var costs = ScrollCosts()
        costs.scrolls[.held] = .init(work: [1, 2, 3], steps: 4, late: 1, points: 160, evaluated: 5)
        costs.scrolls[.edge] = .init(work: [2], steps: 2, points: 60, evaluated: 2)
        costs.drops[.near] = .init(whole: [5], alone: [4], rows: [4])
        // Of two in the middle the lower one is taken off, and that one is shown.
        costs.drops[.jumped] = .init(whole: [7, 8], alone: [4, 5], rows: [9_700, 9_760])
        costs.drops[.crossed] = .init(whole: [9, 9], alone: [4, 4], rows: [9_750, -9_751])
        let lines = costs.text("a debug build").split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
        #expect(lines.first == "a debug build" && lines.contains("with the library: not measured"))
        #expect(lines.contains("with the library, an item held 2 3 late 1 of 4, 40 points a frame, 3 frames measured, 5 rows evaluated for 4 that came into view"))
        #expect(lines.contains { $0.hasPrefix("held at the edge, the library scrolls 2 2 late 0 of 2, 30 points a frame") })
        #expect(lines.contains("A drop near, 4 to 4 rows away middle worst drops") && lines.contains("A drop after a jump, 9700 to 9760 rows away middle worst drops"))
        #expect(lines.contains("A drop after scrolling through the rows, 9750 to 9751 rows away middle worst drops"))
        #expect(lines.contains("the same moves without the library 4 5 2") && lines.contains("the library's part 1 1 1") && lines.contains("the library's part 4 4 2"))
        #expect(lines.last?.hasPrefix("Nothing is judged here") == true)
    }
}

extension MainThreadTests {
    @Suite struct ScrollRunTests {
        /// The run itself in a window beside every screen, over fewer rows: it ends with a failure when an item was not
        /// held, not dropped as far away as it should be, or when rows were not built on the way.
        @Test func aRunMeasuresEveryKind() async throws {
            let run = try ScrollRun(drops: 2, frames: 24, farAway: 40_000, isOffScreen: true)
            defer { print(run.costs.text(run.conditions)) }
            try await run.run()
            for way in [ScrollCosts.Scroll.alone, .library, .held] {
                let one = try #require(run.costs.scrolls[way])
                #expect(one.steps == 48 && one.points == 1_920 && one.problem == nil, "\(way): \(one)")
            }
            #expect(run.costs.scrolls[.edge] == nil)
            for (kind, count) in [(ScrollCosts.Drop.near, 2), (.jumped, 2), (.crossed, 1)] {
                let one = try #require(run.costs.drops[kind])
                #expect(one.whole.count == count && one.alone.count == count && one.aloneRows.count == count && one.problem == nil && (one.whole + one.alone).allSatisfy { $0 > 0 }, "\(kind): \(one)")
            }
        }
    }
}
