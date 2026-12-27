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

        /// The list scrolls on past the middle of a row after the last frame that was seen, and the button goes up before
        /// there is another one. The drop goes by the frame that was seen, and so must the check.
        /// - Parameters:
        ///   - past: how far past that middle. At 18 all of the item is in sight before the drop, so the list stays.
        ///   - isLaidOut: the rows stand anew before the drop, though no frame was read. It then goes one row further
        ///     than what was seen, and the check must say so.
        @Test(arguments: [(1, false), (18, false), (1, true)] as [(CGFloat, Bool)])
        func aStepRightBeforeTheRelease(past: CGFloat, isLaidOut: Bool) async throws {
            let run = CheckRun(isOffScreen: true, frame: Self.frame)
            var lists: BothLists?, seen: CGFloat?, moved: CGFloat?
            defer { lists?.list.close() }
            try await run.checkScrollingAcross { both in
                guard let place = both.recorded.last?.places[1] else { return }
                // The pointer, counted from below the heading. The place changes where it is in the middle of a row.
                let pointer = BothLists.size.height - 3 - DemoGroup.headingHeight
                let to = (((pointer + place) / 40 + 0.5).rounded(.down) + 0.5) * 40 - pointer + past
                let scroller = both.list.scrollers[1], clip = scroller.contentView
                clip.scroll(to: CGPoint(x: clip.bounds.minX, y: to))
                scroller.reflectScrolledClipView(clip)
                if isLaidOut { both.list.view.layoutSubtreeIfNeeded() }
                (lists, seen, moved) = (both, place, to)
            }
            let both = try #require(lists), failed = run.lines.filter { !$0.hasPrefix("PASS") }
            // The step was made after the last frame, and before the app was told.
            #expect(both.seenPlaces?[1] == seen && both.dropPlaces[1] == moved)
            if isLaidOut {
                for name in ["it goes there", "the first frame shows it there and nowhere else"] {
                    #expect(failed.contains { $0.hasPrefix("FAIL a drop at the edge of the other list: \(name):") }, "\(run.lines)")
                }
            } else {
                #expect(failed.isEmpty && run.lines.count == 14, "\(run.lines.count): \(failed)")
                // Both ways are tried: a list that has to move for the item, and one that shows all of it as it is.
                let landed = try #require(both.landing?.places[1]), stepped = try #require(moved)
                #expect(past < 17 ? landed > stepped : landed == stepped, "from \(stepped) to \(landed)")
            }
        }
    }
}
