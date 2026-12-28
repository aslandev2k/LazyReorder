import AppKit
import Testing
@testable import LazyReorderDemo

struct ScrollCostsTests {
    @Test func aTurnCountsForTheStepItWasMadeIn() {
        // Each step is made inside a turn that began before it. The second one has a turn more.
        let turns = [Turn(start: 0.9, end: 1.2, workSeconds: 0.002), Turn(start: 1.9, end: 2.3, workSeconds: 0.005), Turn(start: 2.5, end: 2.6, workSeconds: 0.007), Turn(start: 2.9, end: 3.1, workSeconds: 0.001), Turn(start: 4.5, end: 4.6, workSeconds: 1)]
        #expect(ScrollCosts.workMs(of: [1, 2, 3], turns: turns, until: 4) == [2, 7, 1])
        #expect(ScrollCosts.workMs(of: [], turns: turns, until: 4).isEmpty)
    }

    /// The turn of the second step ends in the time of the third.
    @Test func aStepWithoutATurnIsLeftOutNotCountedAsNothing() {
        let turns = [Turn(start: 0.9, end: 1.2, workSeconds: 0.002), Turn(start: 1.9, end: 3.3, workSeconds: 0.009)]
        #expect(ScrollCosts.workMs(of: [1, 2, 3], turns: turns, until: 4) == [2, 9])
        #expect(ScrollCosts.workMs(of: [1, 2], turns: [], until: 4).isEmpty)
    }

    @Test func aScrollThatWasNotSeenOrBuiltNothingSaysSo() {
        func frames(_ measured: Int, evaluated: Int = 100) -> ScrollCosts.ScrollTotals { .init(workMs:  Array(repeating: 1, count: measured), steps: 100, points: 4_000, evaluated: evaluated) }
        #expect(frames(90).problem == nil && frames(89).problem == "only 89 of 100 frames were measured")
        #expect(frames(100).passed == 100 && frames(100, evaluated: 90).problem == nil)
        #expect(frames(100, evaluated: 89).problem == "only 89 rows were evaluated while 100 came into view")
        #expect(ScrollCosts.ScrollTotals().problem != nil)
        var all = frames(95)
        all += frames(100, evaluated: 110)
        #expect(all.workMs.count == 195 && all.steps == 200 && all.points == 8_000 && all.evaluated == 210)
    }

    @Test func movesThatWentElsewhereAreNotCompared() {
        func problem(_ rowsMovedWithoutLibrary: [Int]) -> String? { ScrollCosts.Drops(rowsMoved: [9_780, 9_820], rowsMovedWithoutLibrary: rowsMovedWithoutLibrary).problem }
        #expect(problem([9_764, 9_800, 9_836]) == nil && problem([]) != nil && ScrollCosts.Drops(rowsMovedWithoutLibrary: [4]).problem != nil)
        #expect(problem([9_800, 9_763]) == "a move without the library went 9763 rows, and with it 9780 to 9820" && problem([9_837]) != nil)
    }

    @Test func theTextTellsTheKindsApart() {
        var costs = ScrollCosts()
        costs.scrolls[.held] = .init(workMs: [1, 2, 3], steps: 4, late: 1, points: 160, evaluated: 5)
        costs.scrolls[.edge] = .init(workMs: [2], steps: 2, points: 60, evaluated: 2)
        costs.drops[.near] = .init(wholeTurnWorkMs: [5], workWithoutLibraryMs: [4], rowsMoved: [4])
        // Of two in the middle the lower one is taken off, and that one is shown.
        costs.drops[.afterJump] = .init(wholeTurnWorkMs: [7, 8], workWithoutLibraryMs: [4, 5], rowsMoved: [9_700, 9_760])
        costs.drops[.afterScrollingThrough] = .init(wholeTurnWorkMs: [9, 9], workWithoutLibraryMs: [4, 4], rowsMoved: [9_750, -9_751])
        let lines = costs.text("a debug build").split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
        #expect(lines.first == "a debug build" && lines.contains("with the library: not measured"))
        #expect(lines.contains("with the library, an item held 2 3 late 1 of 4, 40 points a frame, 3 frames measured, 5 rows evaluated for 4 that came into view"))
        #expect(lines.contains { $0.hasPrefix("held at the edge, the library scrolls 2 2 late 0 of 2, 30 points a frame") })
        #expect(lines.contains("A drop near, 4 to 4 rows away middle worst drops") && lines.contains("A drop after a jump, 9700 to 9760 rows away middle worst drops"))
        #expect(lines.contains("A drop after scrolling through the rows, 9750 to 9751 rows away middle worst drops"))
        #expect(lines.contains("the same moves without the library 4 5 2") && lines.contains("the library's part 1 1 1") && lines.contains("the library's part 4 4 2"))
        #expect(lines.last?.hasPrefix("Nothing is judged here") == true)
    }

    /// The lines are read by the script that knows the accepted levels, so they are as those of a run with `--measure`.
    @Test func aRunWithReadersSaysWhatItMissedAsAMeasuringRunDoes() {
        var costs = ReaderCosts()
        costs.withoutLibraryMs = [2, 2, 3]
        for hasOwnPicture in [false, true] {
            costs.edge[.init(hasOwnPicture: hasOwnPicture, hasReactions: true)] = .init(workMs: hasOwnPicture ? [1, 1, 2] : [5, 5, 9], steps: 3)
            costs.drops[.init(hasOwnPicture: hasOwnPicture, hasReactions: true)] = hasOwnPicture ? [.init(workMs: 11, late: 2)] : [.init(workMs: 4, late: 0)]
        }
        // Without the reactions nothing is judged.
        costs.edge[.init(hasOwnPicture: false, hasReactions: false)] = .init(workMs: [20], steps: 1)
        let shortfalls = costs.shortfalls([])
        #expect(shortfalls == [
            "Most work in one turn, held (ms): 5 / 9, limit 4 / 8 with the library's picture, MISSED",
            "The library's part, the rest of it (ms): 9 / 9, limit 4 / 8 with a view of preview:, MISSED",
            "Late frames of the main thread, 0.5 s after: 2 / 2, limit 0 / 1 with a view of preview:, MISSED",
        ])
        #expect(DropSummary.text(forReaders: shortfalls) == "NOT MET, or not proven:\n" + shortfalls.map { "    \($0)" }.joined(separator: "\n"))
        #expect(DropSummary.exitCode(for: shortfalls) == 2)
        #expect(costs.shortfalls(["a debug build"]) == ["The limits are not judged: a debug build"])
    }
}

extension MainThreadTests {
    @Suite(.serialized) struct ScrollRunTests {
        /// The run itself in a window beside every screen, over fewer rows: it ends with a failure when an item was not
        /// held, not dropped as far away as it should be, or when rows were not built on the way.
        @Test func aRunMeasuresEveryKind() async throws {
            let run = try ScrollRun(drops: 2, frames: 24, farAway: 40_000, isOffScreen: true)
            defer { print(run.costs.text(run.conditions)) }
            try await run.run()
            for scrollKind in [ScrollCosts.Scroll.withoutLibrary, .library, .held] {
                let one = try #require(run.costs.scrolls[scrollKind])
                #expect(one.steps == 48 && one.points == 1_920 && one.problem == nil, "\(scrollKind): \(one)")
            }
            #expect(run.costs.scrolls[.edge] == nil)
            for (kind, count) in [(ScrollCosts.Drop.near, 2), (.afterJump, 2), (.afterScrollingThrough, 1)] {
                let one = try #require(run.costs.drops[kind])
                #expect(one.wholeTurnWorkMs.count == count && one.workWithoutLibraryMs.count == count && one.rowsMovedWithoutLibrary.count == count && one.problem == nil && (one.wholeTurnWorkMs + one.workWithoutLibraryMs).allSatisfy { $0 > 0 }, "\(kind): \(one)")
            }
        }

        /// Off screen, where no list scrolls by itself at its edge, the list is scrolled with the item held.
        @Test func aRunWithReadersMeasuresWithoutAndWithThem() async throws {
            let run = try ScrollRun(drops: 0, frames: 24, isOffScreen: true)
            defer { print(run.readerCosts.text(run.conditions)) }
            try await run.runAtEdgeWithReaders()
            #expect(run.readerCosts.edge.count == 4 && run.readerCosts.edge.values.allSatisfy { $0.steps == 48 && $0.problem == nil }, "\(run.readerCosts)")
            for (kind, one) in run.readerCosts.edge { #expect(kind.hasReactions ? one.told > 0 : one.told == 0, "\(kind): \(one.told)") }
            #expect(run.readerCosts.drops.values.allSatisfy { $0.count == 4 && $0.allSatisfy { $0.workMs > 0 } } && run.readerCosts.withoutLibraryMs.count == 16, "\(run.readerCosts)")
        }

        @Test func aRunWithASlowReaderLandsAtTheLineAndTellsNothingLate() async throws {
            let run = try ScrollRun(drops: 0, isOffScreen: true)
            let slow = try await run.runWithSlowReader(drops: 4)
            print(slow.text(run.conditions))
            #expect(slow.isRight && slow.drops == 4 && slow.stoodStillMs.allSatisfy { $0 >= 30 }, "\(slow)")
        }
    }

}
