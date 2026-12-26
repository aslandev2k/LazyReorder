import AppKit

/// Drags one item of the long list again and again, and prints how smooth it was.
struct MeasureRun {
    let options: Options.Measure
    /// Drops that may be done again.
    nonisolated static let spareDrops = 5
    private let item = 5
    private let size = CGSize(width: 760, height: 640)
    /// Closer to an edge a list may scroll by itself.
    private let edge: CGFloat = 70
    /// Points between where the item is let go and its place there: enough to see it go to its place,
    /// and far from the edges of the gap.
    private let offset: CGFloat = 6

    init(_ options: Options.Measure) { self.options = options }

    func run() async throws {
        let model = DemoModel(lists: .sample(heights: options.heights), way: options.way, markedItem: item)
        model.showsScrollers = false
        let isPointerMoved = options.mouse == .pointer
        let (window, view) = try RunApp.window(
            DemoListsView(model: model), size: size,
            holding: isPointerMoved ? nil : NSEvent.mouseLocation, at: CGPoint(x: size.width / 4, y: size.height / 2)
        )
        try await RunApp.takeKeyboard(window)
        let recorder = Recorder(model: model), hand = MouseHand(way: options.mouse, view: view, model: model)
        try await recorder.start(view)
        try await RunApp.wait("the first picture (is the screen locked?)", limit: 3) { recorder.eye.last != nil }
        try await recorder.stillness(0.35)

        var records: [DropRecord] = []
        // A drop the user's hand got into is left out, and another one done for it.
        while records.count(where: { $0.flaw == nil }) < options.drops, records.count < options.drops + Self.spareDrops {
            let record = try await drop(records.count + 1, model: model, recorder: recorder, hand: hand)
            print(record.line)
            records.append(record)
        }
        await recorder.stop()

        let summary = DropSummary(records, conditions: RunConditions(
            way: options.way.rawValue, items: model.lists.itemCount, heights: options.heights.rawValue, mouse: options.mouse.rawValue,
            isRelease: RunConditions.isReleaseBuild, framesPerSecond: recorder.framesPerSecond
        ))
        print("\n\(summary.text)")
        if let file = options.file {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(File(summary: summary, drops: records)).write(to: URL(fileURLWithPath: file))
            print("every frame, turn and move: \(file)")
        }
    }

    private struct File: Encodable {
        let summary: DropSummary
        let drops: [DropRecord]
    }

    private func drop(_ number: Int, model: DemoModel, recorder: Recorder, hand: MouseHand) async throws -> DropRecord {
        guard let group = model.long.first, let from = group.items.firstIndex(where: { $0.id == item }) else { throw RunFailure("the item has left its group") }
        let plan = DropPlan(heights: group.items.prefix(60).map(\.height), heading: DemoGroup.headingHeight)
        guard from < plan.heights.count, let to = plan.destination(drop: number, from: from, within: edge...(size.height - edge)) else { throw RunFailure("nowhere to drag from \(from)") }
        let now = plan.slot(from: from, to: from), next = plan.slot(from: from, to: to)
        try await RunApp.wait("the item is seen at \(Int(now.lowerBound)) (another window in front, or the screen locked?)", limit: 2) {
            guard let seen = recorder.eye.last?.content.marked, seen.count == 1 else { return false }
            return abs(CGFloat(seen[0].top) - now.lowerBound) <= 2 && abs(CGFloat(seen[0].bottom + 1) - now.upperBound) <= 2
        }
        var order = group.items.map(\.id)
        order.insert(order.remove(at: from), at: to)
        let start = CGPoint(x: size.width / 4, y: (now.lowerBound + now.upperBound) / 2)
        let end = CGPoint(x: start.x, y: (next.lowerBound + next.upperBound) / 2 + offset)
        try hand.checkPointer()

        // The sums of the last drop and of this one end here, so that they are not taken for work of the drag.
        try await Task.sleep(for: .milliseconds(30))
        recorder.press()
        do {
            try await hand.drag(from: start, to: end)
            try await recorder.stillness(0.15)
            let wasMoved = try await hand.letGo(at: end) { recorder.letGo() }
            try await recorder.finish(isRun: true)
            return recorder.record(
                number: number, aim: .init(index: to, order: Array(order.prefix(Recorder.orderLength))),
                flaw: wasMoved ? "the pointer was moved by hand" : nil
            )
        } catch {
            await hand.abort()
            throw error
        }
    }
}
