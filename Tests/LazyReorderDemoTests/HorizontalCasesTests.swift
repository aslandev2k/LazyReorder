import AppKit
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The cases with horizontal lists, each in a window beside every screen.
    @Suite(.serialized) struct HorizontalCasesTests {
        private static let width: CGFloat = 640

        @Test(arguments: DemoCase.all.filter { $0.issue == 78 })
        func eachDrawsItsCardsSideBySide(_ demoCase: DemoCase) async throws {
            var look = demoCase.look
            look.hasPulse = false
            let first = try #require(demoCase.lists.firstList.first?.items.first)
            let run = CheckRun(isOffScreen: true)
            defer { run.closeList() }
            let list = try await run.show(demoCase.lists, marked: first.id, look: look, size: CGSize(width: Self.width, height: 240))
            let snapshot = try await list.snapshot { !$0.marked.isEmpty }.snapshot
            // From the start of the list, which is at the right from right to left: the heading, then the first card.
            let start = Int(DemoGroup.headingWidth)
            #expect(snapshot.marked == [PixelRange(top: start, bottom: start + Int(first.cardWidth) - 1)], "\(list.scrollOffset ?? -1) of \(list.maxScrollOffset)")
            let scrollViews = list.scrollViews
            #expect(scrollViews.count == (look.hasSecondList ? 2 : 1))
            #expect(scrollViews.allSatisfy { list.frame(of: $0).height == DemoItem.cardHeight })
            #expect(scrollViews.contains { ($0.documentView?.frame.width ?? 0) > Self.width })
        }
    }
}
