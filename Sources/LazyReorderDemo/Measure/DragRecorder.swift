import AppKit

/// Notes everything about the drags in one window: the picture, the main thread and the app's moves.
final class DragRecorder {
    /// What a run knows of a drop and a drag by hand does not.
    struct Aim {
        /// The place in the group.
        let index: Int
        /// The first items of the group, as they should be after the drop.
        let order: [Int]
    }

    static let orderLength = 30

    let model: DemoModel
    let screenWatch: ScreenWatch
    /// Looks at the whole screen meanwhile, only to tell where a late change comes from. No number is made of it.
    let wholeScreenWatch: ScreenWatch?
    private let coveringWindowWatch = CoveringWindowWatch()
    let mainThreadWatch = MainThreadWatch()
    private(set) var framesPerSecond = 0
    private var pressTime = 0.0
    private var releaseTime = 0.0
    private var rangesBeforePress: [PixelRange] = []
    /// Where the item belongs after a drop, for a run whose list does not stand at its start, or that drops in the other list. Not given: by the heights.
    var expected: PixelRange?

    /// - Parameters:
    ///   - hasFrameRateStrip: whether a `FrameRateStrip` is in the picture.
    ///   - part: whose windows the numbers are made of.
    ///   - hasWholeScreenWatch: whether the whole screen is recorded too, see `lateChanges`.
    init(model: DemoModel, hasFrameRateStrip: Bool = false, part: ScreenPart = .everything, hasWholeScreenWatch: Bool = false) {
        self.model = model
        model.mark = .apartFromAccent
        let excludedEdgeWidth = hasFrameRateStrip ? FrameRateStrip.excludedEdgeWidth : 0
        screenWatch = ScreenWatch(excludedEdgeWidth: excludedEdgeWidth, part: part, mark: model.mark, listAxis: model.look.listAxis)
        wholeScreenWatch = hasWholeScreenWatch ? ScreenWatch(excludedEdgeWidth: excludedEdgeWidth, part: .everything, mark: model.mark, listAxis: model.look.listAxis) : nil
    }

    /// Starts to look at the part of the screen the view covers.
    func start(_ view: NSView) async throws {
        guard ScreenWatch.isAllowed else { throw RunFailure("no permission to record the screen (System Settings, Privacy & Security)") }
        guard let window = view.window, let screen = window.screen,
              let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { throw RunFailure("the window is on no screen") }
        framesPerSecond = screen.maximumFramesPerSecond
        let place = window.convertToScreen(view.convert(view.bounds, to: nil))
        let area = CGRect(x: place.minX - screen.frame.minX, y: screen.frame.maxY - place.maxY, width: place.width, height: place.height)
        try await screenWatch.start(area, on: display)
        if let wholeScreenWatch {
            try await wholeScreenWatch.start(area, on: display)
            coveringWindowWatch.start(over: window)
        }
        mainThreadWatch.start(on: screen)
        model.built.isRecording = true
    }

    func stop() async {
        model.built.isRecording = false
        mainThreadWatch.stop()
        coveringWindowWatch.stop()
        await screenWatch.stop()
        await wholeScreenWatch?.stop()
    }

    /// Stops the strip at the edge: from now on a picture that is the same counts as seen, by either watch.
    func stopFrameRateStrip() {
        FrameRateStripView.stop()
        screenWatch.stopFrameRateStrip()
        wholeScreenWatch?.stopFrameRateStrip()
    }

    /// Starts a new recording with the press of the button.
    /// - Parameter time: when the button went down. What came before is forgotten.
    func markPress(at time: Double = CACurrentMediaTime()) {
        screenWatch.clear(before: time)
        wholeScreenWatch?.clear(before: time)
        coveringWindowWatch.clear(before: time)
        mainThreadWatch.clear(before: time)
        model.movesSinceReset.removeAll { $0.time < time }
        model.built.clear(before: time)
        rangesBeforePress = (screenWatch.frames.last { $0.time <= time } ?? screenWatch.last)?.content.marked ?? []
        pressTime = time
    }

    /// The work while the item is held counts from here on: what was done until now is not the drag's.
    func countHeld(from time: Double = CACurrentMediaTime()) { pressTime = time }

    /// - Parameter time: when the button went up. Not when it was noticed: the drop's own work may lie in between.
    func markRelease(at time: Double = CACurrentMediaTime()) { releaseTime = time }

    /// Whether a drop is to show a pulse now.
    private var hasPulse: Bool {
        Self.hasPulse(provider: model.provider, look: model.look, isMotionReduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    nonisolated static func hasPulse(provider: ReorderProvider, look: DemoLook, isMotionReduced: Bool) -> Bool {
        provider == .library && look.hasPulse && !isMotionReduced
    }

    /// Whether the marked item has left its place since it was pressed.
    var hasMovedMark: Bool { !rangesBeforePress.isEmpty && screenWatch.last?.content.marked != rangesBeforePress }

    /// Waits until 0.5 s have gone by since the release, the drop is over and nothing changes any more.
    ///
    /// A picture that stands still is not enough: the system's drop stands still at the pointer
    /// before it lands.
    /// - Parameter isRun: whether it is known where the item belongs, see `place(isRun:)`.
    func waitUntilDropIsOver(isRun: Bool) async throws {
        // The last pictures come a little after they were shown.
        try await RunApp.wait("the recording is over", limit: 2) { CACurrentMediaTime() - releaseTime >= DropFrames.observedSeconds + 0.12 }
        try await RunApp.wait("the system ends the drag", limit: 3) { !model.isHeld }
        if isRun, let place = place(isRun: true) {
            // Never there: the record says so, with the time it was waited for.
            let end = CACurrentMediaTime() + 3
            while CACurrentMediaTime() < end, !DropFrames.shows(screenWatch.last?.content.marked ?? [], at: place) {
                try await Task.sleep(for: .milliseconds(5))
            }
        }
        try await waitForStillPicture(seconds: 0.35, since: max(releaseTime, model.lastReleaseTime))
    }

    /// Where the item belongs in the picture now. None when that can't be told.
    ///
    /// A run that gives no `expected` drags in the first group, with the list at its start. There the place follows from the heights.
    private func place(isRun: Bool) -> PixelRange? {
        if !model.movesSinceReset.contains(where: \.didChangeOrder) { return rangesBeforePress.first }
        if let expected { return expected }
        let lists = model.lists
        guard isRun, let item = model.movesSinceReset.first?.item, let place = lists.place(of: item),
              place.list == \DemoLists.firstList, place.group == 0, place.index < 60
        else { return nil }
        let heights = lists.firstList[0].items.prefix(60).map(\.height)
        let slot = DropPlan(heights: heights, heading: DemoGroup.headingLength(along: model.look.listAxis)).slot(from: place.index, to: place.index)
        return PixelRange(top: Int(slot.lowerBound), bottom: Int(slot.upperBound) - 1)
    }

    /// Waits until nothing has changed for a while.
    /// - Parameter from: the earliest time that counts.
    func waitForStillPicture(seconds: Double, since from: Double = CACurrentMediaTime()) async throws {
        try await RunApp.wait("the picture stands still for \(seconds) s", limit: 3) {
            screenWatch.problem != nil || CACurrentMediaTime() - max(from, screenWatch.changedAt) >= seconds
        }
        if let problem = screenWatch.problem { throw RunFailure("the screen is no longer recorded: \(problem)") }
    }

    /// What changed in the picture of the last drop too late, and where it came from. Call it after `waitUntilDropIsOver`.
    /// None: the whole screen is not recorded, or the drop has a pulse.
    func lateChanges() async throws -> LateChanges? {
        guard let wholeScreenWatch, !hasPulse else { return nil }
        // The last pictures come a little after they were shown. If they never come, those frames count as not seen.
        let ended = CACurrentMediaTime()
        while CACurrentMediaTime() < ended + 0.25, min(screenWatch.captureTimes.last ?? 0, wholeScreenWatch.captureTimes.last ?? 0) < ended { try await Task.sleep(for: .milliseconds(5)) }
        if let problem = wholeScreenWatch.problem { throw RunFailure("the whole screen is no longer recorded: \(problem)") }
        func recording(_ watch: ScreenWatch) -> LateChanges.Recording {
            .init(frames: watch.frames, captureTimes: (watch.captureTimes + repeatedFrameTimes(seenBy: watch)).sorted())
        }
        return LateChanges(
            own: recording(screenWatch), whole: recording(wholeScreenWatch),
            release: releaseTime, ended: ended, period: 1 / Double(max(1, framesPerSecond)), coveringApps: coveringWindowWatch.notes
        )
    }

    private func repeatedFrameTimes(seenBy watch: ScreenWatch) -> [Double] {
        DropFrames.repeatedFrameTimes(in: watch.captures, period: 1 / Double(max(1, framesPerSecond)))
    }

    /// The press this recording began with. Call it after `waitUntilDropIsOver`.
    func firstPress(_ record: DropRecord, heights: DemoHeights, neededClick: Bool) -> FirstPress {
        FirstPress(
            turns: mainThreadWatch.turns, pressed: pressTime, release: releaseTime, record: record, heights: heights,
            isReleaseBuild: RunConditions.isReleaseBuild, framesPerSecond: framesPerSecond, neededClick: neededClick
        )
    }

    /// Call it after `waitUntilDropIsOver`.
    /// - Parameters:
    ///   - flaw: why the drop is to be left out of the summary.
    ///   - isCancel: the drag was meant to end with no move.
    func makeDropRecord(number: Int, aim: Aim? = nil, flaw: String? = nil, isCancel: Bool = false) -> DropRecord {
        let item = model.movesSinceReset.first?.item ?? model.markedItem
        let lists = model.lists
        let place = item.flatMap { lists.place(of: $0) }
        let rows = place.map { lists[keyPath: $0.list][$0.group].items } ?? []
        return DropRecord(number: number, wantedIndex: aim?.index, landedIndex: place?.index ?? -1, raw: .init(
            pressed: pressTime, release: releaseTime, framePeriod: 1 / Double(max(1, framesPerSecond)),
            frames: screenWatch.frames, captureTimes: screenWatch.captureTimes, repeatedFrameTimes: repeatedFrameTimes(seenBy: screenWatch), recordingEnd: CACurrentMediaTime(),
            rangesBeforePress: item == model.markedItem ? rangesBeforePress : [], place: self.place(isRun: aim != nil),
            turns: mainThreadWatch.turns, ticks: mainThreadWatch.ticks, moves: model.movesSinceReset,
            builtRows: model.built.inList.highest, keptRows: model.built.inMemory.highest, evaluations: model.built.evaluations, hasPulse: hasPulse,
            order: rows.prefix(Self.orderLength).map(\.id), expectedOrder: aim?.order, flaw: flaw, isCancel: isCancel
        ))
    }
}
