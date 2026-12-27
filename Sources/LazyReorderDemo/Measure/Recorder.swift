import AppKit

/// Notes everything about the drags in one window: the picture, the main thread and the app's moves.
final class Recorder {
    /// What a run knows of a drop and a drag by hand does not.
    struct Aim {
        /// The place in the group.
        let index: Int
        /// The first items of the group, as they should be after the drop.
        let order: [Int]
    }

    static let orderLength = 30

    let model: DemoModel
    let eye: ScreenEye
    /// Looks at the whole screen meanwhile, only to tell where a late change comes from. No number is made of it.
    let wholeEye: ScreenEye?
    private let above = AboveWatch()
    let watch = MainThreadWatch()
    private(set) var framesPerSecond = 0
    private var pressed = 0.0
    private var release = 0.0
    private var old: [PixelRange] = []
    /// Where the item belongs after a drop, for a run whose list does not stand at its start. Not given: by the heights.
    var expected: PixelRange?

    /// - Parameters:
    ///   - hasBeat: whether a `Beat` is in the picture.
    ///   - part: whose windows the numbers are made of.
    ///   - hasWholeEye: whether the whole screen is recorded too, see `lateChanges`.
    init(model: DemoModel, hasBeat: Bool = false, part: ScreenPart = .everything, hasWholeEye: Bool = false) {
        self.model = model
        model.mark = .apartFromAccent
        let beat = hasBeat ? Beat.width : 0
        eye = ScreenEye(beat: beat, part: part, mark: model.mark)
        wholeEye = hasWholeEye ? ScreenEye(beat: beat, part: .everything, mark: model.mark) : nil
    }

    /// Starts to look at the part of the screen the view covers.
    func start(_ view: NSView) async throws {
        guard ScreenEye.isAllowed else { throw RunFailure("no permission to record the screen (System Settings, Privacy & Security)") }
        guard let window = view.window, let screen = window.screen,
              let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        else { throw RunFailure("the window is on no screen") }
        framesPerSecond = screen.maximumFramesPerSecond
        let place = window.convertToScreen(view.convert(view.bounds, to: nil))
        let area = CGRect(x: place.minX - screen.frame.minX, y: screen.frame.maxY - place.maxY, width: place.width, height: place.height)
        try await eye.start(area, on: display)
        if let wholeEye {
            try await wholeEye.start(area, on: display)
            above.start(over: window)
        }
        watch.start(on: screen)
        model.built.isRecording = true
    }

    func stop() async {
        model.built.isRecording = false
        watch.stop()
        above.stop()
        await eye.stop()
        await wholeEye?.stop()
    }

    /// Stops the strip at the edge: from now on a picture that is the same counts as seen, by either eye.
    func stopBeat() {
        BeatView.stop()
        eye.stopBeat()
        wholeEye?.stopBeat()
    }

    /// Starts a new recording with the press of the button.
    /// - Parameter time: when the button went down. What came before is forgotten.
    func press(at time: Double = CACurrentMediaTime()) {
        eye.clear(before: time)
        wholeEye?.clear(before: time)
        above.clear(before: time)
        watch.clear(before: time)
        model.calls.removeAll { $0.at < time }
        model.built.clear(before: time)
        old = (eye.frames.last { $0.at <= time } ?? eye.last)?.content.marked ?? []
        pressed = time
    }

    /// The work while the item is held counts from here on: what was done until now is not the drag's.
    func countHeld(from time: Double = CACurrentMediaTime()) { pressed = time }

    /// - Parameter time: when the button went up. Not when it was noticed: the drop's own work may lie in between.
    func letGo(at time: Double = CACurrentMediaTime()) { release = time }

    /// Whether a drop is to show a pulse now.
    private var hasPulse: Bool {
        Self.hasPulse(way: model.way, look: model.look, isMotionReduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    nonisolated static func hasPulse(way: DragWay, look: DemoLook, isMotionReduced: Bool) -> Bool {
        way == .library && look.hasPulse && !isMotionReduced
    }

    /// Whether the marked item has left its place since it was pressed.
    var hasMovedMark: Bool { !old.isEmpty && eye.last?.content.marked != old }

    /// Waits until 0.5 s have gone by since the release, the drop is over and nothing changes any more.
    ///
    /// A picture that stands still is not enough: the system's drop stands still at the pointer
    /// before it lands.
    /// - Parameter isRun: whether it is known where the item belongs, see `place`.
    func finish(isRun: Bool) async throws {
        // The last pictures come a little after they were shown.
        try await RunApp.wait("the recording is over", limit: 2) { CACurrentMediaTime() - release >= DropFrames.window + 0.12 }
        try await RunApp.wait("the system ends the drag", limit: 3) { !model.isHeld }
        if isRun, let place = place(isRun: true) {
            // Never there: the record says so, with the time it was waited for.
            let end = CACurrentMediaTime() + 3
            while CACurrentMediaTime() < end, !DropFrames.shows(eye.last?.content.marked ?? [], at: place) {
                try await Task.sleep(for: .milliseconds(5))
            }
        }
        try await stillness(0.35, since: max(release, model.endedAt))
    }

    /// Where the item belongs in the picture now. None when that can't be told.
    ///
    /// A run drags in the first group, with the list at its start. There the place follows from the heights.
    private func place(isRun: Bool) -> PixelRange? {
        if !model.calls.contains(where: \.changed) { return old.first }
        if let expected { return expected }
        let lists = model.lists
        guard isRun, let item = model.calls.first?.item, let place = lists.place(of: item),
              place.list == \DemoLists.long, place.group == 0, place.index < 60
        else { return nil }
        let heights = lists.long[0].items.prefix(60).map(\.height)
        let slot = DropPlan(heights: heights, heading: DemoGroup.headingHeight).slot(from: place.index, to: place.index)
        return PixelRange(top: Int(slot.lowerBound), bottom: Int(slot.upperBound) - 1)
    }

    /// Waits until nothing has changed for a while.
    /// - Parameter from: the earliest time that counts.
    func stillness(_ seconds: Double, since from: Double = CACurrentMediaTime()) async throws {
        try await RunApp.wait("the picture stands still for \(seconds) s", limit: 3) {
            eye.problem != nil || CACurrentMediaTime() - max(from, eye.changedAt) >= seconds
        }
        if let problem = eye.problem { throw RunFailure("the screen is no longer recorded: \(problem)") }
    }

    /// What changed in the picture of the last drop too late, and where it came from. Call it after `finish`.
    /// None: the whole screen is not recorded, or the drop has a pulse.
    func lateChanges() async throws -> LateChanges? {
        guard let wholeEye, !hasPulse else { return nil }
        // The last pictures come a little after they were shown. If they never come, those frames count as not seen.
        let ended = CACurrentMediaTime()
        while CACurrentMediaTime() < ended + 0.25, min(eye.looks.last ?? 0, wholeEye.looks.last ?? 0) < ended { try await Task.sleep(for: .milliseconds(5)) }
        if let problem = wholeEye.problem { throw RunFailure("the whole screen is no longer recorded: \(problem)") }
        return LateChanges(
            own: .init(frames: eye.frames, looks: eye.looks), whole: .init(frames: wholeEye.frames, looks: wholeEye.looks),
            release: release, ended: ended, period: 1 / Double(max(1, framesPerSecond)), above: above.notes
        )
    }

    /// The press this recording began with. Call it after `finish`.
    func firstPress(_ record: DropRecord, heights: DemoHeights, isClicked: Bool) -> FirstPress {
        FirstPress(
            turns: watch.turns, pressed: pressed, release: release, record: record, heights: heights,
            isRelease: RunConditions.isReleaseBuild, framesPerSecond: framesPerSecond, isClicked: isClicked
        )
    }

    /// Call it after `finish`.
    /// - Parameters:
    ///   - flaw: why the drop is to be left out of the summary.
    ///   - isCancel: the drag was meant to end with no move.
    func record(number: Int, aim: Aim? = nil, flaw: String? = nil, isCancel: Bool = false) -> DropRecord {
        let item = model.calls.first?.item ?? model.markedItem
        let lists = model.lists
        let place = item.flatMap { lists.place(of: $0) }
        let rows = place.map { lists[keyPath: $0.list][$0.group].items } ?? []
        return DropRecord(number: number, wanted: aim?.index, landed: place?.index ?? -1, raw: .init(
            pressed: pressed, release: release, framePeriod: 1 / Double(max(1, framesPerSecond)),
            frames: eye.frames, looks: eye.looks, until: CACurrentMediaTime(),
            old: item == model.markedItem ? old : [], place: self.place(isRun: aim != nil),
            turns: watch.turns, ticks: watch.ticks, calls: model.calls,
            builtRows: model.built.inList.highest, keptRows: model.built.kept.highest, evaluations: model.built.evaluations, hasPulse: hasPulse,
            order: rows.prefix(Self.orderLength).map(\.id), expectedOrder: aim?.order, flaw: flaw, isCancel: isCancel
        ))
    }
}
