/// A picture of the screen, taken when something on it had changed.
nonisolated struct ScreenFrame: Equatable, Sendable {
    /// When it was shown, in seconds of the media clock.
    let time: Double
    let content: FrameContent
}

/// Where the dropped item is in one frame.
nonisolated enum ItemPlace: String, Codable, Sendable {
    /// In its new place.
    case landed
    /// Still, or again, where it was before the drag.
    case old
    case missing
    case twice
    /// Row and picture just as at the release: nothing has been drawn since, the item is still seen as held.
    /// Only until the first frame that shows anything else of it. Counted on its own, never left out.
    case held
    /// Anywhere else: at the pointer, or on its way.
    case between
}

/// One frame after a release.
nonisolated struct FrameNote: Codable, Equatable, Sendable {
    /// Milliseconds after the release.
    let msAfterRelease: Double
    /// None when another item than the marked one is dragged: its place is not known.
    let place: ItemPlace?
    /// First row of pixels of the item. None when it is missing.
    let top: Int?
    /// The picture is neither the one that was held at the release nor the last one.
    var isNeitherHeldNorFinal = false

    /// The keys of the file a run writes stay as they are, whatever the names here.
    private enum CodingKeys: String, CodingKey {
        case place, top
        case msAfterRelease = "ms"
        case isNeitherHeldNorFinal = "isThird"
    }
}

/// What the pictures show from a release on.
nonisolated struct DropFrames: Equatable, Sendable {
    /// Every frame up to 0.5 s after the release.
    let notes: [FrameNote]
    /// Milliseconds until the item no longer changed its place, also when that took longer than 0.5 s.
    let itemStill: Double
    /// Milliseconds until nothing in the picture changed any more, a pulse too, also when that took longer.
    let allStill: Double
    /// Whether the last picture shows the item where the app has it. None when that is not known.
    let isInPlace: Bool?

    func count(_ place: ItemPlace) -> Int { notes.count { $0.place == place } }

    static let observedSeconds = 0.5
    /// Edges between two pixels move by one.
    private static let tolerance = 1

    /// - Parameters:
    ///   - frames: every frame of the drag, oldest first, also those before the release, and on until
    ///     the picture stood still: a wait that is longer than 0.5 s must not look like none.
    ///   - rangesBeforePress: where the marked item was before it was pressed. Empty when another item is dragged.
    ///   - place: where the item belongs after the drop. None: not known, then the last picture tells.
    init(frames: [ScreenFrame], release: Double, rangesBeforePress: [PixelRange], place: PixelRange?) {
        let atRelease = frames.last { $0.time < release }
        let after = frames.filter { $0.time >= release }
        let shown = (atRelease.map { [$0] } ?? []) + after
        let final = shown.last?.content
        let target = place.map { [$0] } ?? final?.marked ?? []

        // Later the same picture is a mistake: it came back.
        var isHeld = atRelease != nil
        notes = after.filter { $0.time <= release + Self.observedSeconds }.map { frame in
            isHeld = isHeld && frame.content.marked == atRelease?.content.marked
            let seen = Self.place(of: frame.content.marked, target: target, rangesBeforePress: rangesBeforePress, isTargetKnown: place != nil)
            return FrameNote(
                msAfterRelease: (frame.time - release) * 1000,
                place: rangesBeforePress.isEmpty ? nil : isHeld && seen == .twice ? .held : seen,
                top: rangesBeforePress.isEmpty ? nil : frame.content.marked.first?.top,
                isNeitherHeldNorFinal: frame.content.fingerprint != atRelease?.content.fingerprint && frame.content.fingerprint != final?.fingerprint
            )
        }
        // The frame after the last one that differs from the end. The picture on screen at the release counts as 0 ms.
        func still(_ isFinal: (ScreenFrame) -> Bool) -> Double {
            guard let last = shown.lastIndex(where: { !isFinal($0) }), last + 1 < shown.count else { return 0 }
            return max(0, (shown[last + 1].time - release) * 1000)
        }
        itemStill = still { Self.same($0.content.marked, final?.marked ?? []) }
        allStill = still { $0.content.fingerprint == final?.fingerprint }
        isInPlace = place.map { Self.same(final?.marked ?? [], [$0]) }
    }

    /// How many frames of the display nobody looked at. What they showed is not known.
    /// - Parameter captureTimes: every time the screen was looked at, oldest first.
    static func unseen(captureTimes: [Double], from: Double, to: Double, period: Double) -> Int {
        var times = captureTimes.filter { $0 >= from && $0 <= to }
        times.insert(captureTimes.last { $0 < from } ?? from, at: 0)
        times.append(captureTimes.first { $0 > to } ?? to)
        return zip(times, times.dropFirst()).reduce(0) { $0 + max(0, Int((($1.1 - $1.0) / period).rounded()) - 1) }
    }

    private static func place(of marked: [PixelRange], target: [PixelRange], rangesBeforePress: [PixelRange], isTargetKnown: Bool) -> ItemPlace {
        if marked.isEmpty { return .missing }
        if marked.count > 1 || marked[0].height > (rangesBeforePress.first?.height ?? 0) + 2 * tolerance { return .twice }
        // Guessed from the last picture, the target can be the old place: an item that jumped back there.
        if same(marked, rangesBeforePress), !(isTargetKnown && same(rangesBeforePress, target)) { return .old }
        return same(marked, target) ? .landed : .between
    }

    /// Whether the item is seen once, at this place.
    static func shows(_ marked: [PixelRange], at place: PixelRange) -> Bool { same(marked, [place]) }

    private static func same(_ a: [PixelRange], _ b: [PixelRange]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { abs($0.top - $1.top) <= tolerance && abs($0.bottom - $1.bottom) <= tolerance }
    }
}
