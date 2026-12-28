import Testing
@testable import LazyReorderDemo

/// What a run with `--measure` ends with. All numbers here are made up.
struct ShortfallsTests {
    private static let release = RunConditions(provider: "library", items: 10_010, heights: "same", mouse: "queue", isReleaseBuild: true, framesPerSecond: 120)
    private static let workWithoutLibrary = [Double](repeating: 1, count: 20)

    /// A drop of the library that meets every limit, if nothing else is said.
    /// - Parameters:
    ///   - work: in the turn of the release, in seconds.
    ///   - stillAfter: when the last frame changes, in seconds.
    ///   - hasHole: whether some frames were not seen.
    ///   - hasPulse: whether one is seen, until 0.55 s after the release.
    private func record(landedIndex: Int = 2, work: Double = 0.003, heldWork: Double = 0.002, stillAfter: Double = 0.008, hasHole: Bool = false, hasPulse: Bool = true, flaw: String? = nil) -> DropRecord {
        let period = 1.0 / 120, times = (-3...80).map { 10 + Double($0) * period }
        func frame(_ at: Double, _ top: Int, _ fingerprint: UInt64) -> ScreenFrame {
            ScreenFrame(time: at, content: FrameContent(marked: [PixelRange(top: top, bottom: top + 39)], fingerprint: fingerprint))
        }
        return DropRecord(number: 1, wantedIndex: 2, landedIndex: landedIndex, raw: .init(
            pressed: 9, release: 10, framePeriod: period, frames: [frame(9.5, 97, 1), frame(10 + stillAfter, 80, 2)] + (hasPulse ? [frame(10.55, 80, 3)] : []),
            captureTimes: hasHole ? times.filter { $0 < 10.2 || $0 > 10.3 } : times, recordingEnd: 10.7, rangesBeforePress:[PixelRange(top: 200, bottom: 239)], place: PixelRange(top: 80, bottom: 119),
            turns: [Turn(start: 9.2, end: 9.206, workSeconds: heldWork), Turn(start: 10.001, end: 10.005, workSeconds: work)],
            ticks: times.map { Tick(frameStart: $0, servedAt: $0 + 0.0001) }, moves: [MoveCall(item: 5, group: 0, before: 7, didChangeOrder: true, time: 10.002, workSeconds: 0.0005)],
            builtRows: 17, keptRows: 90, evaluations: [], hasPulse: hasPulse, order: [1, 2, 5], expectedOrder: [1, 2, 5], flaw: flaw
        ))
    }

    private func shortfalls(
        _ records: [DropRecord], workWithoutLibrary: [Double] = workWithoutLibrary, pictures: SuccessCount? = nil, secondDrags: SuccessCount? = nil,
        _ change: (inout RunConditions) -> Void = { _ in }
    ) -> [String] {
        var conditions = Self.release
        change(&conditions)
        return DropSummary(records, conditions: conditions, workWithoutLibraryMs: workWithoutLibrary).shortfalls(pictures: pictures, secondDrags: secondDrags)
    }

    private var pulsing: [DropRecord] { Array(repeating: record(), count: 20) }
    private var calm: [DropRecord] { Array(repeating: record(hasPulse: false), count: 20) }
    /// What a run of the library does: twenty drops with the pulse, and as many with it turned off.
    private var run: [DropRecord] { pulsing + calm }

    @Test func aRunThatMeetsAllEndsWithNought() {
        let none = shortfalls(run, pictures: SuccessCount(right: 20, all: 20), secondDrags: SuccessCount(right: 5, all: 5))
        #expect(none.isEmpty && DropSummary.exitCode(for: none) == 0 && DropSummary.text(for: none).hasPrefix("Every limit is met\nNot judged by this run"), "\(none)")
    }

    @Test func aLimitThatIsMissedIsNamedWithItsValues() {
        let slow = shortfalls(Array(repeating: record(work: 0.0061), count: 20) + calm)
        #expect(slow == ["The library's part, the rest of it (ms): 5.1 / 5.1, limit 4 / 8, MISSED"] && DropSummary.exitCode(for: slow) == 2)
        #expect(DropSummary.text(for: slow).hasPrefix("NOT MET, or not proven:\n    The library's part"))
        // One of twenty over the worst that is allowed is enough.
        #expect(shortfalls(pulsing.dropLast() + [record(heldWork: 0.0085)] + calm) == ["Most work in one turn, held (ms): 2 / 8.5, limit 4 / 8, MISSED"])
        #expect(shortfalls(run.dropLast() + [record(stillAfter: 0.2, hasPulse: false)]).contains { $0.hasPrefix("Until everything but a pulse stands still (ms): 8 / 200") })
    }

    @Test func whatIsNotProvenIsNotMet() {
        let few = shortfalls(pulsing.dropLast() + calm.dropLast())
        #expect(few.count == Metric.allCases.count { $0.limit != nil } && few.allSatisfy { $0.hasSuffix("not proven") } && DropSummary.exitCode(for: few) == 2)
        // Frames nobody saw: only what needs every frame.
        let holes = shortfalls(Array(repeating: record(hasHole: true), count: 20) + calm)
        #expect(holes.count == 3 && holes.allSatisfy { $0.hasPrefix("Frames with") && $0.hasSuffix("not proven") }, "\(holes)")
        #expect(shortfalls(pulsing.dropLast() + [record(flaw: "moved by hand")] + calm.dropLast()).count == few.count)
    }

    @Test func whatIsNotMeasuredIsNotMet() {
        let noneWithoutLibrary = shortfalls(run, workWithoutLibrary: [])
        #expect(noneWithoutLibrary == ["The library's part, the rest of it (ms): not measured"] && DropSummary.exitCode(for: noneWithoutLibrary) == 2)
        #expect(shortfalls(calm) == ["Until the pulse is over (ms): not measured"])
        #expect(shortfalls(pulsing) == ["Until everything but a pulse stands still (ms): not measured"])
        let nothing = shortfalls([], workWithoutLibrary: [])
        #expect(nothing.count == Metric.allCases.count { $0.limit != nil } && nothing.allSatisfy { $0.hasSuffix("not measured") } && DropSummary.exitCode(for: nothing) == 2)
    }

    /// STANDARDS.md, section 4: "These are measured with plain rows."
    @Test func mixedHeightsProveNoLimit() {
        let mixed = shortfalls(run) { $0.heights = "mixed" }
        #expect(mixed == ["The limits are not judged: the limits are for plain rows"] && DropSummary.exitCode(for: mixed) == 2)
        #expect(shortfalls(run + [record(landedIndex: 4)]) { $0.heights = "mixed" }.first == "On target: 40 of 41")
    }

    /// It has no pulse and no part of the library's, so not all of the limits could be met.
    @Test func theSystemsDragProvesNoLimit() {
        let system = shortfalls(calm, workWithoutLibrary: []) { $0.provider = "system" }
        #expect(system == ["The limits are not judged: the system's drag is only compared"] && DropSummary.exitCode(for: system) == 2)
        #expect(DropSummary.exitCode(for: shortfalls([], workWithoutLibrary: []) { $0.provider = "system" }) == 2)
    }

    /// The number of frames before the new order has no limit: the run says so, and what proves 3.1 instead.
    @Test func theLastLinesSayWhatIsNotJudged() {
        #expect(Metric.heldFrames.limit == nil)
        for shortfalls in [[], ["On target: 1 of 2"]] {
            let text = DropSummary.text(for: shortfalls)
            #expect(text.hasSuffix(DropSummary.notJudged) && text.contains("3.1") && text.contains("\"\(Metric.heldFrames.title)\" has no limit"))
        }
    }

    @Test func aRunThatCanNotJudgeSaysWhy() {
        let debug = shortfalls(run) { $0.isReleaseBuild = false; $0.framesPerSecond = 60 }
        #expect(debug == ["The limits are not judged: a debug build, a display of 60 frames a second, not 120"] && DropSummary.exitCode(for: debug) == 2)
    }

    /// A drop that went wrong counts, also beside twenty that did not.
    @Test func whatWentWrongIsNotOnlyPrinted() {
        #expect(shortfalls(run + [record(landedIndex: 4)]) == ["On target: 40 of 41"])
        #expect(shortfalls(run, pictures: SuccessCount(right: 19, all: 20), secondDrags: SuccessCount(right: 4, all: 5))
            == ["The picture was at the pointer: 19 of 20", "Second drag right after a release: 4 of 5"])
        #expect(shortfalls(run, pictures: SuccessCount(right: 0, all: 20)) { $0.isReleaseBuild = false }.count == 2)
    }

    /// The lines of `--whole-screen` belong to the run that takes it.
    @Test func theHelpSaysWhatBelongsToWhat() throws {
        let text = DemoCommand.helpText, measure = try #require(text.range(of: "--measure WAY")), check = try #require(text.range(of: "--check NAME"))
        let whole = try #require(text.range(of: "--whole-screen")), code = try #require(text.range(of: "code 2"))
        #expect(measure.upperBound < whole.lowerBound && whole.upperBound < check.lowerBound && text[check.upperBound...].range(of: "--whole-screen") == nil)
        #expect(measure.upperBound < code.lowerBound && code.upperBound < check.lowerBound)
    }
}
