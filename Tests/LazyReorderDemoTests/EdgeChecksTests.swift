import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The drops beside a cut off row of `--check edges`, the drop after the lists were moved and the drag from a margin, in windows beside every
    /// screen, as `ListChecksTests` does it. The rest of that check holds the pointer still while the list scrolls, which only a window on screen does.
    @Suite(.serialized) struct EdgeChecksTests {
        @Test func theDropsBesideACutOffRowAreRight() async throws {
            let run = CheckRun(isOffScreen: true)
            try await run.checkCutOffRows()
            #expect(run.lines.count == 8 && run.lines.allSatisfy { $0.hasPrefix("PASS") }, "\(run.lines)")
        }

        @Test func theDropAfterTheListsWereMovedIsRight() async throws {
            let run = CheckRun(isOffScreen: true)
            try await run.checkMovedList()
            #expect(run.lines.count == 1 && run.lines.allSatisfy { $0.hasPrefix("PASS") }, "\(run.lines)")
        }

        @Test func theDragFromAMarginIsRight() async throws {
            let run = CheckRun(isOffScreen: true)
            try await run.checkMargin()
            #expect(run.lines.count == 2 && run.lines.allSatisfy { $0.hasPrefix("PASS") }, "\(run.lines)")
        }
    }
}
