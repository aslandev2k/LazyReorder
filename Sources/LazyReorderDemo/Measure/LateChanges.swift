import AppKit
import os

/// Which apps had a window over the demo's at one time.
nonisolated struct AboveNote: Equatable, Sendable {
    /// Seconds of the media clock.
    let at: Double
    let names: [String]
}

/// A stretch of time after a drop in which the picture still changed, though everything should stand still.
nonisolated struct LateChange: Codable, Equatable, Sendable {
    enum Source: String, Codable, Sendable {
        case ownWindows, elsewhere
    }

    /// Milliseconds from the release to the first change and to the last.
    let from: Double
    let to: Double
    let source: Source
    /// The apps with a window over the demo's meanwhile. Only looked for when the change came from elsewhere.
    let above: [String]

    var line: String {
        let time = from == to ? "at \(DropRecord.short(from)) ms" : "from \(DropRecord.short(from)) to \(DropRecord.short(to)) ms"
        switch source {
        case .ownWindows: return "late change \(time), in the demo's own windows"
        case .elsewhere: return "late change \(time), only on the whole screen; above the window: \(above.isEmpty ? "none" : above.joined(separator: ", "))"
        }
    }
}

/// Tells where a change came from that is later than the lists may take: the demo's own windows and the
/// whole screen are recorded at the same time, and what only the whole screen shows is not the demo's.
///
/// While the demo's own windows change, a change of another app at the same time is not told apart.
/// Only for a drop with no pulse, as `Metric.allStill`: the pulse changes the picture for longer than the limit.
nonisolated struct LateChanges: Codable, Equatable, Sendable {
    /// What one recorder has seen, oldest first, from before the release on.
    struct Seen: Sendable {
        let frames: [ScreenFrame]
        /// Every time the screen was looked at, also when nothing had changed.
        let looks: [Double]
    }

    let changes: [LateChange]
    /// Whether the whole screen showed the drop itself. If not, that nothing else was seen says nothing.
    let sawDrop: Bool
    /// Frames of the whole screen nobody looked at, from the limit until the recording ended. A change may be missing.
    let unseen: Int
    /// The same of the demo's own windows: a change of theirs may be told as one of another app, or the other way round.
    let ownUnseen: Int

    /// Later than this is late, in seconds after the release.
    static let limit = (Metric.allStill.limit?.worst ?? 0) / 1000
    /// Changes closer together than this are one, in seconds: a window that fades in changes at every frame.
    private static let gap = 0.1

    /// - Parameters:
    ///   - own: the demo's own windows.
    ///   - whole: the whole screen in the same time.
    ///   - ended: until when both should have been seen.
    init(own: Seen, whole: Seen, release: Double, ended: Double, period: Double, above: [AboveNote]) {
        let ownChanges = Self.changes(own), wholeChanges = Self.changes(whole)
        // The two recorders may see the same change some frames apart, and one that missed frames sees it later.
        let elsewhere = wholeChanges.filter { one in !ownChanges.contains { Self.distance($0, one) <= 2.5 * period } }
        func late(_ all: [ClosedRange<Double>], _ source: LateChange.Source) -> [LateChange] {
            var stretches: [(since: Double, from: Double, to: Double)] = []
            for one in all where one.upperBound > release + Self.limit {
                let shown = one.upperBound
                if let last = stretches.last, shown - last.to <= Self.gap { stretches[stretches.count - 1].to = shown }
                else { stretches.append((one.lowerBound, shown, shown)) }
            }
            return stretches.map { one in
                LateChange(
                    from: (one.from - release) * 1000, to: (one.to - release) * 1000, source: source,
                    above: source == .elsewhere ? Self.names(in: above, during: one.since...one.to) : []
                )
            }
        }
        changes = (late(ownChanges, .ownWindows) + late(elsewhere, .elsewhere)).sorted { $0.from < $1.from }
        sawDrop = wholeChanges.contains { $0.upperBound >= release && $0.upperBound <= release + Self.limit }
        func missed(_ seen: Seen) -> Int { DropFrames.unseen(looks: seen.looks, from: release + Self.limit, to: ended, period: period) }
        unseen = missed(whole)
        ownUnseen = missed(own)
    }

    private var isWholeSeen: Bool { sawDrop && unseen == 0 }
    /// Whether every late change would have been noticed, and told from one of the other kind, whenever it came.
    var isFullySeen: Bool { isWholeSeen && ownUnseen == 0 }

    var lines: [String] {
        func missed(_ count: Int, of name: String) -> [String] {
            count == 0 ? [] : ["\(name) not fully seen: \(count) frames missed later than \(DropRecord.short(Self.limit * 1000)) ms"]
        }
        return changes.map(\.line) + (sawDrop ? [] : ["the whole screen did not show this drop"])
            + missed(unseen, of: "the whole screen was") + missed(ownUnseen, of: "the demo's own windows were")
    }

    /// What a whole run says. A change after a drop that was not fully seen proves nothing: it may be of the other kind.
    static func text(_ drops: [LateChanges]) -> String {
        let seen = drops.filter(\.isFullySeen)
        func count(_ source: LateChange.Source) -> Int { seen.count { $0.changes.contains { $0.source == source } } }
        let doubtful = drops.count { !$0.isFullySeen && !$0.changes.isEmpty }
        let own = count(.ownWindows), elsewhere = count(.elsewhere)
        let partly = drops.count { !$0.isWholeSeen }, ownPartly = drops.count { $0.ownUnseen > 0 }
        let head = "Late changes, over \(DropRecord.short(limit * 1000)) ms after a release: in the demo's own windows after \(own) of \(seen.count) drops that were fully seen, only on the whole screen after \(elsewhere)"
        let none = own + elsewhere == 0 ? ". None was seen there, so this run does not say where one comes from" : ""
        let more = doubtful == 0 ? "" : ". After \(doubtful) more drops one was seen that proves nothing"
        return head + none + more + (partly == 0 ? "" : ". The whole screen was not fully seen after \(partly) of the drops")
            + (ownPartly == 0 ? "" : ". The demo's own windows were not fully seen after \(ownPartly) of the drops")
    }

    /// When the picture became another one: from the last look that did not show it yet to the frame that does.
    private static func changes(_ seen: Seen) -> [ClosedRange<Double>] {
        zip(seen.frames, seen.frames.dropFirst()).filter { $0.content.fingerprint != $1.content.fingerprint }.map { last, next in
            // A picture that is the same may be noted as a look only. Without it a change after a long rest would be as long as the rest.
            let look = seen.looks.last { $0 < next.at } ?? last.at
            return min(max(last.at, look), next.at)...next.at
        }
    }

    /// Seconds between two stretches of time. None when they overlap.
    private static func distance(_ one: ClosedRange<Double>, _ other: ClosedRange<Double>) -> Double {
        max(0, one.lowerBound - other.upperBound, other.lowerBound - one.upperBound)
    }

    /// Every app seen from the last look before a time until the first one after it: the window may just
    /// have come, or be gone again.
    private static func names(in notes: [AboveNote], during time: ClosedRange<Double>) -> [String] {
        let first = notes.lastIndex { $0.at <= time.lowerBound } ?? 0
        let last = notes.firstIndex { $0.at >= time.upperBound } ?? notes.count - 1
        guard first <= last else { return [] }
        return notes[first...last].flatMap(\.names).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}

/// Notes again and again which apps have a window over one of ours. Not on the main thread: its work is what is measured.
final class AboveWatch {
    private let seen = OSAllocatedUnfairLock(initialState: [AboveNote]())
    private var looking: Task<Void, Never>?

    var notes: [AboveNote] { seen.withLock { $0 } }

    /// - Parameter window: must not move meanwhile.
    func start(over window: NSWindow) {
        stop()
        let number = CGWindowID(window.windowNumber), own = RunApp.frameFromTop(window), seen = seen
        looking = Task.detached(priority: .userInitiated) {
            while !Task.isCancelled {
                let note = AboveNote(at: CACurrentMediaTime(), names: RunApp.names(above: number, at: own))
                seen.withLock { $0.append(note) }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    func stop() {
        looking?.cancel()
        looking = nil
    }

    func clear(before time: Double) {
        seen.withLock { notes in notes.removeFirst(notes.lastIndex { $0.at < time } ?? 0) }
    }
}
