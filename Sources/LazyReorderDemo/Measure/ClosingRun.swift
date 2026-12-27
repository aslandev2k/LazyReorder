import AppKit

/// `--measure closing`: an item is held on the heading of a closed group of 500 above it until that opens, the list is
/// scrolled past the group, and the item is dropped beside a row below, or let go of outside the window. Either way the
/// group closes above what is seen.
extension MeasureRun {
    /// A heading, three rows, the closed group of 500, then the group of the item with the item first, and enough below
    /// for 10,000.
    ///
    /// The heading of the closed group is at 156, its own group's rows start at 228.
    private static func closingLists() -> DemoLists {
        func group(_ id: Int, _ ids: Range<Int>, isOpen: Bool = true) -> DemoGroup {
            DemoGroup(id: id, name: "Group \(id + 1)", items: ids.map { DemoItem(id: $0, height: DemoHeights.same.height(of: $0), hue: DemoItem.hue(of: $0)) }, isOpen: isOpen)
        }
        var own = group(2, 0..<12)
        // The one that is marked and held, at the start of its group: the shortest way to the heading.
        own.items.swapAt(0, 5)
        return DemoLists(long: [group(0, 100..<103), group(1, 1_000..<1_500, isOpen: false), own, group(3, 2_000..<11_500)], short: [])
    }

    /// Cancels need no more: they count for the frames and for 4.4, where they stand beside the drops without a pulse.
    private static let cancels = 6

    /// Where the list stands once it is scrolled past the opened group: everything then is where it was before.
    private static var pastGroup: CGFloat { 500 * DemoHeights.same.height(of: 0) }
    private static var heading: CGPoint { CGPoint(x: 40, y: 174) }
    private static var firstRow: CGFloat { 228 }

    private static func row(_ index: Int) -> PixelRange {
        let top = Int(firstRow) + index * Int(DemoHeights.same.height(of: 0))
        return PixelRange(top: top, bottom: top + Int(DemoHeights.same.height(of: 0)) - 1)
    }

    private var scroller: NSScrollView? {
        func find(_ view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first }
        return window?.contentView.flatMap(find)
    }

    private func scroll(to y: CGFloat) throws {
        guard let scroller else { throw RunFailure("there is no list") }
        scroller.contentView.scroll(to: CGPoint(x: scroller.contentView.bounds.minX, y: y))
        scroller.reflectScrolledClipView(scroller.contentView)
    }

    /// Scrolls past the opened group, so that the rows below it are where they were while it was closed. All at once.
    ///
    /// In steps smaller than the list is high: after one far step a lazy stack only guesses where rows are that it has
    /// not built, and here it would be some rows off.
    private func scrollPastGroup() throws {
        var left = Self.pastGroup
        while left > 0 {
            let step = min(left, 300)
            try scroll(to: (scroller?.contentView.bounds.minY ?? 0) + step)
            window?.contentView?.layoutSubtreeIfNeeded()
            left -= step
        }
    }

    private var contentHeight: CGFloat { scroller?.documentView?.frame.height ?? 0 }

    /// One drag of a run of closing.
    private struct Closing {
        let record: DropRecord
        /// The most work in one turn from where the pointer was on the heading until the group was open, in milliseconds.
        let opening: Double
    }

    /// - Parameter isInView: the opened group is not scrolled past: it is seen as it closes. For a cancel only.
    private func close(_ number: Int, isCancel: Bool, isInView: Bool = false, model: DemoModel, recorder: Recorder, hand: MouseHand) async throws -> Closing {
        guard let from = model.long[2].items.firstIndex(where: { $0.id == item }) else { throw RunFailure("the item has left its group") }
        // Among the first rows of its group: down one time, up the next.
        let to = from < 3 ? 4 : 1, now = Self.row(from)
        try scroll(to: 0)
        try await recorder.stillness(0.2)
        try await RunApp.wait("the item is seen at \(now.top) (another window in front, or the screen locked?)", limit: 2) {
            guard let seen = recorder.eye.last?.content.marked, seen.count == 1 else { return false }
            return abs(seen[0].top - now.top) <= 2 && abs(seen[0].bottom - now.bottom) <= 2
        }
        try hand.checkPointer()
        try await Task.sleep(for: .milliseconds(30))
        let start = CGPoint(x: pressX, y: CGFloat(now.top + now.bottom + 1) / 2)
        // Upper half of the row that it comes before, lower half of the one it comes after.
        let end = CGPoint(x: pressX, y: CGFloat(Self.row(to).top) + (to > from ? 30 : 10))
        var items = model.long[2].items.map(\.id)
        if !isCancel { items.insert(items.remove(at: from), at: to) }
        // The row under the pointer stays where it is, so an item that goes up is seen one row above its place in the
        // data. One that goes down is seen at its place: the list is at its start then and can't be scrolled back.
        recorder.expected = isCancel ? nil : Self.row(to < from ? to - 1 : to)
        let closed = contentHeight
        recorder.press()
        do {
            try await hand.drag(from: start, to: Self.heading)
            let arrived = CACurrentMediaTime()
            try await RunApp.wait("the group opens", limit: 5) { contentHeight > closed + Self.pastGroup / 2 }
            try await recorder.stillness(0.15)
            let opening = Turn.mostWork(in: recorder.watch.turns, from: arrived, to: CACurrentMediaTime()) * 1000
            if !isInView {
                try scrollPastGroup()
                try await recorder.stillness(0.15)
                guard model.built.itemsInList[item] != nil else { throw RunFailure("the row of the item is not there past the group") }
            }
            // From here the work while held is that of the drag inside the list. Opening was judged on its own, and the
            // scroll past the group is the run's.
            recorder.countHeld()
            try await hand.move(to: end)
            try await recorder.stillness(0.15)
            let release = isCancel ? CGPoint(x: -40, y: end.y) : end
            var isLost = false
            if isCancel {
                try await hand.move(to: release)
                // As still as before any release: what the frames after it are held against is the picture held here.
                try await recorder.stillness(0.15)
                isLost = !isHeld(model, recorder, at: release)
            }
            let wasMoved = try await hand.letGo(at: release) { recorder.letGo() }
            try await recorder.finish(isRun: true)
            let record = recorder.record(
                number: number, aim: .init(index: isCancel ? from : to, order: Array(items.prefix(Recorder.orderLength))),
                flaw: wasMoved ? "the pointer was moved by hand" : isLost ? "the item was not held at the pointer outside the window" : model.long[1].isOpen ? "the group is not closed" : nil, isCancel: isCancel
            )
            return Closing(record: record, opening: opening)
        } catch {
            await hand.abort()
            throw error
        }
    }

    /// Whether nothing was moved yet and the picture is seen around this point, as high as a row.
    private func isHeld(_ model: DemoModel, _ recorder: Recorder, at point: CGPoint) -> Bool {
        let half = DemoHeights.same.height(of: 0) / 2
        return model.calls.isEmpty && recorder.eye.last?.content.marked.contains {
            abs(CGFloat($0.top) - (point.y - half)) <= 1.5 && abs(CGFloat($0.bottom + 1) - (point.y + half)) <= 1.5
        } == true
    }

    /// The same changes as a drag makes, without the library: the group opens, and with the drop it closes and the item moves.
    private func plainClosings(_ count: Int, model: DemoModel, recorder: Recorder) async throws -> (opening: [Double], closing: [Double]) {
        model.way = .none
        var opening: [Double] = [], work: [Double] = []
        for _ in 0..<count {
            guard let from = model.long[2].items.firstIndex(where: { $0.id == item }) else { throw RunFailure("the item has left its group") }
            let to = from < 3 ? 4 : 1
            var order = model.long[2].items.map(\.id)
            order.insert(order.remove(at: from), at: to)
            // Before the item it lands before.
            let next = order.dropFirst(to + 1).first
            try scroll(to: 0)
            try await recorder.stillness(0.15)
            let opened = CACurrentMediaTime()
            model.toggle(1)
            try await recorder.stillness(0.15)
            opening.append(Turn.mostWork(in: recorder.watch.turns, from: opened, to: CACurrentMediaTime()) * 1000)
            try scrollPastGroup()
            try await recorder.stillness(0.15)
            recorder.press()
            try await Task.sleep(for: .milliseconds(30))
            let start = CACurrentMediaTime()
            model.move(item, toGroup: model.long[2].id, before: next)
            model.toggle(1)
            // Back by the rows that go, as the library does in the same turn: else another part of the list is drawn.
            try scroll(to: (scroller?.contentView.bounds.minY ?? 0) - Self.pastGroup)
            try await Task.sleep(for: .seconds(DropFrames.window))
            guard model.long[2].items.map(\.id) == order else { throw RunFailure("a move without the library went wrong") }
            work.append(Turn.mostWork(in: recorder.watch.turns, from: start, to: start + DropFrames.window) * 1000)
        }
        try scroll(to: 0)
        model.way = .library
        try await recorder.stillness(0.35)
        return (opening, work)
    }

    /// For `--check groups`: so many drops and one cancel, each closing the group of 500 that the held item had opened
    /// and that was scrolled past, and one cancel with that group in view.
    /// In a window of its own, which is closed again.
    func closings(drops: Int) async throws -> [DropRecord] {
        let look = DemoLook(hasSecondList: false, hasPulse: false, foldsGroups: true)
        let model = DemoModel(lists: Self.closingLists(), way: .library, markedItem: item, look: look)
        let stage = try await begin(model, openAfter: .milliseconds(300))
        var records: [DropRecord] = []
        for number in 1...drops + 2 {
            records.append(try await close(number, isCancel: number > drops, isInView: number > drops + 1, model: model, recorder: stage.recorder, hand: stage.hand).record)
        }
        await stage.recorder.stop()
        window?.orderOut(nil)
        window?.contentView = nil
        return records
    }

    /// - Returns: what of STANDARDS.md the run does not prove. Empty: all limits are met.
    func runClosing() async throws -> [String] {
        let model = DemoModel(lists: Self.closingLists(), way: .library, markedItem: item, look: DemoLook(hasSecondList: false, foldsGroups: true))
        let stage = try await begin(model, openAfter: .milliseconds(300)), recorder = stage.recorder, hand = stage.hand
        let looks = recorder.eye.looks.count { $0 > CACurrentMediaTime() - 0.3 }
        let hasBeat = recorder.eye.isBeating && Double(looks) >= 0.2 * Double(recorder.framesPerSecond)
        print("the strip at the edge \(hasBeat ? "is" : "is not") seen: \(looks) looks in 0.3 s")
        var openings: [Double] = [], number = 0, records: [DropRecord] = []
        print("closing: \(options.drops) drops with the pulse, \(options.drops) without it, and \(min(options.drops, Self.cancels)) cancels, which have none")
        // Half before the drops and half after them, as `run()` does.
        let half = max(1, options.drops / 2)
        var plain = try await plainClosings(half, model: model, recorder: recorder)
        for (isCancel, hasPulse, wanted) in [(false, true, options.drops), (false, false, options.drops), (true, false, min(options.drops, Self.cancels))] {
            print("\(isCancel ? "cancels" : "drops") that close 500 rows above\(isCancel ? "" : hasPulse ? ", with the pulse" : ", with the pulse turned off"):")
            model.look.hasPulse = hasPulse
            try await recorder.stillness(0.35)
            var series: [DropRecord] = []
            while DropSummary.needsAnother(after: series, wanted: wanted, spare: Self.spareDrops) {
                number += 1
                let one = try await close(number, isCancel: isCancel, model: model, recorder: recorder, hand: hand)
                print(one.record.line)
                series.append(one.record)
                records.append(one.record)
                openings.append(one.opening)
            }
        }
        if options.drops > half {
            let more = try await plainClosings(options.drops - half, model: model, recorder: recorder)
            plain = (plain.opening + more.opening, plain.closing + more.closing)
        }
        let summary = DropSummary(records, conditions: RunConditions(
            way: options.way.rawValue, items: model.lists.itemCount, heights: options.heights.rawValue, mouse: options.mouse.rawValue,
            isRelease: RunConditions.isReleaseBuild, framesPerSecond: recorder.framesPerSecond,
            isMotionReduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, hasBeat: hasBeat
        ), plainMoves: plain.closing)
        // Opening is work while the item is held, with the limit of that, on a line of its own: the other is of pointer moves.
        let opened = (title: "Most work in the turn that opens the group (ms)", middle: DropSummary.middle(openings) ?? 0, worst: openings.max() ?? 0)
        let limit = Metric.heldWork.limit ?? (0, 0), isMissed = opened.middle > limit.middle || opened.worst > limit.worst
        let width = Metric.allCases.map(\.title.count).max() ?? 0
        func cell(_ text: String, _ width: Int) -> String { String(repeating: " ", count: max(0, width - text.count)) + text }
        let values = [cell(DropRecord.short(opened.middle), 8), cell(DropRecord.short(opened.worst), 8), cell("\(openings.count)", 6)].joined()
        let limits = "limit \(DropRecord.short(limit.middle)) / \(DropRecord.short(limit.worst))"
        print("\nclosing:\n\(summary.text)")
        print("\(opened.title)\(String(repeating: " ", count: max(0, width - opened.title.count)))\(values)  \(limits)\(isMissed ? " MISSED" : " met")")
        // A cancel is no drop: its timed numbers are only shown.
        for metric in [Metric.dropWork, .lateFrames] {
            let values = records.filter(\.isCancel).compactMap { $0.values[metric] }
            print("cancels, \(metric.title): \(DropRecord.short(DropSummary.middle(values) ?? 0)) / \(DropRecord.short(values.max() ?? 0))")
        }
        var shortfalls = summary.shortfalls()
        await recorder.stop()
        print("The same group opened without the library: \(DropRecord.short(DropSummary.middle(plain.opening) ?? 0)) / \(DropRecord.short(plain.opening.max() ?? 0)) ms")
        if isMissed {
            shortfalls.append("\(opened.title): \(DropRecord.short(opened.middle)) / \(DropRecord.short(opened.worst)), \(limits), MISSED")
        }
        print(DropSummary.text(for: shortfalls))
        return shortfalls
    }
}
