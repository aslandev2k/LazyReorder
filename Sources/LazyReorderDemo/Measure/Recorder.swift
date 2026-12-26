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
    /// The columns from the left a ripple can reach. 0: there is none, or it is not known where.
    private let ripple: Int
    let watch = MainThreadWatch()
    private(set) var framesPerSecond = 0
    private var pressed = 0.0
    private var release = 0.0
    private var old: [PixelRange] = []

    /// - Parameters:
    ///   - hasBeat: whether a `Beat` is in the picture.
    ///   - isOwnOnly: whether only this app's windows are recorded. The system draws its drag in another app's.
    init(model: DemoModel, ripple: Int = 0, hasBeat: Bool = false, isOwnOnly: Bool = false) {
        self.model = model
        self.ripple = ripple
        eye = ScreenEye(ripple: ripple, beat: hasBeat ? Beat.width : 0, isOwnOnly: isOwnOnly)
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
        watch.start(on: screen)
        model.built.isRecording = true
    }

    func stop() async {
        model.built.isRecording = false
        watch.stop()
        await eye.stop()
    }

    /// Starts a new recording with the press of the button.
    /// - Parameter time: when the button went down. What came before is forgotten.
    func press(at time: Double = CACurrentMediaTime()) {
        eye.clear(before: time)
        watch.clear(before: time)
        model.calls.removeAll { $0.at < time }
        model.built.clear(before: time)
        old = (eye.frames.last { $0.at <= time } ?? eye.last)?.content.marked ?? []
        pressed = time
    }

    /// - Parameter time: when the button went up. Not when it was noticed: the drop's own work may lie in between.
    func letGo(at time: Double = CACurrentMediaTime()) { release = time }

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

    /// Call it after `finish`.
    /// - Parameter flaw: why the drop is to be left out of the summary.
    func record(number: Int, aim: Aim? = nil, flaw: String? = nil) -> DropRecord {
        let item = model.calls.first?.item ?? model.markedItem
        let lists = model.lists
        let place = item.flatMap { lists.place(of: $0) }
        let rows = place.map { lists[keyPath: $0.list][$0.group].items } ?? []
        return DropRecord(number: number, wanted: aim?.index, landed: place?.index ?? -1, raw: .init(
            pressed: pressed, release: release, framePeriod: 1 / Double(max(1, framesPerSecond)),
            frames: eye.frames, looks: eye.looks, until: CACurrentMediaTime(),
            old: item == model.markedItem ? old : [], place: self.place(isRun: aim != nil),
            turns: watch.turns, ticks: watch.ticks, calls: model.calls,
            builtRows: model.built.inList.highest, keptRows: model.built.kept.highest, evaluations: model.built.evaluations, hasRipple: model.way == .library, isRippleKnown: ripple > 0,
            order: rows.prefix(Self.orderLength).map(\.id), expectedOrder: aim?.order, flaw: flaw
        ))
    }
}
