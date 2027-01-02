import AppKit
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The checks of `--check horizontal` themselves, in windows beside every screen, as `ListChecksTests` does it. All
    /// but the wheel: such a window is scrolled by none.
    @Suite struct HorizontalChecksTests {
        @Test func theHorizontalChecksAreRight() async throws {
            let run = CheckRun(isOffScreen: true, performFrame: ListChecksTests.performFrame)
            defer { run.closeList() }
            try await run.checkHorizontalShortList()
            try await run.checkHorizontalFromRightToLeft()
            try await run.checkHorizontalCutOffCards()
            try await run.checkHorizontalGroups()
            try await run.checkHorizontalTwoLists()
            try await run.checkTrayAndList()
            try await run.checkHorizontalCancel()
            #expect(run.lines.count == 59 && run.lines.allSatisfy { $0.hasPrefix("PASS") }, "\(run.lines.count):\n\(run.lines.joined(separator: "\n"))")
        }
    }
}
