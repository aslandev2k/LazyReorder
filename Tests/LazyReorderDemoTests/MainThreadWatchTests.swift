import AppKit
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    @Suite(.serialized) struct MainThreadWatchTests {
        /// Runs something on the main thread and gives back what was seen of the 0.2 s from its start.
        private func watch(_ act: () -> Void) async throws -> (longest: Turn, stops: [ClosedRange<Double>]) {
            let screen = try #require(NSScreen.screens.first), period = 1 / Double(screen.maximumFramesPerSecond)
            let watch = MainThreadWatch()
            watch.start(on: screen)
            defer { watch.stop() }
            // Three ticks: the first ones after a start can be uneven.
            try await RunApp.wait("the watch is told of three frames", limit: 2) { watch.ticks.count >= 3 }
            let from = CACurrentMediaTime()
            watch.clear(before: from)
            act()
            // What is looked at is these 0.2 s, and the frames that follow them.
            try await Task.sleep(for: .milliseconds(300))
            #expect(watch.ticks.count >= 3)
            let stops = MainThreadStops.find(turns: watch.turns, ticks: watch.ticks, from: from, to: from + 0.2, until: CACurrentMediaTime(), period: period)
            return (try #require(watch.turns.max { $0.end - $0.start < $1.end - $1.start }), stops)
        }

        private var frame: Double { 1 / Double(NSScreen.screens.first?.maximumFramesPerSecond ?? 60) }

        @Test func seesWorkOnTheMainThread() async throws {
            let turn = try await watch {
                let end = Clock.threadWork() + 0.03
                while Clock.threadWork() < end {}
            }.longest
            #expect(turn.work >= 0.03 && turn.work < 0.06)
        }

        @Test func waitingIsNotWork() async throws {
            let turn = try await watch { usleep(30_000) }.longest
            #expect(turn.end - turn.start >= 0.03)
            #expect(turn.work < 0.01)
        }

        /// Also a stop of one and a half frames, which may miss no tick at all.
        @Test(arguments: [1.5, 5]) func aBusyMainThreadMakesAFrameLate(frames: Double) async throws {
            let stops = try await watch { usleep(UInt32(frame * frames * 1_000_000)) }.stops
            #expect(stops.contains { $0.upperBound - $0.lowerBound >= frame * frames })
        }

        /// Without this the test above would prove nothing: a watch that is always late sees every stop.
        @Test func aCalmMainThreadIsNotLate() async throws {
            var stops: [[ClosedRange<Double>]] = []
            for _ in 0..<5 { stops.append(try await watch {}.stops) }
            // Another app can hold up one of them.
            #expect(stops.count(where: \.isEmpty) >= 4, "\(stops)")
        }

        @Test func theTurnThatRunsNowIsSeen() async throws {
            let watch = MainThreadWatch()
            watch.start(on: try #require(NSScreen.screens.first))
            defer { watch.stop() }
            try await RunApp.wait("the watch has seen a turn", limit: 2) { !watch.turns.isEmpty }
            let from = CACurrentMediaTime()
            usleep(20_000)
            #expect(watch.turns.contains { $0.end >= from + 0.02 && $0.end - $0.start >= 0.02 })
        }
    }
}
