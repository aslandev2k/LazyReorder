import AppKit
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The checks of `--check groups` themselves, in windows beside every screen: they drag, look and count as on
    /// the screen. Only the keyboard and what the screen really shows are missing.
    @Suite struct GroupChecksTests {
        /// A heading of 36, rows of 40, an empty group as high as given.
        @Test func thePlacesFollowFromTheHeights() throws {
            let demoCase = try #require(DemoCase.all.first { $0.id == "empty-in-a-row" }), layout = GroupLayout(demoCase.lists.firstList, emptyHeight: 32)
            #expect(layout.emptyGroupRanges == [1: PixelRange(top: 272, bottom: 303), 2: PixelRange(top: 340, bottom: 371)])
            #expect(layout.rows.count == 10 && layout.rows[0] == PixelRange(top: 36, bottom: 75) && layout.rows[5] == PixelRange(top: 408, bottom: 447))
        }

        @Test func theChecksOfGroupsAreRight() async throws {
            let run = CheckRun(isOffScreen: true)
            let isRight = try await run.run(.groups)
            #expect(isRight && run.lines.count == 96, "\(run.lines.count): \(run.lines.filter { !$0.hasPrefix("PASS") })")
        }
    }
}
