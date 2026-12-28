import AppKit
import Testing
@testable import LazyReorder
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The checks of `--check lists` themselves, in windows beside every screen, as `GroupChecksTests` does it.
    @Suite struct ListChecksTests {
        /// The library scrolls with the display. None shows this window, so each frame is told here.
        private static func performFrame(_ view: NSView) {
            func dragOverlay(_ view: NSView) -> DragOverlayView? { (view as? DragOverlayView) ?? view.subviews.lazy.compactMap(dragOverlay).first }
            guard let edges = dragOverlay(view)?.edgeScroller, edges.isRunning else { return }
            edges.step(seconds: 1 / 120)
        }

        @Test func theChecksOfTwoListsAreRight() async throws {
            let run = CheckRun(isOffScreen: true, performFrame: Self.performFrame)
            let isRight = try await run.run(.lists)
            #expect(isRight && run.lines.count == 52, "\(run.lines.count): \(run.lines.filter { !$0.hasPrefix("PASS") })")
        }

        /// The list scrolls on past the middle of a row after the last frame that was seen, and the button goes up before
        /// there is another one. The drop goes by the frame that was seen, and so must the check.
        /// - Parameters:
        ///   - past: how far past that middle. At 18 all of the item is in sight before the drop, so the list stays.
        ///   - isLaidOut: the rows stand anew before the drop, though no frame was read. It then goes one row further
        ///     than what was seen, and the check must say so.
        @Test(arguments: [(1, false), (18, false), (1, true)] as [(CGFloat, Bool)])
        func aDropGoesByTheLastSeenFrame(past: CGFloat, isLaidOut: Bool) async throws {
            let run = CheckRun(isOffScreen: true, performFrame: Self.performFrame)
            var lists: TwoListsWindow?, seen: CGFloat?, moved: CGFloat?
            defer { lists?.list.close() }
            try await run.checkScrollingAcross { both in
                guard let scrollOffset = both.recordedSnapshots.last?.scrollOffsets[1] else { return }
                // The pointer, counted from below the heading. The place changes where it is in the middle of a row.
                let pointer = TwoListsWindow.size.height - 3 - DemoGroup.headingHeight
                let to = (((pointer + scrollOffset) / 40 + 0.5).rounded(.down) + 0.5) * 40 - pointer + past
                let scrollView = both.list.scrollViews[1], clip = scrollView.contentView
                clip.scroll(to: CGPoint(x: clip.bounds.minX, y: to))
                scrollView.reflectScrolledClipView(clip)
                if isLaidOut { both.list.view.layoutSubtreeIfNeeded() }
                (lists, seen, moved) = (both, scrollOffset, to)
            }
            let both = try #require(lists), failed = run.lines.filter { !$0.hasPrefix("PASS") }
            // The step was made after the last frame, and before the app was told.
            #expect(both.lastRecordedScrollOffsets?[1] == seen && both.scrollOffsetsAtMove[1] == moved)
            if isLaidOut {
                for name in ["it goes there", "the first frame shows it there and nowhere else"] {
                    #expect(failed.contains { $0.hasPrefix("FAIL a drop at the edge of the other list: \(name):") }, "\(run.lines)")
                }
            } else {
                #expect(failed.isEmpty && run.lines.count == 14, "\(run.lines.count): \(failed)")
                // Both ways are tried: a list that has to move for the item, and one that shows all of it as it is.
                let landed = try #require(both.firstFrameAfterDrop?.scrollOffsets[1]), stepped = try #require(moved)
                #expect(past < 17 ? landed > stepped : landed == stepped, "from \(stepped) to \(landed)")
            }
        }
    }
}
