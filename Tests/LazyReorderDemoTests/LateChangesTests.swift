import AppKit
import Testing
@testable import LazyReorderDemo

struct ScreenPartTests {
    /// Another app's window over the demo changed the picture of a run of the library once.
    @Test func onlyTheDemosOwnWindowsCountForTheLibrary() {
        #expect(ScreenPart.needed(for: .library) == .ownWindows)
        // The system draws its drag in another app's window: alone, the demo's would show no picture of the item.
        #expect(ScreenPart.needed(for: .system) == .everything)
        #expect(ScreenPart.ownWindows.records(process: getpid()) && !ScreenPart.ownWindows.records(process: getppid()))
        #expect(ScreenPart.everything.records(process: getppid()))
    }

    @Test func aRunMakesItsNumbersOfThatPart() {
        func recorder(_ options: DemoCommand.Measure) -> DragRecorder { MeasureRun(options).recorder(for: DemoModel(provider: options.provider)) }
        let library = recorder(.init(provider: .library)), system = recorder(.init(provider: .system)), both = recorder(.init(provider: .library, recordsWholeScreen: true))
        #expect(library.screenWatch.part == .ownWindows && library.wholeScreenWatch == nil)
        #expect(system.screenWatch.part == .everything && system.wholeScreenWatch == nil)
        // The whole screen is looked at beside them, never in their place.
        #expect(both.screenWatch.part == .ownWindows && both.wholeScreenWatch?.part == .everything)
    }
}

struct LateChangesTests {
    private let period = 1.0 / 120

    /// Frames of a picture that changes at the given times, in milliseconds after a release at 10 s.
    private func frames(_ times: [Double]) -> [ScreenFrame] {
        [ScreenFrame(time: 9.9, content: FrameContent(marked: [], fingerprint: 0))]
            + times.enumerated().map { ScreenFrame(time: 10 + $1 / 1000, content: FrameContent(marked: [], fingerprint: UInt64($0 + 1))) }
    }

    /// Looks at every frame of the display until 1 s after the release, but for a hole, in milliseconds.
    private func recording(_ frames: [ScreenFrame], hole: ClosedRange<Double>? = nil) -> LateChanges.Recording {
        let all = (0...132).map { 9.9 + Double($0) * period }.filter { time in hole.map { !$0.contains((time - 10) * 1000) } ?? true }
        return .init(frames: frames, captureTimes: (all + frames.map(\.time)).sorted())
    }

    private func late(own: [Double], ownHole: ClosedRange<Double>? = nil, whole: [Double], wholeHole: ClosedRange<Double>? = nil, coveringApps: [CoveringApps] = []) -> LateChanges {
        LateChanges(own: recording(frames(own), hole: ownHole), whole: recording(frames(whole), hole: wholeHole), release: 10, ended: 11, period: period, coveringApps: coveringApps)
    }

    @Test func aChangeOnlyTheWholeScreenShowsNamesTheAppsAbove() throws {
        let notes = [CoveringApps(time: 10.5, names: ["Early"]), CoveringApps(time: 10.78, names: []), CoveringApps(time: 10.83, names: ["Other at (1.0, 2.0, 3.0, 4.0)"]), CoveringApps(time: 10.88, names: ["Late"])]
        let found = late(own: [22], whole: [22, 799], coveringApps: notes)
        let change = try #require(found.changes.first)
        #expect(found.changes.count == 1 && change.source == .elsewhere && abs(change.from - 799) < 0.001 && change.from == change.to)
        #expect(change.coveringAppNames == ["Other at (1.0, 2.0, 3.0, 4.0)"])
        #expect(found.lines == ["late change at 799 ms, only on the whole screen; above the window: Other at (1.0, 2.0, 3.0, 4.0)"])
    }

    /// The other answer must be possible too, or the first one would prove nothing.
    @Test func aChangeOfTheDemosOwnWindowsIsNotBlamedOnAnother() {
        // The two recorders see it two frames apart.
        let found = late(own: [22, 799], whole: [22, 799 + 2 * period * 1000], coveringApps: [CoveringApps(time: 10.8, names: ["Other"])])
        #expect(found.changes.map(\.source) == [.ownWindows] && found.changes[0].coveringAppNames.isEmpty)
        #expect(found.lines == ["late change at 799 ms, in the demo's own windows"])
        #expect(late(own: [22, 400], whole: [22, 400, 799]).changes.map(\.source) == [.ownWindows, .elsewhere])
        #expect(late(own: [22, 799], whole: [22, 860]).changes.map(\.source) == [.ownWindows, .elsewhere])
    }

    /// A recorder that misses frames shows a change late, though it is the same one.
    @Test func aChangeSeenLateByOneRecorderIsStillTheSame() {
        let wholeLate = late(own: [22, 799], whole: [22, 850], wholeHole: 780...849)
        #expect(wholeLate.changes.map(\.source) == [.ownWindows] && abs(wholeLate.changes[0].from - 799) < 0.001)
        let ownLate = late(own: [22, 850], ownHole: 780...849, whole: [22, 799])
        #expect(ownLate.changes.map(\.source) == [.ownWindows] && abs(ownLate.changes[0].from - 850) < 0.001)
        // A hole somewhere else excuses nothing.
        #expect(late(own: [22, 799], whole: [22, 600, 799], wholeHole: 500...599).changes.map(\.source) == [.elsewhere, .ownWindows])
        #expect(late(own: [22, 700], ownHole: 600...699, whole: [22, 700, 900]).changes.map(\.source) == [.ownWindows, .elsewhere])
    }

    /// The apps are looked for from the last look before the change: the window may have come any time since.
    @Test func aHoleBeforeAChangeWidensTheSearchForTheAppsAbove() {
        let notes = [CoveringApps(time: 10.55, names: []), CoveringApps(time: 10.65, names: ["Other"]), CoveringApps(time: 10.75, names: []), CoveringApps(time: 10.85, names: [])]
        #expect(late(own: [22], whole: [22, 800], wholeHole: 600...799, coveringApps: notes).changes.map(\.coveringAppNames) == [["Other"]])
        #expect(late(own: [22], whole: [22, 800], coveringApps: notes).changes.map(\.coveringAppNames) == [[]])
    }

    @Test func aWholeScreenWithUnseenFramesIsSaidNotFullySeen() {
        let calm = late(own: [22], whole: [22]), hole = late(own: [22], whole: [22], wholeHole: 700...720), early = late(own: [22], whole: [22], wholeHole: 40...70)
        #expect(calm.unseen == 0 && calm.isFullySeen && calm.lines.isEmpty)
        #expect(hole.sawDrop && !hole.isFullySeen && (2...3).contains(hole.unseen))
        #expect(hole.lines == ["the whole screen was not fully seen: \(hole.unseen) frames missed later than 120 ms"])
        // Before the limit nothing is late, so a hole there hides nothing.
        #expect(early.isFullySeen)
        // Also the end of the recording: the last captures never came.
        #expect(late(own: [22], whole: [22], wholeHole: 900...1100).unseen > 5)
        #expect(LateChanges.text([calm, hole, calm]).hasSuffix(". The whole screen was not fully seen after 1 of the drops"))
        #expect(!LateChanges.text([calm, calm]).contains("not fully seen"))
    }

    @Test func whatComesInTimeIsNotLate() {
        let found = late(own: [22], whole: [22, 119])
        #expect(found.changes.isEmpty && found.sawDrop && found.lines.isEmpty)
        #expect(LateChanges.limit == 0.12)
        #expect(late(own: [22], whole: [22, 121]).changes.count == 1)
    }

    @Test func aWindowThatFadesInIsOneChange() {
        let fade = (0..<20).map { 500 + Double($0) * 8.3 }
        let found = late(own: [22], whole: [22] + fade + [900]).changes
        #expect(found.count == 2 && found[0].from < 500.1 && abs(found[0].to - fade[19]) < 0.001 && found[1].from > 899)
        #expect(found[0].line.contains("from 500 to 657.7 ms"))
    }

    /// What the demo's own recorder missed may be told as another app's change, or excuse one.
    @Test func aHoleInTheOwnRecorderIsSaidToo() {
        let blamed = late(own: [22], ownHole: 700...850, whole: [22, 799])
        #expect(blamed.changes.map(\.source) == [.elsewhere] && blamed.unseen == 0 && blamed.ownUnseen > 10 && !blamed.isFullySeen)
        #expect(blamed.lines.last == "the demo's own windows were not fully seen: \(blamed.ownUnseen) frames missed later than 120 ms")
        // One long stretch of the demo's own takes in the other app's change.
        let excused = late(own: [22, 850], ownHole: 600...849, whole: [22, 700, 850])
        #expect(excused.changes.map(\.source) == [.ownWindows] && !excused.isFullySeen)
        // With no hole the same change is told, and nothing is said against it.
        let clear = late(own: [22], whole: [22, 799])
        #expect(clear.changes.map(\.source) == [.elsewhere] && clear.isFullySeen && clear.lines.count == 1)
        // The two recorders are named apart, also for the whole run.
        let text = LateChanges.text([blamed, clear, excused])
        #expect(text.hasSuffix(". The demo's own windows were not fully seen after 2 of the drops") && !text.contains("whole screen was not"))
        // Only the one that was fully seen says where its change came from.
        #expect(text.contains("own windows after 0 of 1 drops that were fully seen, only on the whole screen after 1. After 2 more drops one was seen that proves nothing"))
        #expect(LateChanges.text([blamed]).contains("does not say where one comes from"))
        #expect(late(own: [22], ownHole: 40...70, whole: [22]).isFullySeen)
    }

    @Test func aWholeScreenThatShowsNothingProvesNothing() {
        let blind = late(own: [22], whole: [])
        #expect(!blind.sawDrop && blind.changes.isEmpty && blind.lines == ["the whole screen did not show this drop"])
        #expect(!blind.isFullySeen && LateChanges.text([blind]).contains("not fully seen after 1 of the drops"))
    }

    @Test func aRunSaysHowOftenAndWhenItSaysNothing() {
        let calm = late(own: [22], whole: [22]), other = late(own: [22], whole: [22, 799]), own = late(own: [22, 799], whole: [22, 799])
        #expect(LateChanges.text([calm, calm]).contains("does not say where one comes from"))
        let text = LateChanges.text([calm, other, own, other])
        #expect(text.contains("own windows after 1 of 4 drops that were fully seen, only on the whole screen after 2") && !text.contains("None was seen"))
    }

    @Test func namesTheAppsWithAWindowOverTheDemo() {
        func window(_ name: String, _ place: CGRect, alpha: Double = 1) -> [String: Any] {
            [kCGWindowOwnerName as String: name, kCGWindowBounds as String: place.dictionaryRepresentation, kCGWindowAlpha as String: alpha]
        }
        let own = CGRect(x: 100, y: 50, width: 400, height: 300)
        let names = RunApp.coveringAppNames(in: [
            window("Over", CGRect(x: 450, y: 60, width: 200, height: 80)), window("Beside", CGRect(x: 600, y: 60, width: 200, height: 80)),
            window("Unseen", own, alpha: 0),
        ], over: own)
        #expect(names == ["Over at (350.0, 10.0, 200.0, 80.0)"])
        #expect(RunApp.coveringAppNames(in: [], over: own).isEmpty)
    }
}

struct FirstPressTests {
    private func press(_ turns: [Turn], moveCount: Int = 1, neededClick: Bool = false) -> FirstPress {
        let call = MoveCall(item: 5, group: 0, before: 7, didChangeOrder: true, time: 10.01, workSeconds: 0)
        let record = DropRecord(number: 1, wantedIndex: 2, landedIndex: 2, raw: .init(
            pressed: 9, release: 10, framePeriod: 1.0 / 120, frames: [], captureTimes: [10.1], recordingEnd: 10.7, rangesBeforePress:[], place: nil, turns: turns,
            ticks: [Tick(frameStart: 10.1, servedAt: 10.1)], moves: Array(repeating: call, count: moveCount), builtRows: 0, keptRows: 0, evaluations: [], order: []
        ))
        return FirstPress(turns: turns, pressed: 9, release: 10, record: record, heights: .mixed, isReleaseBuild: true, framesPerSecond: 120, neededClick: neededClick)
    }

    /// Before the press and after the release there is more work, which is not the press's.
    private let turns = [
        Turn(start: 8, end: 8.5, workSeconds: 0.4), Turn(start: 9.001, end: 9.041, workSeconds: 0.0325), Turn(start: 9.1, end: 9.105, workSeconds: 0.004), Turn(start: 10.01, end: 10.02, workSeconds: 0.0068),
    ]

    @Test func saysTheMostWorkAndWhenItWas() {
        #expect(press(turns).line == "first-press heldWork=32.5 slowestAt=1 slowestLength=40 dropWork=6.8 landed=yes clicked=no heights=mixed build=release fps=120")
    }

    @Test func aPressThatIsNotTheFirstOrDidNothingIsKnown() {
        #expect(press(turns, neededClick: true).line.contains("clicked=yes"))
        #expect(press(turns, moveCount: 0).line.contains("landed=no"))
        #expect(press([]).heldWorkMs == 0)
    }
}
