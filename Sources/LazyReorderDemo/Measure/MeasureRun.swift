import AppKit
import LazyReorder
import SwiftUI

/// Drags one item of the first list again and again, and prints how smooth it was.
final class MeasureRun {
    /// For each drop: whether the picture was at the pointer before the release.
    private var heldPictures: [Bool] = []
    let options: DemoCommand.Measure
    /// Kept here: nothing else is sure to hold it until the run is over.
    var window: NSWindow?
    /// Drops that may be done again.
    nonisolated static let spareDrops = 5
    let item = 5
    let size = CGSize(width: 760, height: 640)
    /// Closer to an edge a list may scroll by itself.
    let edge: CGFloat = 70
    /// Points between where the item is let go and its place there: enough to see it go to its place,
    /// and far from the edges of the gap.
    private let offset: CGFloat = 6
    /// Where a drag is pressed, from the left.
    var pressX: CGFloat { !isLibrary ? size.width / 4 : options.hasHandles ? Self.handleX : 40 }
    /// The middle of a handle in the first list: 24 wide, 12 from the right edge of the row, which ends in the middle of the window.
    private static let handleX: CGFloat = 355

    private var isLibrary: Bool { options.provider == .library }
    private var isHorizontal: Bool { options.listAxis == .horizontal }
    /// A point of the first list, at so far from its start: down it, or to the right.
    private func point(along: CGFloat) -> CGPoint { isHorizontal ? CGPoint(x: along, y: DemoItem.cardHeight / 2) : CGPoint(x: pressX, y: along) }
    private func distanceAlong(to point: CGPoint) -> CGFloat { isHorizontal ? point.x : point.y }
    /// How long the part of a list is that is seen.
    private var listLength: CGFloat { isHorizontal ? size.width : size.height }

    /// The drops are done once for each of these: whether they show the pulse. The library's are done once more
    /// without it, to see whether anything but the pulse still moves, see `Metric.isCounted`.
    nonisolated static func pulseSettings(for provider: ReorderProvider) -> [Bool] { provider == .library ? [true, false] : [false] }

    init(_ options: DemoCommand.Measure) { self.options = options }

    /// All that is there before the first press.
    struct MeasureSetup {
        let model: DemoModel
        let recorder: DragRecorder
        let mouse: SimulatedMouse
        /// Whether the user had to click the window to start.
        let neededClick: Bool
    }

    func recorder(for model: DemoModel) -> DragRecorder {
        DragRecorder(
            model: model, hasFrameRateStrip: true,
            part: .needed(for: options.provider), hasWholeScreenWatch: options.recordsWholeScreen
        )
    }

    /// Opens the window and waits until its picture stands still.
    /// - Parameter given: the lists and their look, in place of the usual first and second one.
    func openWindowAndStartRecording(_ given: DemoModel? = nil, opensGroupAfter: Duration = .seconds(1)) async throws -> MeasureSetup {
        let model = given ?? DemoModel(
            lists: .sample(heights: options.heights), provider: options.provider, markedItem: item,
            look: DemoLook(rows: options.hasHandles ? .handle : .plain, listAxis: options.listAxis, hasDecoratedPicture: options.hasDecoratedPicture)
        )
        model.showsScrollers = false
        let isPointerMoved = options.mouse == .pointer
        let (window, view) = try RunApp.openWindow(
            DemoListsView(model: model).lazyReorderHeadingBehavior(opensGroupAfter: opensGroupAfter).overlay(alignment: .topTrailing) { FrameRateStrip() }, size: size,
            // Over the first list.
            holding: isPointerMoved ? nil : NSEvent.mouseLocation, at: CGPoint(x: size.width / 4, y: isHorizontal ? DemoItem.cardHeight / 2 : size.height / 2)
        )
        self.window = window
        let neededClick = try await RunApp.takeKeyboard(window)
        let recorder = recorder(for: model), mouse = SimulatedMouse(route: options.mouse, view: view, model: model)
        try await recorder.start(view)
        try await RunApp.wait("the first picture (is the screen locked?)", limit: 3) { recorder.screenWatch.last != nil && recorder.wholeScreenWatch.map { $0.last != nil } != false }
        do { try await recorder.waitForStillPicture(seconds: 0.35) } catch let failure as RunFailure {
            // The lists do not move yet, so it is the strip. Without it the run still says most of what it is for.
            print("\(failure.message): going on without the strip at the edge")
            recorder.stopFrameRateStrip()
            do { try await recorder.waitForStillPicture(seconds: 0.35) } catch let failure as RunFailure {
                recorder.screenWatch.startComparing()
                try await Task.sleep(for: .seconds(1))
                let part = recorder.screenWatch.changes.map { "\($0)" } ?? "nothing now"
                throw RunFailure("\(failure.message). What changes: \(part). Above the window: \(RunApp.coveringAppList(over: window))")
            }
        }
        return MeasureSetup(model: model, recorder: recorder, mouse: mouse, neededClick: neededClick)
    }

    /// Drags once and prints one line: what the first press of a process costs.
    func runFirstPress() async throws {
        let setup = try await openWindowAndStartRecording()
        let record = try await drop(1, model: setup.model, recorder: setup.recorder, mouse: setup.mouse)
        print(setup.recorder.firstPress(record, heights: options.heights, neededClick: setup.neededClick).line)
        await setup.recorder.stop()
        // A drag that did not run says nothing of what a press costs.
        if let flaw = record.flaw { throw RunFailure("the press says nothing: \(flaw)") }
        guard record.outcome == .landed else { throw RunFailure(record.outcome.text) }
    }

    /// - Returns: what of STANDARDS.md the run does not prove. Empty: all limits are met.
    func run() async throws -> [String] {
        let setup = try await openWindowAndStartRecording(), model = setup.model, recorder = setup.recorder, mouse = setup.mouse

        // On a picture that stands still only the strip changes. If it is not seen, the summary must not say it was.
        let captureCount = recorder.screenWatch.captureTimes.count { $0 > CACurrentMediaTime() - 0.3 }
        let hasFrameRateStrip = recorder.screenWatch.isStripRunning && Double(captureCount) >= 0.2 * Double(recorder.framesPerSecond)
        print("the strip at the edge \(hasFrameRateStrip ? "is" : "is not") seen: \(captureCount) looks in 0.3 s")

        // Half before the drops and half after them, so that neither has the better time of the run.
        let half = options.drops / 2
        let before = isLibrary ? try await measureMovesWithoutLibrary(1...max(1, half), model: model, recorder: recorder) : nil
        var workWithoutLibraryMs = before?.workMs ?? []
        if let before { print("the library put back after the moves without it: \(DropRecord.short(before.libraryRestoreWorkMs)) ms of work in one turn, over before the first press") }

        var records: [DropRecord] = []
        var late: [LateChanges] = []
        var quick: Int?
        for hasPulse in Self.pulseSettings(for: options.provider) {
            if isLibrary {
                print("drops \(hasPulse ? "with the pulse" : "with the pulse turned off"):")
                model.look.hasPulse = hasPulse
                // The lists are evaluated for it: that must be over before the next press.
                try await recorder.waitForStillPicture(seconds: 0.35)
            }
            var series: [DropRecord] = []
            while DropSummary.needsAnother(after: series, wanted: options.drops, spare: Self.spareDrops) {
                let record = try await drop(records.count + 1, model: model, recorder: recorder, mouse: mouse)
                print(record.line)
                series.append(record)
                records.append(record)
                if let changes = try await recorder.lateChanges() {
                    changes.lines.forEach { print("    \($0)") }
                    late.append(changes)
                }
            }
            if hasPulse { quick = try await quickDrags(model: model, recorder: recorder, mouse: mouse) }
        }
        if isLibrary, half < options.drops, options.drops > 1 { workWithoutLibraryMs += try await measureMovesWithoutLibrary(half + 1...options.drops, model: model, recorder: recorder).workMs }
        await recorder.stop()

        let summary = DropSummary(records, conditions: RunConditions(
            provider: options.provider.rawValue, items: model.lists.itemCount, heights: options.heights.rawValue, mouse: options.mouse.rawValue,
            isReleaseBuild: RunConditions.isReleaseBuild, framesPerSecond: recorder.framesPerSecond,
            isMotionReduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, hasFrameRateStrip: hasFrameRateStrip,
            hasWholeScreen: options.recordsWholeScreen, hasDecoratedPicture: options.hasDecoratedPicture ? true : nil,
            hasHandles: options.hasHandles ? true : nil, goesToOtherList: options.goesToOtherList ? true : nil, hasHorizontalLists: isHorizontal ? true : nil
        ), workWithoutLibraryMs: workWithoutLibraryMs)
        print("\n\(summary.text)")
        if isLibrary { print("The picture was at the pointer: \(heldPictures.count { $0 }) of \(heldPictures.count)") }
        if let quick { print("Second drag, pressed 0.1 s after a release: \(quick) of \(Self.quickTries) landed") }
        if options.recordsWholeScreen { print(LateChanges.text(late)) }
        if let file = options.outputPath {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(File(summary: summary, movesWithoutLibraryMs: workWithoutLibraryMs, libraryRestoreWorkMs: before?.libraryRestoreWorkMs, lateChanges: late, drops: records)).write(to: URL(fileURLWithPath: file))
            print("every frame, turn and move: \(file)")
        }
        let shortfalls = summary.shortfalls(
            pictures: isLibrary ? SuccessCount(right: heldPictures.count { $0 }, all: heldPictures.count) : nil,
            secondDrags: quick.map { SuccessCount(right: $0, all: Self.quickTries) }
        )
        print(DropSummary.text(for: shortfalls))
        return shortfalls
    }

    struct File: Encodable {
        let summary: DropSummary
        /// The most work in one turn for each move without the library, in milliseconds.
        let movesWithoutLibraryMs: [Double]
        /// The most work in one turn when the library was put back before the first drop, in milliseconds.
        let libraryRestoreWorkMs: Double?
        /// One for each drop without a pulse, in their order. Empty when the whole screen was not recorded.
        let lateChanges: [LateChanges]
        let drops: [DropRecord]

        /// The keys of the file a run writes stay as they are, whatever the names here.
        private enum CodingKeys: String, CodingKey {
            case summary, lateChanges, drops
            case movesWithoutLibraryMs = "plainMoves"
            case libraryRestoreWorkMs = "backWork"
        }
    }

    /// Whether the picture stands where the pointer holds it, in the middle of its height. The line cuts it in two.
    private func isPictureAtPointer(_ seen: [PixelRange], _ plannedDrag: PlannedDrag) -> Bool {
        let half = (plannedDrag.rowBeforeDrag.upperBound - plannedDrag.rowBeforeDrag.lowerBound) / 2
        let pointer = distanceAlong(to: plannedDrag.end)
        return seen.contains { abs(CGFloat($0.top) - (pointer - half)) <= 1.5 } && seen.contains { abs(CGFloat($0.bottom + 1) - (pointer + half)) <= 1.5 }
    }

    /// Work in one turn, in milliseconds.
    struct MovesWithoutLibrary {
        /// The most for each move.
        let workMs: [Double]
        /// The most from the moment the library was put back until the picture stood still.
        let libraryRestoreWorkMs: Double
    }

    /// Changes the order as the drops did, in the same lists without the library: what the system needs
    /// to draw the new order whoever changes it.
    ///
    /// Then puts the library back, which builds the lists again, and waits until that is over: it must
    /// not count as work of the next press.
    func measureMovesWithoutLibrary(_ numbers: ClosedRange<Int>, model: DemoModel, recorder: DragRecorder) async throws -> MovesWithoutLibrary {
        model.provider = .none
        var work: [Double] = []
        for number in numbers {
            // As still as before a release.
            try await recorder.waitForStillPicture(seconds: 0.15)
            let plannedDrag = try planDrag(number: number, model: model)
            try await Task.sleep(for: .milliseconds(30))
            // In a turn before, so that it does not count.
            recorder.markPress()
            try await Task.sleep(for: .milliseconds(30))
            let start = CACurrentMediaTime()
            model.move(item, toGroup: plannedDrag.groupID, before: plannedDrag.nextItemID)
            try await Task.sleep(for: .seconds(DropFrames.observedSeconds))
            guard hasLanded(plannedDrag, in: model) else { throw RunFailure("a move without the library went wrong") }
            work.append(Turn.mostWorkSeconds(in: recorder.mainThreadWatch.turns, from: start, to: start + DropFrames.observedSeconds) * 1000)
        }
        let back = CACurrentMediaTime()
        model.provider = options.provider
        // From now on, not from the last change: the picture may still be the one from before.
        try await recorder.waitForStillPicture(seconds: 0.35)
        return MovesWithoutLibrary(workMs: work, libraryRestoreWorkMs: Turn.mostWorkSeconds(in: recorder.mainThreadWatch.turns, from: back, to: CACurrentMediaTime()) * 1000)
    }

    private static let quickTries = 5

    /// Drops, presses again while the pulse still runs, and drops once more.
    /// - Returns: how often both landed.
    private func quickDrags(model: DemoModel, recorder: DragRecorder, mouse: SimulatedMouse) async throws -> Int {
        var landed = 0
        for number in 1...Self.quickTries {
            try await recorder.waitForStillPicture(seconds: 0.35)
            model.movesSinceReset = []
            var isRight = true
            for step in 0..<2 {
                let plannedDrag = try planDrag(number: number * 2 + step, model: model)
                do {
                    try await mouse.pressAndDrag(from: plannedDrag.start, to: plannedDrag.end)
                    try await Task.sleep(for: .milliseconds(30))
                    _ = try await mouse.release(at: plannedDrag.end)
                } catch {
                    await mouse.abort()
                    throw error
                }
                try await Task.sleep(for: .milliseconds(100))
                isRight = isRight && model.movesSinceReset.count == step + 1 && hasLanded(plannedDrag, in: model)
            }
            if isRight { landed += 1 }
        }
        return landed
    }

    struct PlannedDrag {
        /// The place in the group it goes to.
        let to: Int
        let groupID: Int
        /// The item it lands before. None: it is the last one of its group.
        let nextItemID: Int?
        let start: CGPoint, end: CGPoint
        /// The row before the drag.
        let rowBeforeDrag: ClosedRange<CGFloat>
        /// The first items of the group it goes to, as they should be after it.
        let order: [Int]
        /// Where it is seen after it. Not given: the recorder tells by the heights of the first group.
        var expected: PixelRange?
    }

    /// Whether the item is where the drag was to take it.
    private func hasLanded(_ plannedDrag: PlannedDrag, in model: DemoModel) -> Bool {
        let group = (model.firstList + model.secondList).first { $0.id == plannedDrag.groupID }
        return group?.items.prefix(DragRecorder.orderLength).map(\.id) == plannedDrag.order
    }

    func planDrag(number: Int, model: DemoModel) throws -> PlannedDrag {
        if options.goesToOtherList { return try planDragToOtherList(number: number, model: model) }
        guard let group = model.firstList.first, let from = group.items.firstIndex(where: { $0.id == item }) else { throw RunFailure("the item has left its group") }
        let plan = DropPlan(heights: group.items.prefix(60).map(\.height), heading: DemoGroup.headingLength(along: options.listAxis))
        guard from < plan.heights.count, let to = plan.destination(drop: number, from: from, within: edge...(listLength - edge)) else { throw RunFailure("nowhere to drag from \(from)") }
        let now = plan.slot(from: from, to: from), next = plan.slot(from: from, to: to)
        var order = group.items.map(\.id)
        order.insert(order.remove(at: from), at: to)
        // The library asks where the pointer is over the rows as they stand. The system has made room by then.
        let release = isLibrary ? plan.releaseY(from: from, to: to) : (next.lowerBound + next.upperBound) / 2 + offset
        return PlannedDrag(
            to: to, groupID: group.id, nextItemID: order.dropFirst(to + 1).first, start: point(along: (now.lowerBound + now.upperBound) / 2), end: point(along: release),
            rowBeforeDrag: now, order: Array(order.prefix(DragRecorder.orderLength))
        )
    }

    private func drop(_ number: Int, model: DemoModel, recorder: DragRecorder, mouse: SimulatedMouse) async throws -> DropRecord {
        let plannedDrag = try planDrag(number: number, model: model), rowBeforeDrag = plannedDrag.rowBeforeDrag
        try await RunApp.wait("the item is seen at \(Int(rowBeforeDrag.lowerBound)) (another window in front, or the screen locked?)", limit: 2) {
            guard let seen = recorder.screenWatch.last?.content.marked, seen.count == 1 else { return false }
            return abs(CGFloat(seen[0].top) - rowBeforeDrag.lowerBound) <= 2 && abs(CGFloat(seen[0].bottom + 1) - rowBeforeDrag.upperBound) <= 2
        }
        try mouse.checkPointer()

        recorder.expected = plannedDrag.expected
        // The sums of the last drop and of this one end here, so that they are not taken for work of the drag.
        try await Task.sleep(for: .milliseconds(30))
        recorder.markPress()
        do {
            try await mouse.pressAndDrag(from: plannedDrag.start, to: plannedDrag.end)
            try await recorder.waitForStillPicture(seconds: 0.15)
            if isLibrary { heldPictures.append(isPictureAtPointer(recorder.screenWatch.last?.content.marked ?? [], plannedDrag)) }
            let wasMoved = try await mouse.release(at: plannedDrag.end) { recorder.markRelease() }
            try await recorder.waitUntilDropIsOver(isRun: true)
            return recorder.makeDropRecord(
                number: number, aim: .init(index: plannedDrag.to, order: plannedDrag.order),
                flaw: wasMoved ? "the pointer was moved by hand" : nil
            )
        } catch {
            await mouse.abort()
            throw error
        }
    }
}
