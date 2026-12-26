import Foundation
import Testing
@testable import LazyReorderDemo

private func content(_ marked: [ClosedRange<Int>], _ look: UInt64 = 0) -> PictureContent {
    PictureContent(marked: marked.map { PixelRange(top: $0.lowerBound, bottom: $0.upperBound) }, fingerprint: look)
}

private func frame(_ at: Double, _ marked: [ClosedRange<Int>], _ look: UInt64 = 0) -> ScreenFrame {
    ScreenFrame(at: at, content: content(marked, look))
}

struct MarkedPixelsTests {
    /// A gray picture of 32 by 6 pixels with some rows in the mark's color.
    private func read(rows: Set<Int>, columns: Int = 32, tint: UInt8 = 255, extra: Int = 0) -> PictureContent {
        let width = 32, height = 6, bytesPerRow = width * 4 + extra
        var pixels = [UInt8](repeating: 90, count: bytesPerRow * height)
        for y in rows { for x in 0..<columns {
            let at = y * bytesPerRow + x * 4
            pixels[at] = tint; pixels[at + 1] = 0; pixels[at + 2] = tint
        } }
        return pixels.withUnsafeBytes { MarkedPixels.read($0, width: width, height: height, bytesPerRow: bytesPerRow) }
    }

    @Test func findsTheItemOnceTwiceOrNotAtAll() {
        #expect(read(rows: [1, 2, 3]).marked == content([1...3]).marked)
        #expect(read(rows: [0, 1, 4, 5]).marked == content([0...1, 4...5]).marked)
        #expect(read(rows: []).marked.isEmpty)
    }

    @Test func seesAPaleDragPictureButNotAFewPixels() {
        #expect(read(rows: [2], tint: 110).marked.count == 1)
        #expect(read(rows: [2], tint: 50).marked.isEmpty)
        #expect(read(rows: [2], columns: 8).marked.isEmpty)
    }

    @Test func fingerprintTellsPicturesApartAndIgnoresPadding() {
        #expect(read(rows: [1]).fingerprint == read(rows: [1]).fingerprint)
        #expect(read(rows: [1]).fingerprint != read(rows: [2]).fingerprint)
        #expect(read(rows: [1], columns: 1).fingerprint != read(rows: []).fingerprint)
        #expect(read(rows: [1], extra: 64) == read(rows: [1]))
    }

    @Test func findsThePartThatChanges() {
        let one = [UInt8](repeating: 9, count: 32 * 4 * 8)
        var two = one
        two[3 * 32 * 4 + 5 * 4] = 1
        two[6 * 32 * 4 + 20 * 4 + 2] = 1
        func box(_ other: [UInt8]) -> CGRect? {
            one.withUnsafeBytes { a in other.withUnsafeBytes { MarkedPixels.difference(a, $0, width: 32, height: 8, bytesPerRow: 32 * 4) } }
        }
        #expect(box(one) == nil && box(two) == CGRect(x: 5, y: 3, width: 16, height: 4))
    }

    /// The part under a ripple may change, the part beside it tells whether an item moves.
    @Test func theColumnsBesideARippleAreToldApart() {
        func read(_ x: Int, ripple: Int) -> PictureContent {
            var pixels = [UInt8](repeating: 90, count: 32 * 4 * 4)
            pixels[2 * 32 * 4 + x * 4] = 200
            return pixels.withUnsafeBytes { MarkedPixels.read($0, width: 32, height: 4, bytesPerRow: 32 * 4, ripple: ripple) }
        }
        #expect(read(3, ripple: 16).beside == read(15, ripple: 16).beside && read(3, ripple: 16).fingerprint != read(15, ripple: 16).fingerprint)
        #expect(read(3, ripple: 16).beside != read(16, ripple: 16).beside && read(16, ripple: 16).beside != read(31, ripple: 16).beside)
        #expect(read(3, ripple: 0).beside == read(3, ripple: 0).fingerprint)
        #expect(read(3, ripple: 99).beside == read(20, ripple: 99).beside)
    }

    @Test(arguments: 0..<24) func noOtherRowLooksMarked(hue: Int) {
        // The rows' color over black and over white, as DemoRow mixes it.
        let color = Self.rgb(hue: Double(hue) / 24, saturation: 0.5, brightness: 0.5)
        for ground in [0.0, 1.0] {
            let mixed = color.map { UInt8((($0 * 0.35 + ground * 0.65) * 255).rounded()) }
            #expect(!MarkedPixels.isMarked(red: mixed[0], green: mixed[1], blue: mixed[2]))
        }
    }

    private static func rgb(hue: Double, saturation: Double, brightness: Double) -> [Double] {
        [5.0, 3.0, 1.0].map { n in
            let k = (n + hue * 6).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
        }
    }
}

struct DropFramesTests {
    private let old = [PixelRange(top: 200, bottom: 239)]
    private let place = PixelRange(top: 80, bottom: 119)

    private func shown(_ frames: [ScreenFrame], release: Double = 0, place: PixelRange? = PixelRange(top: 80, bottom: 119)) -> DropFrames {
        DropFrames(frames: frames, release: release, old: old, place: place)
    }

    /// What the first trial saw: the picture stands at the pointer for 0.32 s, then the row is in its place.
    @Test func seesTheWaitOfTheSystemsDrop() {
        let shown = shown([
            frame(9.9, [97...136], 1), frame(10.014, [97...136], 2), frame(10.314, [97...136], 2), frame(10.322, [80...119], 3), frame(10.447, [80...119], 3),
        ], release: 10)
        #expect(shown.notes.map(\.place) == [.between, .between, .landed, .landed])
        #expect(abs(shown.itemStill - 322) < 0.001 && abs(shown.allStill - 322) < 0.001)
        #expect(shown.notes[0].top == 97 && shown.isInPlace == true)
    }

    @Test func tellsOldMissingAndTwice() {
        let shown = shown([
            frame(0.01, [200...239]), frame(0.02, []), frame(0.03, [80...119, 200...239]), frame(0.04, [80...136]), frame(0.05, [80...119]),
        ])
        #expect(shown.notes.map(\.place) == [.old, .missing, .twice, .twice, .landed])
        #expect(shown.count(.twice) == 2)
    }

    @Test func aPictureThatIsRightAtTheReleaseNeedsNoTime() {
        let alreadyThere = shown([frame(-0.1, [80...119], 5)])
        #expect(alreadyThere.itemStill == 0 && alreadyThere.allStill == 0 && alreadyThere.notes.isEmpty && alreadyThere.isInPlace == true)
        // The item is there, the others still make room.
        let othersMove = shown([frame(-0.1, [80...119], 5), frame(0.05, [80...119], 6), frame(0.1, [80...119], 7)])
        #expect(othersMove.itemStill == 0 && abs(othersMove.allStill - 100) < 0.001)
    }

    @Test func aRippleIsNotAnItemThatMoves() {
        func rippling(_ at: Double, _ look: UInt64, beside: UInt64) -> ScreenFrame {
            ScreenFrame(at: at, content: PictureContent(marked: [place], fingerprint: look, beside: beside))
        }
        let shown = shown([rippling(-0.1, 1, beside: 1), rippling(0.01, 2, beside: 2), rippling(0.3, 3, beside: 2), rippling(0.65, 4, beside: 2)])
        #expect(abs(shown.allStill - 10) < 0.001 && abs(shown.rippleOver - 650) < 0.001)
    }

    /// A wait longer than the 0.5 s that are looked at frame by frame must not look like no wait.
    @Test func aDropThatLandsAfterHalfASecondIsNotCalledStill() {
        let shown = shown([frame(-0.1, [97...136], 1), frame(0.1, [97...136], 1), frame(0.6, [80...119], 2)])
        #expect(shown.notes.map(\.place) == [.between])
        #expect(abs(shown.itemStill - 600) < 0.001 && abs(shown.allStill - 600) < 0.001)
    }

    @Test func anItemThatJumpsBackIsInItsOldPlace() {
        let frames = [frame(-0.1, [97...136], 1), frame(0.1, [200...239], 2)]
        #expect(shown(frames).count(.old) == 1 && shown(frames).isInPlace == false)
        #expect(shown(frames, place: nil).count(.old) == 1 && shown(frames, place: nil).isInPlace == nil)
        // Dropped on its own place it belongs there.
        #expect(shown(frames, place: old[0]).count(.landed) == 1)
    }

    @Test func thePlaceOfAnotherItemIsNotGuessed() {
        let shown = DropFrames(frames: [frame(0.1, [80...119], 1)], release: 0, old: [], place: nil)
        #expect(shown.notes == [FrameNote(ms: 100, place: nil, top: nil)])
    }

    /// The first frames after a release were made before the app heard of it.
    @Test func whatIsStillShownAsHeldIsNotTwiceUntilSomethingElseIsSeen() {
        let held = [200...239, 97...136]
        let shown = shown([frame(-0.01, held, 1), frame(0.01, held, 1), frame(0.02, held, 2), frame(0.03, [80...119], 3), frame(0.04, held, 1), frame(0.05, [80...119], 3)])
        #expect(shown.notes.map(\.place) == [.held, .held, .landed, .twice, .landed])
        // Another picture of it twice is a mistake at once.
        let moved = self.shown([frame(-0.01, held, 1), frame(0.01, [200...239, 90...129], 2), frame(0.02, held, 1), frame(0.03, [80...119], 3)])
        #expect(moved.notes.map(\.place) == [.twice, .twice, .landed])
    }

    @Test func countsTheFramesNobodyLookedAt() {
        func unseen(_ looks: [Double]) -> Int { DropFrames.unseen(looks: looks, from: 0, to: 10, period: 1) }
        #expect(unseen([-1] + (0...11).map(Double.init)) == 0)
        #expect(unseen([-0.4, 0.6, 1.6, 2.6, 4.6, 5.6, 6.6, 7.6, 8.6, 9.6, 10.6]) == 1)
        #expect(unseen([0, 1, 2, 3, 4, 5, 6]) == 3)
        #expect(unseen([]) == 9)
    }
}

struct MainThreadRulesTests {
    @Test func aTurnCountsWhenItRunsIntoTheTime() {
        let turns = [Turn(start: 0, end: 1, work: 0.009), Turn(start: 1.9, end: 2.1, work: 0.005), Turn(start: 2.2, end: 2.3, work: 0.001), Turn(start: 3, end: 4, work: 0.1)]
        #expect(Turn.mostWork(in: turns, from: 2, to: 2.5) == 0.005)
        #expect(Turn.mostWork(in: turns, from: 5, to: 6) == 0)
    }

    /// Frames of length 1. Every tick is served in a short turn, but for those served in `long`.
    private func stops(_ frames: [Double], long: [ClosedRange<Double>] = [], from: Double = 0, to: Double = 10, until: Double = 12) -> [ClosedRange<Double>] {
        var turns = long.map { Turn(start: $0.lowerBound, end: $0.upperBound, work: 0) }
        let ticks = frames.map { frame in
            let blocked = long.first { $0.contains(frame + 0.05) }
            if blocked == nil { turns.append(Turn(start: frame + 0.05, end: frame + 0.1, work: 0)) }
            return Tick(frame: frame, served: blocked?.upperBound ?? frame + 0.05)
        }
        return MainThreadStops.find(turns: turns, ticks: ticks, from: from, to: to, until: until, period: 1)
    }

    private let everyFrame = (-1...12).map(Double.init)

    @Test func aCalmMainThreadIsNeverLate() {
        #expect(stops(everyFrame).isEmpty)
        #expect(stops(everyFrame, long: [3.2...3.9]).isEmpty)
    }

    @Test func aTurnLongerThanAFrameIsLateThoughNoTickIsMissing() {
        #expect(stops(everyFrame, long: [3.2...4.4]).count == 1)
        // Served in time, but its work ends after the frame.
        #expect(stops(everyFrame, long: [3.0...4.02]).count == 1)
    }

    @Test func aMissingTickIsLateOnceHoweverLong() {
        #expect(stops([0, 1, 2, 4, 5, 6, 10, 11, 12]).count == 2)
        #expect(stops([0, 1, 2, 7, 8, 9, 10, 11, 12], long: [2.5...7.01]).count == 1)
    }

    @Test func aStopThatRunsPastTheEndIsSeen() {
        #expect(stops([-1], until: 14).count == 1)
        #expect(stops([-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 13, 14], until: 14).count == 1)
        #expect(stops([], until: 14).count == 1)
        // Before and after the time that counts: not this drop's.
        #expect(stops([-6, -3, -2, -1] + (0...12).map(Double.init) + [20, 21], until: 21).isEmpty)
    }
}

struct DropRecordTests {
    private let release = RunConditions(way: "system", items: 10_010, heights: "same", mouse: "pointer", isRelease: true, framesPerSecond: 120)

    private func record(wanted: Int? = 2, landed: Int = 2, calls: Int = 1, work: Double = 0.003, still: Double = 0.1,
                        old: Bool = true, top: Int = 80, order: [Int] = [1, 2, 5], hole: Bool = false, flaw: String? = nil,
                        ripple: Bool = false, isRippleKnown: Bool = true) -> DropRecord {
        let period = 1.0 / 120, times = (-3...80).map { 10 + Double($0) * period }
        let call = MoveCall(item: 5, group: 0, before: 7, changed: true, at: 10.01, work: 0.0005)
        return DropRecord(number: 1, wanted: wanted, landed: landed, raw: .init(
            pressed: 9, release: 10, framePeriod: period,
            frames: [frame(9.5, [97...136], 1), frame(10 + still, [top...(top + 39)], 2)],
            looks: hole ? times.filter { $0 < 10.2 || $0 > 10.3 } : times, until: times.last! + 0.001,
            old: old ? [PixelRange(top: 200, bottom: 239)] : [], place: PixelRange(top: 80, bottom: 119),
            turns: [Turn(start: 8, end: 8.5, work: 1), Turn(start: 9.2, end: 9.206, work: 0.002), Turn(start: 10.01, end: 10.021, work: work), Turn(start: 10.7, end: 10.8, work: 1)],
            ticks: times.map { Tick(frame: $0, served: $0 + 0.0001) }, calls: Array(repeating: call, count: calls), builtRows: 17, keptRows: 90,
            evaluations: [9.5, 10.01, 10.02], hasRipple: ripple, isRippleKnown: isRippleKnown, order: order, expectedOrder: [1, 2, 5], flaw: flaw
        ))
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
        #expect(record(old: false).values[.itemStill] == nil)
        #expect(Set(values.keys) == Set(Metric.allCases).subtracting([.rippleOver]))
        #expect(record(ripple: true).values[.rippleOver].map { abs($0 - 100) < 0.001 } == true && record(ripple: true).values[.allStill] != nil)
        // By hand it is not known where the ripple is, so nothing is said of the rest.
        #expect(record(ripple: true, isRippleKnown: false).values[.allStill] == nil)
    }

    @Test func fileNamesEveryNumber() throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record())) as? [String: Any]
        let values = try #require(object?["values"] as? [String: Double])
        #expect(Set(values.keys) == Set(Metric.allCases.map(\.rawValue)).subtracting(["rippleOver"]))
        #expect((object?["frames"] as? [Any])?.count == 1 && (object?["calls"] as? [Any])?.count == 1)
        #expect(object?["order"] as? [Int] == [1, 2, 5])
    }

    @Test func aMissSaysWhatWentWrong() {
        #expect(record().outcome == .landed)
        #expect(record(calls: 0).outcome == .noMove)
        #expect(record(landed: 4).outcome == .wrongGap(landed: 4))
        #expect(record(calls: 2).outcome == .movedTimes(2))
        #expect(record(wanted: nil, landed: 4).outcome == .landed)
        #expect(record(order: [2, 1, 5]).outcome == .wrongOrder)
        #expect(record(top: 300).outcome == .notShown)
        #expect(record(landed: 4).line.contains("MISS, landed at 4 | move: 5 before 7 of group 0"))
    }

    private func verdict(_ metric: Metric, _ records: [DropRecord], _ change: (inout RunConditions) -> Void = { _ in }) -> DropSummary.Verdict? {
        var conditions = release
        change(&conditions)
        return DropSummary(records, conditions: conditions).rows.first { $0.metric == metric }?.verdict
    }

    @Test func summaryTakesTheMiddleAndTheWorst() throws {
        let summary = DropSummary([record(work: 0.001), record(work: 0.0095), record(work: 0.003), record(landed: 9, work: 0.002)], conditions: release)
        let row = try #require(summary.rows.first { $0.metric == .dropWork })
        #expect(abs(row.middle - 3) < 0.001 && abs(row.worst - 9.5) < 0.001 && row.verdict == .missed && row.drops == 4)
        #expect(summary.onTarget == 3)
        #expect(summary.text.contains("On target: 3 of 4") && summary.text.contains("limit 4 / 8 MISSED"))
        #expect(DropSummary.middle([1, 2, 3, 4]) == 3 && DropSummary.middle([]) == nil)
    }

    @Test func metNeedsTwentyDropsAndTheRightConditions() {
        let twenty = Array(repeating: record(), count: 20)
        #expect(verdict(.dropWork, twenty) == .met && verdict(.oldPlaceFrames, twenty) == .met)
        #expect(verdict(.dropWork, Array(twenty.dropLast())) == .notProven)
        #expect(verdict(.dropWork, twenty.dropLast() + [record(flaw: "moved by hand")]) == .notProven)
        #expect(verdict(.dropWork, twenty.dropLast() + [record(landed: 4)]) == .notProven)
        #expect(verdict(.dropWork, twenty + [record(landed: 4)]) == .met)
        #expect(verdict(.dropWork, twenty) { $0.isRelease = false } == nil)
        #expect(verdict(.dropWork, twenty) { $0.framesPerSecond = 60 } == nil)
        #expect(verdict(.dropWork, twenty) { $0.items = 10 } == nil)
        #expect(verdict(.dropWork, twenty) { $0.mouse = RunConditions.byHand } == nil)
    }

    /// A picture that stands still in the wrong place for good looks like a drop that took no time.
    @Test func aDropThatIsNeverShownIsNotFast() throws {
        let never = record(still: -0.2, top: 300)
        #expect(never.outcome == .notShown)
        #expect(try #require(never.values[.allStill]) > 600 && #require(never.values[.itemStill]) > 600)
        #expect(verdict(.allStill, Array(repeating: never, count: 20)) == .missed)
    }

    @Test func framesNobodySawProveNothing() {
        let drops = Array(repeating: record(), count: 19) + [record(hole: true)]
        #expect(verdict(.missingFrames, drops) == .notProven && verdict(.allStill, drops) == .met)
        // One more that is fully seen makes twenty of them.
        #expect(verdict(.missingFrames, drops + [record()]) == .met)
    }

    @Test func aDropWithoutAMoveDoesNotFlatterTheFrames() {
        let summary = DropSummary([record(still: 0.3), record(calls: 0, still: 0.01)], conditions: release)
        #expect(summary.rows.first { $0.metric == .allStill }.map { $0.drops == 1 && $0.verdict == .missed } == true)
        #expect(summary.rows.first { $0.metric == .heldWork }?.drops == 2)
        #expect(DropSummary([], conditions: release).rows.isEmpty)
    }

    /// Copied from STANDARDS.md, sections 3 and 4. A limit is raised only with the user's yes.
    @Test func limitsAreThoseOfTheStandards() {
        let limits = Metric.allCases.compactMap { metric in metric.limit.map { "\(metric.rawValue) \($0.middle) \($0.worst)" } }
        #expect(limits == [
            "heldWork 4.0 8.0", "dropWork 4.0 8.0", "lateFrames 0.0 1.0", "allStill 120.0 120.0", "rippleOver 700.0 700.0",
            "oldPlaceFrames 0.0 0.0", "missingFrames 0.0 0.0", "twiceFrames 0.0 0.0",
        ])
    }
}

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
        var lists = DemoLists.sample(heights: heights), ways: Set<Int> = []
        for drop in 1...20 {
            let items = lists.long[0].items, from = try #require(items.firstIndex { $0.id == 5 })
            let to = try #require(DropPlan(heights: items.prefix(60).map(\.height), heading: 36).destination(drop: drop, from: from, within: 70...570))
            ways.insert(to - from)
            let others = items.filter { $0.id != 5 }
            let moved1 = lists.move(5, toGroup: 0, before: others[to].id)
            #expect(moved1)
            #expect(lists.long[0].items[to].id == 5)
        }
        #expect(ways.count >= 3 && ways.contains { $0 > 0 } && ways.contains { $0 < 0 })
    }

    /// With no room made, the row that stands there says where to let go.
    @Test func thePointerIsWellInsideTheRightHalf() {
        // Rows at 10-40, 40-90, 90-110, 110-210, 210-250.
        #expect(plan.pointer(from: 0, to: 3) == 185)
        #expect(plan.pointer(from: 4, to: 1) == 52.5)
    }

    @Test func pathEndsAtTheEndInSmallSteps() {
        let path = DropPlan.path(from: .zero, to: CGPoint(x: 0, y: 10), step: 4)
        #expect(path.count == 3 && path.last == CGPoint(x: 0, y: 10))
        #expect(DropPlan.path(from: .zero, to: .zero, step: 4) == [.zero])
    }
}

struct RunPlaceTests {
    private let area = CGRect(x: 0, y: 50, width: 1000, height: 800)
    private func origin(_ point: CGPoint?) -> CGPoint {
        RunApp.origin(window: CGSize(width: 400, height: 330), content: CGSize(width: 400, height: 300), in: area, holding: point, at: CGPoint(x: 100, y: 200))
    }

    @Test func windowIsPutUnderThePointer() {
        #expect(origin(nil) == CGPoint(x: 300, y: 285))
        // 100 from the left and 200 from the top of the content is 100 from its bottom.
        #expect(origin(CGPoint(x: 500, y: 400)) == CGPoint(x: 400, y: 300))
        #expect(origin(CGPoint(x: 0, y: 849)) == CGPoint(x: 0, y: 520))
    }

    /// Wherever the pointer is, the probe's window fits under it and the pointer is away from where the item goes.
    @Test(arguments: [(5, 60), (995, 60), (5, 840), (995, 840), (500, 450)] as [(CGFloat, CGFloat)])
    func probeStaysAwayFromThePointer(x: CGFloat, y: CGFloat) {
        let screen = CGRect(x: 0, y: 50, width: 1000, height: 1100), pointer = CGPoint(x: x, y: y * 1100 / 800)
        let layout = SendProbe.Layout(pointer: pointer, screen: screen)
        #expect(layout.isTelling(underPointer: layout.pointerRow))
        let anchor = CGPoint(x: layout.isListLeft ? 140 : 420, y: 36 + (CGFloat(layout.pointerRow) + 0.5) * 40)
        let origin = RunApp.origin(window: CGSize(width: 560, height: 512), content: CGSize(width: 560, height: 480), in: screen, holding: pointer, at: anchor)
        let row = Int(((480 - (pointer.y - origin.y) - 36) / 40).rounded(.down))
        #expect(layout.isTelling(underPointer: row), "over row \(row)")
        #expect((pointer.x - origin.x < 280) == layout.isListLeft)
        #expect(!layout.isTelling(underPointer: layout.wanted + 1) && !layout.isTelling(underPointer: nil))
    }

    @Test func probeTellsWhoDecidedThePlace() {
        #expect(ProbeResult.list(landed: 5, wanted: 5, underPointer: 9) == .works)
        #expect(ProbeResult.list(landed: 8, wanted: 5, underPointer: 9) == .pointerDecides)
        #expect(ProbeResult.list(landed: 1, wanted: 5, underPointer: 9) == .elsewhere)
        #expect(ProbeResult.list(landed: nil, wanted: 5, underPointer: 9) == .nothing)
        #expect(ProbeResult.gesture(ended: CGSize(width: 30, height: 199), wanted: CGSize(width: 30, height: 200)) == .works)
        #expect(ProbeResult.gesture(ended: .zero, wanted: CGSize(width: 30, height: 200)) == .elsewhere)
        #expect(ProbeResult.gesture(ended: nil, wanted: .zero) == .nothing)
    }
}

struct OptionsTests {
    @Test func readsWhatIsAsked() throws {
        #expect(try Options.parse([]) == .window)
        #expect(try Options.parse(["--help"]) == .help)
        #expect(try Options.parse(["--probe"]) == .probe)
        #expect(try Options.parse(["--measure", "system"]) == .measure(.init()))
        #expect(try Options.parse(["--measure", "library"]) == .measure(.init(way: .library, mouse: .queue)))
        #expect(try Options.parse(["--measure", "library", "--mouse", "pointer"]) == .measure(.init(way: .library, mouse: .pointer)))
        #expect(try Options.parse(["--measure", "system", "--drops", "4", "--mouse", "queue", "--heights", "mixed", "--file", "a.json"])
            == .measure(.init(way: .system, drops: 4, mouse: .queue, heights: .mixed, file: "a.json")))
    }

    @Test(arguments: [["--drag"], ["--measure"], ["--measure", "none"], ["--measure", "system", "--drops", "0"], ["--measure", "system", "--mouse"], ["--probe", "x"]])
    func refusesTheRest(arguments: [String]) {
        #expect(throws: Options.Wrong.self) { try Options.parse(arguments) }
    }
}
