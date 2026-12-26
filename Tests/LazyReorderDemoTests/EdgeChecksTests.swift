import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The drops beside a cut off row of `--check edges`, in windows beside every screen, as `ListChecksTests` does it.
    /// The rest of that check holds the pointer still while the list scrolls, which only a window on screen does.
    @Suite struct EdgeChecksTests {
        @Test func theDropsBesideACutOffRowAreRight() async throws {
            let run = CheckRun(isOffScreen: true)
            try await run.checkCutOffRows()
            #expect(run.lines.count == 8 && run.lines.allSatisfy { $0.hasPrefix("PASS") }, "\(run.lines)")
        }
    }
}
