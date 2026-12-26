import AppKit
import Testing
@testable import LazyReorder
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The checks of `--check lists` themselves, in windows beside every screen, as `GroupChecksTests` does it.
    @Suite struct ListChecksTests {
        /// The library scrolls with the display. None shows this window, so each frame is told here.
        private static func frame(_ view: NSView) {
            func stage(_ view: NSView) -> StageView? { (view as? StageView) ?? view.subviews.lazy.compactMap(stage).first }
            guard let edges = stage(view)?.edges, edges.isRunning else { return }
            edges.step(seconds: 1 / 120)
        }

        @Test func theChecksOfTwoListsAreRight() async throws {
            let run = CheckRun(isOffScreen: true, frame: Self.frame)
            let isRight = try await run.run(.lists)
            #expect(isRight && run.lines.count == 52, "\(run.lines.count): \(run.lines.filter { !$0.hasPrefix("PASS") })")
        }
    }
}
