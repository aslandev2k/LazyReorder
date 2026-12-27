import AppKit
import Testing
@testable import LazyReorder

struct PressPathTests {
    private let press = CGPoint(x: 100, y: 100)

    private func path(_ points: [CGPoint]) -> PressPath {
        var path = PressPath(at: press)
        for point in points { path.moved(to: point) }
        return path
    }

    private func down(_ distance: CGFloat) -> CGPoint { CGPoint(x: 100, y: 100 - distance) }

    /// The event that is handled now says nothing yet: a quick drag may be one long movement.
    @Test func theNewestEventDoesNotCount() {
        #expect(!path([]).wasFar && !path([down(400)]).wasFar)
    }

    @Test func anEventIsOverWithItsTurnOrWithTheNextOne() {
        var one = path([down(400)])
        one.endTurn()
        #expect(one.wasFar)
        #expect(path([down(400), down(401)]).wasFar)
    }

    @Test(arguments: [(5, false), (10.25, false), (12, false), (12.25, true), (20, true), (110, true)] as [(CGFloat, Bool)])
    func furtherThanTwelvePointsIsFar(distance: CGFloat, isFar: Bool) {
        var path = path([down(distance)])
        path.endTurn()
        #expect(path.wasFar == isFar)
    }

    /// In any direction, and the furthest counts, also when the pointer came back since.
    @Test func theFurthestDistanceCounts() {
        #expect(path([CGPoint(x: 108, y: 110), down(1)]).wasFar)
        #expect(!path([CGPoint(x: 108, y: 108), down(1)]).wasFar)
        #expect(path([down(30), down(1), down(1)]).wasFar)
    }
}

struct PressWatchTests {
    private func window() -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 100, height: 100), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    private func send(_ type: NSEvent.EventType, _ y: CGFloat, in window: NSWindow) throws {
        NSApplication.shared.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: 50, y: y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )))
    }

    @Test func followsAPressInItsWindowAlone() async throws {
        let ours = window(), other = window(), watch = PressWatch()
        defer { watch.stop() }
        watch.start(in: ours)
        try send(.leftMouseDown, 50, in: other)
        #expect(watch.path == nil)
        try send(.leftMouseDown, 90, in: ours)
        try send(.leftMouseDragged, 10, in: ours)
        #expect(watch.path != nil && watch.path?.wasFar == false)
        // Its turn is over.
        let end = ContinuousClock.now + .seconds(5)
        while watch.path?.wasFar == false, ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(2)) }
        #expect(watch.path?.wasFar == true, "the turn of the press did not end in 5 s")
        try send(.leftMouseUp, 10, in: ours)
        #expect(watch.path == nil)
        // A new press starts over.
        try send(.leftMouseDown, 90, in: ours)
        #expect(watch.path?.wasFar == false)
    }

    /// The monitor is taken away with the watch, which goes with its list.
    @Test func stopsListeningWhenItIsGone() {
        let window = window()
        var stops = 0
        var watch: PressWatch? = PressWatch()
        watch?.stopped = { stops += 1 }
        watch?.start(in: window)
        watch?.start(in: window)
        #expect(watch?.isOn == true && stops == 0)
        watch = nil
        #expect(stops == 1)
    }
}
