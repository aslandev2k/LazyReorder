import AppKit
import QuartzCore

/// One turn of the main thread: from the moment it wakes up until it sleeps again.
nonisolated struct Turn: Codable, Equatable, Sendable {
    /// Seconds of the media clock.
    let start: Double
    let end: Double
    /// Processor time in between, in seconds.
    let workSeconds: Double

    /// The most work in one turn that ran, at least in part, in the given time.
    static func mostWorkSeconds(in turns: [Turn], from: Double, to: Double) -> Double {
        turns.filter { $0.end > from && $0.start < to }.map(\.workSeconds).max() ?? 0
    }
}

/// One call of the display to the main thread, for one frame.
nonisolated struct Tick: Codable, Equatable, Sendable {
    /// When the frame began, in seconds of the media clock.
    let frameStart: Double
    /// When the main thread came to it.
    let servedAt: Double
}

nonisolated enum MainThreadStalls {
    /// The stretches of time in which the main thread was late for a frame by one or more. What
    /// overlaps is one stall: that is what is seen.
    ///
    /// Late is a turn longer than a frame, a tick whose turn ends after its frame, and a frame the
    /// display never got to call for.
    /// - Parameter until: how long was recorded. Without a tick up to there, the main thread stood still.
    static func find(turns: [Turn], ticks: [Tick], from: Double, to: Double, until: Double, period: Double) -> [ClosedRange<Double>] {
        var late = turns.filter { $0.end - $0.start > period }.map { $0.start...$0.end }
        for tick in ticks {
            guard let turn = turns.first(where: { $0.start <= tick.servedAt && $0.end >= tick.servedAt }) else { continue }
            if turn.end > tick.frameStart + period { late.append(tick.frameStart...turn.end) }
        }
        let frames = ticks.map(\.frameStart)
        for (one, next) in zip(frames, frames.dropFirst()) where ((next - one) / period).rounded() >= 2 {
            late.append((one + period)...next)
        }
        if let last = frames.last { if ((until - last) / period).rounded() >= 3 { late.append((last + period)...until) } }
        else if from < until { late.append(from...until) }

        var stalls: [ClosedRange<Double>] = []
        for one in late.sorted(by: { $0.lowerBound < $1.lowerBound }) where one.upperBound > from && one.lowerBound < to {
            if let last = stalls.last, one.lowerBound <= last.upperBound {
                stalls[stalls.count - 1] = last.lowerBound...max(last.upperBound, one.upperBound)
            } else { stalls.append(one) }
        }
        return stalls
    }
}

/// Notes every turn of the main thread and every tick of the display.
///
/// A late frame here is one the main thread could not serve. A frame that only the window server
/// was late with is not seen.
final class MainThreadWatch: NSObject {
    private var ended: [Turn] = []
    private(set) var ticks: [Tick] = []
    /// Runs at every tick of the display.
    var onTick: (() -> Void)?

    private var observers: [CFRunLoopObserver] = []
    private var displayLink: CADisplayLink?
    private var turnStart: (at: Double, work: Double)?

    func start(on screen: NSScreen) {
        stop()
        // First after waking and last before sleeping, so that layout and drawing of the turn are inside.
        observe(.afterWaiting, order: .min) { $0.turnStart = (CACurrentMediaTime(), RecordingClock.threadCPUSeconds()) }
        observe(.beforeWaiting, order: .max) { watch in
            guard let start = watch.turnStart else { return }
            watch.ended.append(Turn(start: start.at, end: CACurrentMediaTime(), workSeconds: RecordingClock.threadCPUSeconds() - start.work))
            watch.turnStart = nil
        }
        let displayLink = screen.displayLink(target: self, selector: #selector(tick))
        let most = Float(screen.maximumFramesPerSecond)
        displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: most, maximum: most, preferred: most)
        displayLink.add(to: .main, forMode: .common)
        self.displayLink = displayLink
    }

    func stop() {
        observers.forEach { CFRunLoopRemoveObserver(CFRunLoopGetMain(), $0, .commonModes) }
        observers = []
        displayLink?.invalidate()
        displayLink = nil
        turnStart = nil
    }

    /// All turns, with the one that runs now up to this moment.
    var turns: [Turn] {
        ended + (turnStart.map { [Turn(start: $0.at, end: CACurrentMediaTime(), workSeconds: RecordingClock.threadCPUSeconds() - $0.work)] } ?? [])
    }

    /// Forgets what was over before a time.
    func clear(before time: Double) {
        ended.removeAll { $0.end < time }
        ticks.removeAll { $0.frameStart < time - 0.1 }
    }

    private func observe(_ activity: CFRunLoopActivity, order: CFIndex, _ note: @escaping (MainThreadWatch) -> Void) {
        let observer = CFRunLoopObserverCreateWithHandler(nil, activity.rawValue, true, order) { [weak self] _, _ in
            MainActor.assumeIsolated { if let self { note(self) } }
        }
        guard let observer else { return }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        observers.append(observer)
    }

    @objc private func tick(_ displayLink: CADisplayLink) {
        ticks.append(Tick(frameStart: displayLink.timestamp, servedAt: CACurrentMediaTime()))
        onTick?()
    }
}
