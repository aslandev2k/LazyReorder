import AppKit
import LazyReorder
import SwiftUI

/// Drags one item of the long list again and again, and prints how smooth it was.
final class MeasureRun {
    /// For each drop: whether the picture was at the pointer before the release.
    private var heldPictures: [Bool] = []
    let options: Options.Measure
    /// Kept here: nothing else is sure to hold it until the run is over.
    var window: NSWindow?
    /// Drops that may be done again.
    nonisolated static let spareDrops = 5
    let item = 5
    let size = CGSize(width: 760, height: 640)
    /// Closer to an edge a list may scroll by itself.
    private let edge: CGFloat = 70
    /// Points between where the item is let go and its place there: enough to see it go to its place,
    /// and far from the edges of the gap.
    private let offset: CGFloat = 6
    /// Where a drag is pressed, from the left.
    var pressX: CGFloat { isLibrary ? 40 : size.width / 4 }

    private var isLibrary: Bool { options.way == .library }

    /// The drops are done once for each of these: whether they show the pulse. The library's are done once more
    /// without it, to see whether anything but the pulse still moves, see `Metric.isTold`.
    nonisolated static func series(of way: DragWay) -> [Bool] { way == .library ? [true, false] : [false] }

    init(_ options: Options.Measure) { self.options = options }

    /// All that is there before the first press.
    struct Stage {
        let model: DemoModel
        let recorder: Recorder
        let hand: MouseHand
        /// Whether the user had to click the window to start.
        let isClicked: Bool
    }

    func recorder(for model: DemoModel) -> Recorder {
        Recorder(
            model: model, hasBeat: true,
            part: .needed(for: options.way), hasWholeEye: options.wholeScreen
        )
    }

    /// Opens the window and waits until its picture stands still.
    /// - Parameter given: the lists and their look, in place of the usual long and short one.
    func begin(_ given: DemoModel? = nil, openAfter: Duration = .seconds(1)) async throws -> Stage {
        let model = given ?? DemoModel(lists: .sample(heights: options.heights), way: options.way, markedItem: item)
        model.showsScrollers = false
        let isPointerMoved = options.mouse == .pointer
        let (window, view) = try RunApp.window(
            DemoListsView(model: model).lazyReorderHeadings(openAfter: openAfter).overlay(alignment: .topTrailing) { Beat() }, size: size,
            holding: isPointerMoved ? nil : NSEvent.mouseLocation, at: CGPoint(x: size.width / 4, y: size.height / 2)
        )
        self.window = window
        let isClicked = try await RunApp.takeKeyboard(window)
        let recorder = recorder(for: model), hand = MouseHand(way: options.mouse, view: view, model: model)
        try await recorder.start(view)
        try await RunApp.wait("the first picture (is the screen locked?)", limit: 3) { recorder.eye.last != nil && recorder.wholeEye.map { $0.last != nil } != false }
        do { try await recorder.stillness(0.35) } catch let failure as RunFailure {
            // The lists do not move yet, so it is the strip. Without it the run still says most of what it is for.
            print("\(failure.message): going on without the strip at the edge")
            recorder.stopBeat()
            do { try await recorder.stillness(0.35) } catch let failure as RunFailure {
                recorder.eye.startComparing()
                try await Task.sleep(for: .seconds(1))
                let part = recorder.eye.changes.map { "\($0)" } ?? "nothing now"
                throw RunFailure("\(failure.message). What changes: \(part). Above the window: \(RunApp.above(window))")
            }
        }
        return Stage(model: model, recorder: recorder, hand: hand, isClicked: isClicked)
    }

    /// Drags once and prints one line: what the first press of a process costs.
    func runFirstPress() async throws {
        let stage = try await begin()
        let record = try await drop(1, model: stage.model, recorder: stage.recorder, hand: stage.hand)
        print(stage.recorder.firstPress(record, heights: options.heights, isClicked: stage.isClicked).line)
        await stage.recorder.stop()
        // A drag that did not run says nothing of what a press costs.
        if let flaw = record.flaw { throw RunFailure("the press says nothing: \(flaw)") }
        guard record.outcome == .landed else { throw RunFailure(record.outcome.text) }
    }

    /// - Returns: what of STANDARDS.md the run does not prove. Empty: all limits are met.
    func run() async throws -> [String] {
        let stage = try await begin(), model = stage.model, recorder = stage.recorder, hand = stage.hand

        // On a picture that stands still only the strip changes. If it is not seen, the summary must not say it was.
        let looks = recorder.eye.looks.count { $0 > CACurrentMediaTime() - 0.3 }
        let hasBeat = recorder.eye.isBeating && Double(looks) >= 0.2 * Double(recorder.framesPerSecond)
        print("the strip at the edge \(hasBeat ? "is" : "is not") seen: \(looks) looks in 0.3 s")

        // Half before the drops and half after them, so that neither has the better time of the run.
        let half = options.drops / 2
        let before = isLibrary ? try await plainMoves(1...max(1, half), model: model, recorder: recorder) : nil
        var plain = before?.work ?? []
        if let before { print("the library put back after the moves without it: \(DropRecord.short(before.backWork)) ms of work in one turn, over before the first press") }

        var records: [DropRecord] = []
        var late: [LateChanges] = []
        var quick: Int?
        for hasPulse in Self.series(of: options.way) {
            if isLibrary {
                print("drops \(hasPulse ? "with the pulse" : "with the pulse turned off"):")
                model.look.hasPulse = hasPulse
                // The lists are evaluated for it: that must be over before the next press.
                try await recorder.stillness(0.35)
            }
            var series: [DropRecord] = []
            while DropSummary.needsAnother(after: series, wanted: options.drops, spare: Self.spareDrops) {
                let record = try await drop(records.count + 1, model: model, recorder: recorder, hand: hand)
                print(record.line)
                series.append(record)
                records.append(record)
                if let changes = try await recorder.lateChanges() {
                    changes.lines.forEach { print("    \($0)") }
                    late.append(changes)
                }
            }
            if hasPulse { quick = try await quickDrags(model: model, recorder: recorder, hand: hand) }
        }
        if isLibrary, half < options.drops, options.drops > 1 { plain += try await plainMoves(half + 1...options.drops, model: model, recorder: recorder).work }
        await recorder.stop()

        let summary = DropSummary(records, conditions: RunConditions(
            way: options.way.rawValue, items: model.lists.itemCount, heights: options.heights.rawValue, mouse: options.mouse.rawValue,
            isRelease: RunConditions.isReleaseBuild, framesPerSecond: recorder.framesPerSecond,
            isMotionReduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, hasBeat: hasBeat,
            hasWholeScreen: options.wholeScreen
        ), plainMoves: plain)
        print("\n\(summary.text)")
        if isLibrary { print("The picture was at the pointer: \(heldPictures.count { $0 }) of \(heldPictures.count)") }
        if let quick { print("Second drag, pressed 0.1 s after a release: \(quick) of \(Self.quickTries) landed") }
        if options.wholeScreen { print(LateChanges.text(late)) }
        if let file = options.file {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(File(summary: summary, plainMoves: plain, backWork: before?.backWork, lateChanges: late, drops: records)).write(to: URL(fileURLWithPath: file))
            print("every frame, turn and move: \(file)")
        }
        let shortfalls = summary.shortfalls(
            pictures: isLibrary ? Share(right: heldPictures.count { $0 }, all: heldPictures.count) : nil,
            secondDrags: quick.map { Share(right: $0, all: Self.quickTries) }
        )
        print(DropSummary.text(for: shortfalls))
        return shortfalls
    }

    private struct File: Encodable {
        let summary: DropSummary
        /// The most work in one turn for each move without the library, in milliseconds.
        let plainMoves: [Double]
        /// The most work in one turn when the library was put back before the first drop, in milliseconds.
        let backWork: Double?
        /// One for each drop without a pulse, in their order. Empty when the whole screen was not recorded.
        let lateChanges: [LateChanges]
        let drops: [DropRecord]
    }

    /// Whether the picture stands where the pointer holds it, in the middle of its height. The line cuts it in two.
    private func isPictureAtPointer(_ seen: [PixelRange], _ way: Way) -> Bool {
        let half = (way.now.upperBound - way.now.lowerBound) / 2
        return seen.contains { abs(CGFloat($0.top) - (way.end.y - half)) <= 1.5 } && seen.contains { abs(CGFloat($0.bottom + 1) - (way.end.y + half)) <= 1.5 }
    }

    /// Work in one turn, in milliseconds.
    struct PlainMoves {
        /// The most for each move.
        let work: [Double]
        /// The most from the moment the library was put back until the picture stood still.
        let backWork: Double
    }

    /// Changes the order as the drops did, in the same lists without the library: what the system needs
    /// to draw the new order whoever changes it.
    ///
    /// Then puts the library back, which builds the lists again, and waits until that is over: it must
    /// not count as work of the next press.
    func plainMoves(_ numbers: ClosedRange<Int>, model: DemoModel, recorder: Recorder) async throws -> PlainMoves {
        model.way = .none
        var work: [Double] = []
        for number in numbers {
            // As still as before a release.
            try await recorder.stillness(0.15)
            let way = try way(number, model: model), items = model.long[0].items
            let next = items.filter { $0.id != item }.dropFirst(way.to).first?.id
            try await Task.sleep(for: .milliseconds(30))
            // In a turn before, so that it does not count.
            recorder.press()
            try await Task.sleep(for: .milliseconds(30))
            let start = CACurrentMediaTime()
            model.move(item, toGroup: model.long[0].id, before: next)
            try await Task.sleep(for: .seconds(DropFrames.window))
            guard model.long[0].items.prefix(Recorder.orderLength).map(\.id) == way.order else { throw RunFailure("a move without the library went wrong") }
            work.append(Turn.mostWork(in: recorder.watch.turns, from: start, to: start + DropFrames.window) * 1000)
        }
        let back = CACurrentMediaTime()
        model.way = options.way
        // From now on, not from the last change: the picture may still be the one from before.
        try await recorder.stillness(0.35)
        return PlainMoves(work: work, backWork: Turn.mostWork(in: recorder.watch.turns, from: back, to: CACurrentMediaTime()) * 1000)
    }

    private static let quickTries = 5

    /// Drops, presses again while the pulse still runs, and drops once more.
    /// - Returns: how often both landed.
    private func quickDrags(model: DemoModel, recorder: Recorder, hand: MouseHand) async throws -> Int {
        var landed = 0
        for number in 1...Self.quickTries {
            try await recorder.stillness(0.35)
            model.calls = []
            var isRight = true
            for step in 0..<2 {
                let way = try way(number * 2 + step, model: model)
                do {
                    try await hand.drag(from: way.start, to: way.end)
                    try await Task.sleep(for: .milliseconds(30))
                    _ = try await hand.letGo(at: way.end)
                } catch {
                    await hand.abort()
                    throw error
                }
                try await Task.sleep(for: .milliseconds(100))
                isRight = isRight && model.calls.count == step + 1 && model.long[0].items.prefix(Recorder.orderLength).map(\.id) == way.order
            }
            if isRight { landed += 1 }
        }
        return landed
    }

    private struct Way {
        let from: Int, to: Int
        let start: CGPoint, end: CGPoint
        /// The row before the drag.
        let now: ClosedRange<CGFloat>
        /// The first items of the group, as they should be after it.
        let order: [Int]
    }

    private func way(_ number: Int, model: DemoModel) throws -> Way {
        guard let group = model.long.first, let from = group.items.firstIndex(where: { $0.id == item }) else { throw RunFailure("the item has left its group") }
        let plan = DropPlan(heights: group.items.prefix(60).map(\.height), heading: DemoGroup.headingHeight)
        guard from < plan.heights.count, let to = plan.destination(drop: number, from: from, within: edge...(size.height - edge)) else { throw RunFailure("nowhere to drag from \(from)") }
        let now = plan.slot(from: from, to: from), next = plan.slot(from: from, to: to)
        var order = group.items.map(\.id)
        order.insert(order.remove(at: from), at: to)
        // The library asks where the pointer is over the rows as they stand. The system has made room by then.
        let y = isLibrary ? plan.pointer(from: from, to: to) : (next.lowerBound + next.upperBound) / 2 + offset
        return Way(
            from: from, to: to, start: CGPoint(x: pressX, y: (now.lowerBound + now.upperBound) / 2), end: CGPoint(x: pressX, y: y),
            now: now, order: Array(order.prefix(Recorder.orderLength))
        )
    }

    private func drop(_ number: Int, model: DemoModel, recorder: Recorder, hand: MouseHand) async throws -> DropRecord {
        let way = try way(number, model: model), now = way.now
        try await RunApp.wait("the item is seen at \(Int(now.lowerBound)) (another window in front, or the screen locked?)", limit: 2) {
            guard let seen = recorder.eye.last?.content.marked, seen.count == 1 else { return false }
            return abs(CGFloat(seen[0].top) - now.lowerBound) <= 2 && abs(CGFloat(seen[0].bottom + 1) - now.upperBound) <= 2
        }
        try hand.checkPointer()

        // The sums of the last drop and of this one end here, so that they are not taken for work of the drag.
        try await Task.sleep(for: .milliseconds(30))
        recorder.press()
        do {
            try await hand.drag(from: way.start, to: way.end)
            try await recorder.stillness(0.15)
            if isLibrary { heldPictures.append(isPictureAtPointer(recorder.eye.last?.content.marked ?? [], way)) }
            let wasMoved = try await hand.letGo(at: way.end) { recorder.letGo() }
            try await recorder.finish(isRun: true)
            return recorder.record(
                number: number, aim: .init(index: way.to, order: way.order),
                flaw: wasMoved ? "the pointer was moved by hand" : nil
            )
        } catch {
            await hand.abort()
            throw error
        }
    }
}
