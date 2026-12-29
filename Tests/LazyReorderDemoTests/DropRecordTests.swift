import Foundation
import Testing
@testable import LazyReorderDemo

struct DropRecordTests {
    private let release = RunConditions(provider: "system", items: 10_010, heights: "same", mouse: "pointer", isReleaseBuild: true, framesPerSecond: 120)

    private let workWithoutLibrary = [Double](repeating: 1, count: 20)

    /// - Parameters:
    ///   - hasUnseenFrames: whether some frames were not seen.
    ///   - repeatsThem: whether it is known that the display went on showing the picture before in those frames.
    ///   - pulseEnd: when a pulse is gone. None: no pulse is seen, though there should be one.
    ///   - heldFor: how long the screen goes on showing the item as held, in its old place and at the pointer.
    private func record(wantedIndex: Int? = 2, landedIndex: Int = 2, moveCount: Int = 1, work: Double = 0.003, stillAfter: Double = 0.1,
                        isMarkedItem: Bool = true, top: Int = 80, order: [Int] = [1, 2, 5], hasUnseenFrames: Bool = false, flaw: String? = nil,
                        repeatsThem: Bool = false, pulse: Bool = false, pulseEnd: Double? = 0.62, heldFor: Double? = nil, flashesOld: Bool = false, isCancel: Bool = false) -> DropRecord {
        let period = 1.0 / 120, times = (-3...80).map { 10 + Double($0) * period }
        let held = heldFor.map { end in times.filter { $0 < 10 + end }.map { frame($0, [200...239, 97...136], 1) } }
        let call = MoveCall(item: 5, group: 0, before: 7, didChangeOrder: true, time: 10.01, workSeconds: 0.0005)
        return DropRecord(number: 1, wantedIndex: wantedIndex, landedIndex: landedIndex, raw: .init(
            pressed: 9, release: 10, framePeriod: period,
            frames: (held ?? [frame(9.5, [97...136], 1)]) + (flashesOld ? [frame(10.01, [200...239], 3)] : []) + [frame(10 + (heldFor ?? stillAfter), [top...(top + 39)], 2)]
                + (pulse ? pulseEnd.map { [frame(10 + $0, [top...(top + 39)], 4)] } ?? [] : []),
            captureTimes: hasUnseenFrames ? times.filter { $0 < 10.2 || $0 > 10.3 } : times,
            repeatedFrameTimes: repeatsThem ? times.filter { $0 >= 10.2 && $0 <= 10.3 } : [], recordingEnd: times.last! + 0.001,
            rangesBeforePress:isMarkedItem ? [PixelRange(top: 200, bottom: 239)] : [], place: PixelRange(top: 80, bottom: 119),
            turns: [Turn(start: 8, end: 8.5, workSeconds: 1), Turn(start: 9.2, end: 9.206, workSeconds: 0.002), Turn(start: 10.01, end: 10.021, workSeconds: work), Turn(start: 10.7, end: 10.8, workSeconds: 1)],
            ticks: times.map { Tick(frameStart: $0, servedAt: $0 + 0.0001) }, moves: Array(repeating: call, count: moveCount), builtRows: 17, keptRows: 90,
            evaluations: [9.5, 10.01, 10.02], hasPulse: pulse, order: order, expectedOrder: [1, 2, 5], flaw: flaw, isCancel: isCancel
        ))
    }

    @Test func aCancelIsRightWithoutAMoveAndItsFramesCount() {
        let cancel = record(moveCount: 0, isCancel: true)
        #expect(cancel.outcome == .landed && cancel.values[.moveAt] == nil)
        #expect(cancel.line.hasPrefix("cancel 1 to 2: landed | move: none"), "\(cancel.line)")
        #expect(record(moveCount: 1, isCancel: true).outcome == .movedTimes(1))
        let summary = DropSummary([cancel], conditions: RunConditions(provider: "library", items: 10_000, heights: "same", mouse: "queue", isReleaseBuild: true, framesPerSecond: 120))
        #expect(summary.onTarget == 1 && summary.rows.contains { $0.metric == .dropWork && $0.drops == 1 })
    }

    @Test func makesTheNumbersOfOneDrop() throws {
        let values = record().values
        func value(_ metric: Metric) throws -> Double { (try #require(values[metric]) * 1000).rounded() / 1000 }
        #expect(try value(.heldWork) == 2 && value(.dropWork) == 3)
        #expect(try value(.lateFrames) == 1 && value(.longestStop) == 11)
        #expect(try value(.itemStill) == 100 && value(.allStill) == 100)
        #expect(try value(.moveAt) == 10 && value(.moveWork) == 0.5)
        #expect(try value(.builtRows) == 17 && value(.evaluatedRows) == 2 && value(.unseenFrames) == 0)
        #expect(record().turns.count == 2)
        #expect(record(isMarkedItem: false).values[.itemStill] == nil)
        #expect(Set(values.keys) == Set(Metric.allCases).subtracting([.pulseOver, .workWithoutLibrary, .libraryWork]))
        // The picture changes for as long as it runs, so nothing is said of the rest.
        let pulsing = record(pulse: true).values
        #expect(pulsing[.pulseOver].map { abs($0 - 620) < 0.001 } == true && pulsing[.allStill] == nil && pulsing[.itemStill].map { abs($0 - 100) < 0.001 } == true)
    }

    /// A fault: the picture stands still at once, and that is no fast pulse.
    @Test func aPulseNobodySawProvesNothing() {
        for still in [0.01, 0.1, 0.65] {
            let none = record(stillAfter: still, pulse: true, pulseEnd: nil)
            #expect(none.values[.pulseOver] == nil && none.values[.allStill] == nil && none.flaw == "no pulse was seen", "\(still)")
        }
        // Something else that changed soon after the item is no pulse either.
        #expect(record(stillAfter: 0.01, pulse: true, pulseEnd: 0.11).flaw == "no pulse was seen")
        #expect(record(stillAfter: 0.01, pulse: true).flaw == nil && record(stillAfter: 0.01).flaw == nil)
        // With no move there is none to see: that is a miss of its own. What was wrong before stays so.
        #expect(record(moveCount: 0, pulse: true, pulseEnd: nil).flaw == nil && record(flaw: "moved by hand", pulse: true, pulseEnd: nil).flaw == "moved by hand")

        let none = Array(repeating: record(stillAfter: 0.01, pulse: true, pulseEnd: nil), count: 20), quiet = Array(repeating: record(), count: 20)
        for metric in Metric.allCases where metric != .allStill {
            #expect(verdict(metric, none) != .met && verdict(metric, none + quiet) != .met, "\(metric)")
        }
        // The others don't stand in for them, and the summary says why nothing is met.
        let summary = DropSummary(none + quiet, conditions: release, workWithoutLibraryMs: workWithoutLibrary)
        #expect(summary.leftOut == 0 && summary.withoutPulse == 20 && summary.rows.first { $0.metric == .libraryWork }.map { $0.drops == 20 && $0.verdict == .notProven } == true)
        #expect(summary.text.contains("No pulse was seen after 20 drops") && summary.text.contains("prove nothing") && verdict(.allStill, none + quiet) == .met)
        #expect(none[0].line.contains("proves nothing: no pulse was seen") && !none[0].line.contains("left out"))
    }

    /// One that holds the main thread for long shows its pulse too late or not at all: that hides none of its mistakes.
    @Test func aDropWithNoPulseSeenStillBreaksEveryLimit() throws {
        let good = Array(repeating: record(pulse: true), count: 20)
        #expect(verdict(.libraryWork, good) == .met && verdict(.oldPlaceFrames, good) == .met && verdict(.pulseOver, good) == .met)
        let slow = record(work: 0.5, stillAfter: 0.6, pulse: true, pulseEnd: 0.7)
        #expect(slow.flaw == "no pulse was seen" && verdict(.libraryWork, good + [slow]) == .missed)
        let row = try #require(DropSummary(good + [slow], conditions: release, workWithoutLibraryMs: workWithoutLibrary).rows.first { $0.metric == .libraryWork })
        #expect(row.drops == 21 && abs(row.worst - 499) < 0.001)
        #expect(verdict(.oldPlaceFrames, good + [record(pulse: true, pulseEnd: nil, flashesOld: true)]) == .missed)
        // Something still changes when the pulse must be over, whatever it is.
        #expect(verdict(.pulseOver, good + [record(stillAfter: 0.65, pulse: true, pulseEnd: 0.72)]) == .missed)
        // One that landed somewhere else is seen in the count, too.
        let astray = DropSummary(good + [record(landedIndex: 4, pulse: true, pulseEnd: nil)], conditions: release)
        #expect(astray.onTarget == 20 && astray.drops == 21)
        // And a few calm ones don't make the middle value look better.
        let heavy = Array(repeating: record(work: 0.0052, pulse: true), count: 20), calm = Array(repeating: record(work: 0.001, pulse: true, pulseEnd: nil), count: 25)
        #expect(verdict(.libraryWork, heavy + calm) == .missed)
    }

    /// With Reduce Motion a drop is like one with the pulse turned off: its numbers are shown, and not judged.
    @Test func withReduceMotionNoPulseIsWaitedFor() {
        let on = DemoLook(), off = DemoLook(hasPulse: false)
        #expect(DragRecorder.hasPulse(provider: .library, look: on, isMotionReduced: false))
        #expect(!DragRecorder.hasPulse(provider: .library, look: on, isMotionReduced: true) && !DragRecorder.hasPulse(provider: .library, look: off, isMotionReduced: false))
        #expect(!DragRecorder.hasPulse(provider: .system, look: on, isMotionReduced: false))
        var reduced = release
        reduced.isMotionReduced = true
        reduced.mouse = RunConditions.byHand
        let rows = DropSummary([record()], conditions: reduced).rows
        #expect(rows.contains { $0.metric == .allStill } && rows.contains { $0.metric == .dropWork } && rows.allSatisfy { $0.verdict == nil })
    }

    @Test func withReduceMotionNothingIsJudged() {
        let good = Array(repeating: record(pulse: true), count: 20)
        #expect(verdict(.libraryWork, good) == .met && verdict(.libraryWork, good) { $0.isMotionReduced = true } == nil)
        var reduced = release
        reduced.isMotionReduced = true
        #expect(reduced.problems.count == 1 && reduced.problems[0].contains("Reduce Motion") && release.problems.isEmpty)
    }

    /// The frames of all drops count, but only those with the pulse prove that none is wrong.
    @Test(arguments: [Metric.oldPlaceFrames, .missingFrames, .twiceFrames]) func dropsWithoutThePulseDoNotProveTheFrames(metric: Metric) {
        func drops(_ count: Int, pulse: Bool, hole: Bool = false) -> [DropRecord] { Array(repeating: record(hasUnseenFrames: hole, pulse: pulse), count: count) }
        #expect(verdict(metric, drops(10, pulse: true) + drops(10, pulse: false)) == .notProven)
        #expect(verdict(metric, drops(17, pulse: true) + drops(3, pulse: true, hole: true) + drops(20, pulse: false)) == .notProven)
        #expect(verdict(metric, drops(20, pulse: true) + drops(3, pulse: true, hole: true) + drops(1, pulse: false, hole: true)) == .met)
        // A run that has none with a pulse, as the system's.
        #expect(verdict(metric, drops(20, pulse: false)) == .met && verdict(metric, drops(19, pulse: false)) == .notProven)
    }

    /// What the display showed in a frame it repeated is known. In one the recorder lost it is not.
    @Test func aRepeatedFrameIsSeenAndALostOneIsNot() {
        let lost = record(hasUnseenFrames: true), repeated = record(hasUnseenFrames: true, repeatsThem: true), whole = record()
        #expect(!lost.sawEveryFrame && lost.values[.unseenFrames] == 13 && lost.values[.repeatedFrames] == 0)
        #expect(repeated.sawEveryFrame && repeated.values[.unseenFrames] == 0 && repeated.values[.repeatedFrames] == 13)
        #expect(lost.line.contains("| not seen: frames at 200, 208.3, ") && !lost.line.contains("repeated"), "\(lost.line)")
        #expect(repeated.line.contains("| repeated by the display: frames at 200, 208.3, ") && !repeated.line.contains("not seen"), "\(repeated.line)")
        #expect(lost.line.contains(" ms and 8 more"), "\(lost.line)")
        #expect(!whole.line.contains("not seen") && !whole.line.contains("repeated"))
    }

    @Test func fileNamesEveryNumber() throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record())) as? [String: Any]
        let values = try #require(object?["values"] as? [String: Double])
        #expect(Set(values.keys) == Set(Metric.allCases.map(\.rawValue)).subtracting(["pulseOver", "plainWork", "libraryWork"]))
        #expect((object?["frames"] as? [Any])?.count == 1 && (object?["calls"] as? [Any])?.count == 1)
        #expect(object?["order"] as? [Int] == [1, 2, 5])
    }

    @Test func theKeysOfTheFileStayAsTheyWere() throws {
        func object(_ value: some Encodable) throws -> [String: Any] {
            try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
        }
        func keys(_ name: String, of drop: [String: Any]) throws -> Set<String> {
            Set(try #require((drop[name] as? [[String: Any]])?.first).keys)
        }
        let drop = try object(record())
        #expect(Set(drop.keys) == ["number", "hasPulse", "isCancel", "wanted", "landed", "outcome", "order", "calls", "frames", "turns", "ticks", "looks", "stops", "values", "unseenFrameTimes", "repeatedFrameTimes"])
        #expect(try Set(object(record(flaw: "moved by hand")).keys) == Set(drop.keys).union(["flaw"]))
        #expect(try keys("calls", of: drop) == ["item", "group", "before", "changed", "at", "work"])
        #expect(try keys("frames", of: drop) == ["ms", "place", "top", "isThird"])
        #expect(try keys("turns", of: drop) == ["ms", "length", "work"])
        #expect(try keys("stops", of: drop) == ["ms", "length", "work"])
        #expect(try Set(object(release).keys) == ["way", "items", "heights", "mouse", "isRelease", "framesPerSecond", "isMotionReduced", "hasBeat", "hasWholeScreen"])
        var decorated = release
        decorated.hasDecoratedPicture = true
        #expect(try Set(object(decorated).keys) == Set(object(release).keys).union(["hasDecoratedPicture"]))
        var across = release
        (across.hasHandles, across.goesToOtherList) = (true, true)
        #expect(try Set(object(across).keys) == Set(object(release).keys).union(["hasHandles", "goesToOtherList"]))
        #expect(across.text == release.text + ", dragged by a handle, each drop to the other list")
        let change = LateChange(from: 1, to: 2, source: .elsewhere, coveringAppNames: [])
        #expect(try Set(object(change).keys) == ["from", "to", "source", "above"])
        let file = MeasureRun.File(summary: DropSummary([], conditions: release, workWithoutLibraryMs: []), movesWithoutLibraryMs: [], libraryRestoreWorkMs: 1, lateChanges: [], drops: [])
        #expect(try Set(object(file).keys) == ["summary", "plainMoves", "backWork", "lateChanges", "drops"])
        #expect(Metric.workWithoutLibrary.rawValue == "plainWork")
    }

    @Test func aMissSaysWhatWentWrong() {
        #expect(record().outcome == .landed)
        #expect(record(moveCount: 0).outcome == .noMove)
        #expect(record(landedIndex: 4).outcome == .wrongGap(landed: 4))
        #expect(record(moveCount: 2).outcome == .movedTimes(2))
        #expect(record(wantedIndex: nil, landedIndex: 4).outcome == .landed)
        #expect(record(order: [2, 1, 5]).outcome == .wrongOrder)
        #expect(record(top: 300).outcome == .notShown)
        #expect(record(landedIndex: 4).line.contains("MISS, landed at 4 | move: 5 before 7 of group 0"))
    }

    private func verdict(_ metric: Metric, _ records: [DropRecord], workWithoutLibrary: [Double]? = nil, _ change: (inout RunConditions) -> Void = { _ in }) -> DropSummary.Verdict? {
        var conditions = release
        change(&conditions)
        return DropSummary(records, conditions: conditions, workWithoutLibraryMs: workWithoutLibrary ?? self.workWithoutLibrary).rows.first { $0.metric == metric }?.verdict
    }

    @Test func summaryTakesTheMiddleAndTheWorst() throws {
        let summary = DropSummary([record(work: 0.001), record(work: 0.0095), record(work: 0.003), record(landedIndex: 9, work: 0.002)], conditions: release, workWithoutLibraryMs: workWithoutLibrary)
        let row = try #require(summary.rows.first { $0.metric == .libraryWork })
        #expect(abs(row.middle - 2) < 0.001 && abs(row.worst - 8.5) < 0.001 && row.verdict == .missed && row.drops == 4)
        #expect(summary.onTarget == 3)
        #expect(summary.text.contains("On target: 3 of 4") && summary.text.contains("limit 4 / 8 MISSED"))
        #expect(DropSummary.middle([1, 2, 3, 4]) == 3 && DropSummary.middle([]) == nil)
    }

    @Test func metNeedsTwentyDropsAndTheRightConditions() {
        let twenty = Array(repeating: record(), count: 20)
        #expect(verdict(.libraryWork, twenty) == .met && verdict(.oldPlaceFrames, twenty) == .met)
        #expect(verdict(.libraryWork, Array(twenty.dropLast())) == .notProven)
        #expect(verdict(.libraryWork, twenty.dropLast() + [record(flaw: "moved by hand")]) == .notProven)
        #expect(verdict(.libraryWork, twenty.dropLast() + [record(landedIndex: 4)]) == .notProven)
        #expect(verdict(.libraryWork, twenty + [record(landedIndex: 4)]) == .met)
        #expect(verdict(.libraryWork, twenty) { $0.isReleaseBuild = false } == nil)
        #expect(verdict(.libraryWork, twenty) { $0.framesPerSecond = 60 } == nil)
        #expect(verdict(.libraryWork, twenty) { $0.items = 10 } == nil)
        #expect(verdict(.libraryWork, twenty) { $0.mouse = RunConditions.byHand } == nil)
    }

    /// Twenty drops with the pulse say how long it takes, twenty without it whether all else stands still.
    @Test func whatMovesBesideAPulseIsToldByTheDropsWithoutIt() throws {
        let pulsing = Array(repeating: record(work: 0.004, pulse: true, pulseEnd: 0.65), count: 20), quiet = Array(repeating: record(), count: 20)
        let summary = DropSummary(pulsing + quiet, conditions: release, workWithoutLibraryMs: workWithoutLibrary)
        func row(_ metric: Metric) throws -> DropSummary.Row { try #require(summary.rows.first { $0.metric == metric }) }
        #expect(try row(.allStill).drops == 20 && abs(row(.allStill).worst - 100) < 0.001 && row(.allStill).verdict == .met)
        #expect(try row(.pulseOver).drops == 20 && abs(row(.pulseOver).worst - 650) < 0.001 && row(.pulseOver).verdict == .met)
        // The work is that of a drop as people have it: without the pulse it would be less.
        #expect(try row(.dropWork).drops == 20 && abs(row(.dropWork).middle - 4) < 0.001)
        #expect(try row(.missingFrames).drops == 40 && row(.missingFrames).verdict == .met)
        #expect(summary.pulsingDrops == 20 && summary.text.contains("from the 20 drops with the pulse turned off") && summary.text.contains("from the 20 with the pulse."))
        #expect(!DropSummary(quiet, conditions: release).text.contains("with the pulse"))
        // One kind never proves what the other one has to.
        #expect(verdict(.allStill, pulsing) == nil && verdict(.pulseOver, quiet) == nil)
        #expect(verdict(.allStill, pulsing + quiet.dropLast()) == .notProven && verdict(.pulseOver, pulsing.dropLast() + quiet) == .notProven)
        #expect(verdict(.libraryWork, pulsing.dropLast() + quiet) == .notProven)
        // A miss of either is seen.
        #expect(verdict(.allStill, pulsing + quiet + [record(stillAfter: 0.13)]) == .missed)
        #expect(verdict(.pulseOver, pulsing + quiet + [record(pulse: true, pulseEnd: 0.71)]) == .missed)
        for hasPulse in [false, true] {
            let old = record(stillAfter: 0.05, pulse: hasPulse, flashesOld: true)
            #expect(old.values[.oldPlaceFrames] == 1 && verdict(.oldPlaceFrames, pulsing + quiet + [old]) == .missed)
        }
    }

    @Test func onlyTheLibrarysDropsAreDoneOnceMoreWithoutAPulse() {
        #expect(MeasureRun.pulseSettings(for: .library) == [true, false] && MeasureRun.pulseSettings(for: .system) == [false])
    }

    /// The turn of a drop is the system's change of the order and the library's work. Only the second has a limit.
    @Test func theLibrarysPartIsJudgedAndTheWholeTurnIsShown() throws {
        // The numbers measured with plain rows: 6.8 ms for the drop, 4.4 ms for the same move without the library.
        let twenty = Array(repeating: record(work: 0.0068), count: 19) + [record(work: 0.0075)]
        let moves = Array(repeating: 4.4, count: 19) + [5.5]
        let summary = DropSummary(twenty, conditions: release, workWithoutLibraryMs: moves)
        func row(_ metric: Metric) throws -> DropSummary.Row { try #require(summary.rows.first { $0.metric == metric }) }
        let whole = try row(.dropWork), own = try row(.workWithoutLibrary), library = try row(.libraryWork)
        #expect(abs(whole.middle - 6.8) < 0.001 && abs(whole.worst - 7.5) < 0.001 && whole.verdict == nil)
        #expect(own.middle == 4.4 && own.worst == 5.5 && own.verdict == nil && own.drops == 20)
        // Also from the worst the middle value is taken off: the worst move would flatter it.
        #expect(abs(library.middle - 2.4) < 0.001 && abs(library.worst - 3.1) < 0.001 && library.verdict == .met)
        // The three stand below each other.
        let lines = summary.text.split(separator: "\n").map(String.init)
        let first = try #require(lines.firstIndex { $0.hasPrefix(Metric.dropWork.title) })
        #expect(!lines[first].contains("limit") && lines[first + 1].hasPrefix(Metric.workWithoutLibrary.title) && !lines[first + 1].contains("limit"))
        #expect(lines[first + 2].hasPrefix(Metric.libraryWork.title) && lines[first + 2].hasSuffix("limit 4 / 8 met"))
        // The held item has no such move to compare with: all of it counts.
        #expect(try row(.heldWork).middle == 2 && row(.heldWork).verdict == .met)
    }

    /// Twenty moves have two values in the middle. Taken off, the higher one would make the library look better.
    @Test func ofTwoMiddleValuesTheLowerOneIsTakenOff() throws {
        let moves = Array(repeating: 4.0, count: 10) + Array(repeating: 4.4, count: 10)
        let twenty = Array(repeating: record(work: 0.0082), count: 20)
        let summary = DropSummary(twenty, conditions: release, workWithoutLibraryMs: moves)
        func row(_ metric: Metric) throws -> DropSummary.Row { try #require(summary.rows.first { $0.metric == metric }) }
        let whole = try row(.dropWork), own = try row(.workWithoutLibrary), library = try row(.libraryWork)
        #expect(abs(library.middle - 4.2) < 0.001 && library.verdict == .missed)
        // The row shows the value that was taken off: the three add up.
        #expect(own.middle == 4 && own.worst == 4.4 && abs(own.middle + library.middle - whole.middle) < 0.001)
        #expect(DropSummary.lowerMiddle([4, 1, 3, 2]) == 2 && DropSummary.lowerMiddle([3, 1, 2]) == 2 && DropSummary.lowerMiddle([]) == nil)
    }

    @Test func theLibrarysPartOverItsLimitIsMissed() {
        #expect(verdict(.libraryWork, Array(repeating: record(work: 0.0052), count: 20)) == .missed)
        let oneSlow = Array(repeating: record(), count: 19) + [record(work: 0.0092)]
        #expect(verdict(.libraryWork, oneSlow) == .missed)
    }

    @Test func theLibrarysPartIsNotJudgedWhenNoMoveRanWithoutIt() {
        let twenty = Array(repeating: record(), count: 20)
        var library = release
        library.provider = "library"
        let without = DropSummary(twenty, conditions: library)
        #expect(!without.rows.contains { $0.metric == .libraryWork || $0.metric == .workWithoutLibrary } && without.rows.contains { $0.metric == .dropWork })
        #expect(without.text.contains("The library's part of the work is not judged"))
        #expect(!DropSummary(twenty, conditions: library, workWithoutLibraryMs: workWithoutLibrary).text.contains("not judged"))
        // A few of them are too few to prove it by, but enough to see a miss.
        #expect(verdict(.libraryWork, twenty, workWithoutLibrary: [1, 1]) == .notProven)
        #expect(verdict(.libraryWork, Array(repeating: record(work: 0.0092), count: 20), workWithoutLibrary: [1, 1]) == .missed)
    }

    @Test func aPartBelowZeroIsShownAsItIs() throws {
        let row = try #require(DropSummary([record(work: 0.003)], conditions: release, workWithoutLibraryMs: [3.5]).rows.first { $0.metric == .libraryWork })
        #expect(abs(row.middle + 0.5) < 0.001 && abs(row.worst + 0.5) < 0.001)
        #expect(DropRecord.short(-0.5) == "-0.5")
    }

    /// What the screen shows until the app has drawn anything is not the item twice, and not nothing either.
    @Test func heldFramesAreCountedOnTheirOwn() throws {
        let two = record(heldFor: 0.02)
        #expect(two.values[.heldFrames] == 3 && two.values[.twiceFrames] == 0 && two.values[.oldPlaceFrames] == 0)
        #expect(verdict(.twiceFrames, Array(repeating: two, count: 20)) == .met)
        #expect(DropSummary([two], conditions: release).rows.first { $0.metric == .heldFrames }.map { $0.middle == 3 && $0.verdict == nil } == true)
        // Held for long it breaks the limit of standing still.
        let long = record(heldFor: 0.3)
        #expect(try #require(long.values[.heldFrames]) > 30 && verdict(.allStill, Array(repeating: long, count: 20)) == .missed)
    }

    @Test func aDropWithAnUnseenFrameGetsAnotherBesideIt() {
        func needsAnother(_ records: [DropRecord]) -> Bool { DropSummary.needsAnother(after: records, wanted: 3, spare: 2) }
        let seen = record(), hole = record(hasUnseenFrames: true), byHand = record(flaw: "moved by hand")
        #expect(needsAnother([]) && needsAnother([seen, seen]) && !needsAnother([seen, seen, seen]))
        #expect(needsAnother([seen, hole, seen]) && !needsAnother([seen, hole, seen, seen]))
        #expect(needsAnother([seen, byHand, seen]) && !needsAnother([seen, byHand, seen, seen]))
        // It ends, whatever happens.
        #expect(needsAnother([hole, hole, hole, hole]) && !needsAnother([hole, hole, hole, hole, hole]))
        // A miss that was seen is not made good by another drop.
        #expect(!needsAnother([seen, seen, record(landedIndex: 4)]))
        // The one with the hole still counts, the one moved by hand does not.
        let summary = DropSummary([seen, hole, byHand], conditions: release)
        #expect(summary.drops == 2 && summary.leftOut == 1 && summary.rows.first { $0.metric == .dropWork }?.drops == 2)
    }

    /// A picture that stands still in the wrong place for good looks like a drop that took no time.
    @Test func aDropThatIsNeverShownIsNotFast() throws {
        let never = record(stillAfter: -0.2, top: 300)
        #expect(never.outcome == .notShown)
        #expect(try #require(never.values[.allStill]) > 600 && #require(never.values[.itemStill]) > 600)
        #expect(verdict(.allStill, Array(repeating: never, count: 20)) == .missed)
    }

    @Test func framesNobodySawProveNothing() {
        let drops = Array(repeating: record(), count: 19) + [record(hasUnseenFrames: true)]
        #expect(verdict(.missingFrames, drops) == .notProven && verdict(.allStill, drops) == .met)
        // One more that is fully seen makes twenty of them.
        #expect(verdict(.missingFrames, drops + [record()]) == .met)
    }

    @Test func aDropWithoutAMoveDoesNotFlatterTheFrames() {
        let summary = DropSummary([record(stillAfter: 0.3), record(moveCount: 0, stillAfter: 0.01)], conditions: release)
        #expect(summary.rows.first { $0.metric == .allStill }.map { $0.drops == 1 && $0.verdict == .missed } == true)
        #expect(summary.rows.first { $0.metric == .heldWork }?.drops == 2)
        #expect(DropSummary([], conditions: release).rows.isEmpty)
    }

    /// Copied from STANDARDS.md, sections 3 and 4. The work after a release counts without SwiftUI's own part. A limit is raised only with the user's yes.
    @Test func limitsAreThoseOfTheStandards() {
        let limits = Metric.allCases.compactMap { metric in metric.limit.map { "\(metric.rawValue) \($0.middle) \($0.worst)" } }
        #expect(limits == [
            "heldWork 4.0 8.0", "libraryWork 4.0 8.0", "lateFrames 0.0 1.0", "allStill 120.0 120.0", "pulseOver 700.0 700.0",
            "oldPlaceFrames 0.0 0.0", "missingFrames 0.0 0.0", "twiceFrames 0.0 0.0",
        ])
    }
}
