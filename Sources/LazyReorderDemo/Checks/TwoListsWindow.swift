import AppKit

/// Two lists side by side in one window, and what is seen in both at once. All points are counted from the top left corner.
final class TwoListsWindow {
    nonisolated static let size = CGSize(width: 820, height: 640)
    nonisolated static let sides = ["the left list", "the right list"]
    let list: DemoListWindow
    /// Where the lists are seen, from the left.
    let frames: [CGRect]
    /// What was drawn in the turn in which the app was told of the last move.
    private(set) var firstFrameAfterDrop: TwoListsSnapshot?
    /// How far the lists were scrolled when the app was told of the last move.
    private(set) var scrollOffsetsAtMove: [CGFloat] = [0, 0]
    /// The same in the last frame that was recorded before that. `nil`: none was.
    private(set) var lastRecordedScrollOffsets: [CGFloat]?
    private var isRecording = false
    private(set) var recordedSnapshots: [TwoListsSnapshot] = []
    private var waiting: CheckedContinuation<TwoListsSnapshot?, Never>?

    init(_ list: DemoListWindow) {
        self.list = list
        frames = list.scrollViews.map { list.frame(of: $0) }
        list.turnEnded = { [weak self] in self?.turnEnded() }
        list.model.didMove = { [weak self] in if let self { (scrollOffsetsAtMove, lastRecordedScrollOffsets) = (scrollOffsets, isRecording ? recordedSnapshots.last?.scrollOffsets : nil) } }
    }

    var scrollOffsets: [CGFloat] { list.scrollViews.map { $0.contentView.bounds.minY } }

    func startRecording() { (isRecording, recordedSnapshots) = (true, []) }
    func stopRecording() -> [TwoListsSnapshot] { isRecording = false; return recordedSnapshots }
    func forgetFirstFrameAfterDrop() { list.model.movesSinceReset = []; firstFrameAfterDrop = nil }

    private func turnEnded() {
        let isFirstFrameDue = firstFrameAfterDrop == nil && !list.model.movesSinceReset.isEmpty
        guard isRecording || isFirstFrameDue || waiting != nil else { return }
        let snapshot = takeSnapshot()
        if isFirstFrameDue { firstFrameAfterDrop = snapshot }
        if isRecording, let snapshot { recordedSnapshots.append(snapshot) }
        waiting?.resume(returning: snapshot)
        waiting = nil
    }

    struct TwoListsSnapshot: Sendable {
        let scrollOffsets: [CGFloat]
        /// The marked item as it is, in its row or at the pointer.
        let marked: CGRect?
        /// How much of that is painted, from 0 to 1.
        let paintedFraction: Double
        /// For each list from the left.
        let dimmed: [CGRect?], lines: [CGRect?], emptyGroupBackgrounds: [CGRect?]

        var words: String {
            func words(_ all: [CGRect?]) -> String { all.map { $0.map(self.words) ?? "none" }.joined(separator: " | ") }
            return "item \(marked.map(self.words) ?? "none"), dimmed \(words(dimmed)), line \(words(lines)), background \(words(emptyGroupBackgrounds)), scrolled \(scrollOffsets.map { "\(Int($0))" }.joined(separator: " | "))"
        }
        private func words(_ frame: CGRect) -> String { "\(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))" }
    }

    /// What is seen at the end of the next turn.
    func snapshotAfterNextTurn() async throws -> TwoListsSnapshot {
        let snapshot: TwoListsSnapshot? = await withCheckedContinuation { done in
            waiting = done
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        guard let snapshot else { throw RunFailure("the window can't be read") }
        return snapshot
    }

    /// Takes snapshots until one is right: a movement is only put in the queue of the app, so it may come later.
    /// - Returns: the last one, also when it was not right within the limit.
    func snapshot(limit: Double = 2, until isRight: (TwoListsSnapshot) -> Bool) async throws -> TwoListsSnapshot {
        let end = CACurrentMediaTime() + limit
        var snapshot = try await snapshotAfterNextTurn()
        while !isRight(snapshot), CACurrentMediaTime() < end {
            try await Task.sleep(for: .milliseconds(5))
            snapshot = try await snapshotAfterNextTurn()
        }
        return snapshot
    }

    /// Whether a held picture has its full size, less what lies outside of the window.
    func isWhole(_ snapshot: TwoListsSnapshot, size: CGSize) -> Bool {
        guard let seen = snapshot.marked else { return false }
        let width = min(size.width, Self.size.width - seen.minX), height = min(size.height, Self.size.height - seen.minY)
        // The text lies over it, and the line may over its first or last three points.
        return abs(seen.width - width) <= 2 && (height - 3...height + 1).contains(seen.height) && snapshot.paintedFraction > 0.85
    }

    private struct Box {
        private(set) var count = 0
        private var left = Int.max, top = Int.max, right = -1, bottom = -1
        mutating func add(_ x: Int, _ y: Int) {
            count += 1
            if x < left { left = x }
            if x > right { right = x }
            if y < top { top = y }
            if y > bottom { bottom = y }
        }
        var frame: CGRect? { count == 0 ? nil : CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1) }
    }

    private func takeSnapshot() -> TwoListsSnapshot? {
        let view = list.view, width = Int(view.bounds.width), height = Int(view.bounds.height)
        guard let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32
        ) else { return nil }
        picture.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: picture)
        guard let data = picture.bitmapData else { return nil }
        let border = Int(frames[1].minX.rounded(.down))
        var marked = Box(), dimmed = [Box(), Box()], lines = [Box(), Box()], emptyGroupBackgrounds = [Box(), Box()], inside = 0
        // Every line and every column is looked at, but not each point: the edges are exact, and a turn stays short.
        var y = 0
        while y < height {
            var x = y % 4 == 0 ? 0 : (4 - y % 4)
            let step = y % 8 == 0 ? 1 : 4
            while x < width {
                let pixel = (y * width + x) * 4, red = Int(data[pixel]), green = Int(data[pixel + 1]), blue = Int(data[pixel + 2])
                let mark = min(red, blue) - green, tint = green - max(red, blue), side = x < border ? 0 : 1
                if mark >= 180 { marked.add(x, y); if step == 4 { inside += 1 } } else if mark > 60 { dimmed[side].add(x, y) } else if tint > 90 { lines[side].add(x, y) } else if tint >= 29 { emptyGroupBackgrounds[side].add(x, y) }
                x += step
            }
            y += 1
        }
        // A smooth edge of a letter or a line has a few points of another color.
        func frame(_ box: Box, atLeast count: Int) -> CGRect? { box.count >= count ? box.frame : nil }
        let frame = frame(marked, atLeast: 40), all = frame.map { Double($0.width * $0.height) * 7 / 8 / 4 } ?? 1
        return TwoListsSnapshot(
            scrollOffsets: scrollOffsets, marked: frame, paintedFraction: min(1, Double(inside) / all),
            dimmed: dimmed.map { self.frameIfTall($0, 5) }, lines: lines.map { $0.count >= 20 ? $0.frame : nil }, emptyGroupBackgrounds: emptyGroupBackgrounds.map { self.frameIfTall($0, 5) }
        )
    }

    /// Only something that has a height: not the edge of a line.
    private func frameIfTall(_ box: Box, _ height: CGFloat) -> CGRect? { box.count >= 100 ? box.frame.flatMap { $0.height >= height ? $0 : nil } : nil }
}
