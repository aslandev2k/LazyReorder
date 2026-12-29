import AppKit
import LazyReorder
import SwiftUI
import Testing
@testable import LazyReorderDemo

struct DemoListsTests {
    /// First: 0 1 2 3 | (empty). Second: 100 101 | (empty).
    private let start = DemoLists(
        firstList: DemoGroup.sample(items: 4, groups: 2),
        secondList: DemoGroup.sample(items: 2, groups: 2, firstID: 100)
    )

    private func ids(_ group: DemoGroup) -> [Int] { group.items.map(\.id) }

    @Test func sampleHasEveryItemOnceAndAnEmptyGroup() {
        let lists = DemoLists.sample()
        let all = (lists.firstList + lists.secondList).flatMap(ids)
        #expect(all.count == 10_010 && Set(all).count == 10_010)
        #expect(lists.itemCount == 10_010)
        #expect(Set((lists.firstList + lists.secondList).map(\.id)).count == 23)
        #expect(lists.firstList.last?.items.isEmpty == true && lists.secondList.last?.items.isEmpty == true)
        #expect(Set(lists.firstList.flatMap(\.items).map(\.height)).count > 5)
        #expect(Set(DemoLists.sample(heights: .same).firstList.flatMap(\.items).map(\.height)) == [40])
    }

    @Test func movesDownUpAndToTheEnd() {
        var lists = start
        let didMoveDown = lists.move(0, toGroup: 0, before: 3)
        #expect(didMoveDown)
        #expect(ids(lists.firstList[0]) == [1, 2, 0, 3])
        let didMoveUp = lists.move(3, toGroup: 0, before: 1)
        #expect(didMoveUp)
        #expect(ids(lists.firstList[0]) == [3, 1, 2, 0])
        let didMoveToEnd = lists.move(3, toGroup: 0, before: nil)
        #expect(didMoveToEnd)
        #expect(ids(lists.firstList[0]) == [1, 2, 0, 3])
    }

    @Test func movesIntoAnEmptyGroupAndIntoTheOtherList() {
        var lists = start
        let didMoveIntoEmpty = lists.move(2, toGroup: 1, before: nil)
        #expect(didMoveIntoEmpty)
        #expect(ids(lists.firstList[1]) == [2])
        let didMoveAcross = lists.move(2, toGroup: 100, before: 101)
        #expect(didMoveAcross)
        #expect(ids(lists.secondList[0]) == [100, 2, 101] && lists.firstList[1].items.isEmpty)
        #expect(lists.itemCount == 6)
    }

    @Test(arguments: [(9, 0, nil), (0, 9, nil), (0, 0, 9), (0, 0, 0), (0, 1, 3)] as [(Int, Int, Int?)])
    func changesNothingForAnUnknownPlace(id: Int, group: Int, next: Int?) {
        var lists = start
        let didMove = lists.move(id, toGroup: group, before: next)
        #expect(!didMove)
        #expect(lists == start)
    }

    /// A drop on its own place comes as "before the next one", or as "the end" for the last one.
    @Test(arguments: [(1, 2), (3, nil)] as [(Int, Int?)]) func aDropOnItsOwnPlaceIsNoChange(id: Int, next: Int?) {
        var lists = start
        let moved = lists.move(id, toGroup: 0, before: next)
        #expect(!moved && lists == start)
    }

    /// The case of the demo: "To do" with 0 to 3, "Doing, 3 at most" with 4, pinned, and 5, "Done" with 6, pinned, and 7.
    @Test(arguments: [
        // On, never back.
        (0, 1, nil, true), (0, 2, nil, true), (5, 0, nil, false), (7, 1, nil, false),
        // Pinned items stay on top, their own among themselves.
        (4, 1, nil, false), (5, 1, 4, false), (0, 2, 6, false), (0, 2, 7, true), (4, 2, 6, true), (4, 2, nil, false),
    ] as [(Int, Int, Int?, Bool)]) func theDemoAllowsWhatItsThreeRulesSay(id: Int, group: Int, next: Int?, isAllowed: Bool) throws {
        let lists = try #require(DemoCase.all.first { $0.id == "rules-of-the-app" }).lists
        let item = try #require(lists.firstList.flatMap(\.items).first { $0.id == id })
        let move = try #require(LazyReorderMove(itemID: id, toGroupID: group, beforeItemID: next, in: lists.firstList, items: \.items))
        #expect(lists.allowsMove(item, move) == isAllowed)
    }

    @Test func aGroupAtItsLimitTakesNoItemFromAnotherOne() throws {
        var lists = try #require(DemoCase.all.first { $0.id == "rules-of-the-app" }).lists
        let moved = lists.move(0, toGroup: 1, before: nil)
        #expect(moved && lists.firstList[1].items.count == 3)
        let item = lists.firstList[0].items[0]
        let into = try #require(LazyReorderMove(itemID: item.id, toGroupID: 1, beforeItemID: nil, in: lists.firstList, items: \.items))
        // Within the full group an item still moves.
        let within = try #require(LazyReorderMove(itemID: 0, toGroupID: 1, beforeItemID: 5, in: lists.firstList, items: \.items))
        #expect(!lists.allowsMove(item, into) && lists.allowsMove(lists.firstList[1].items[2], within))
    }

    @Test func modelNotesEveryCall() {
        let model = DemoModel(lists: start)
        model.move(0, toGroup: 0, before: 2)
        model.move(0, toGroup: 0, before: 0)
        #expect(model.movesSinceReset.map(\.didChangeOrder) == [true, false])
        #expect(model.movesSinceReset[0].item == 0 && model.movesSinceReset[0].before == 2)
        #expect(ids(model.firstList[0]) == [1, 0, 2, 3])
    }
}

extension MainThreadTests {
    /// Rows in a window that is never put on screen.
    @Suite(.serialized) struct BuiltRowCounterTests {
        /// Scrolls through thousands of rows. The window is 640 high and a row 40: 16 or 17 fill it.
        @Test(arguments: ReorderProvider.allCases) func onlyRowsNearTheVisibleAreaAreBuilt(provider: ReorderProvider) async throws {
            let model = DemoModel(lists: DemoLists(firstList: DemoLists.sample(heights: .same).firstList, secondList: []), provider: provider)
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 640), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoListsView(model: model))
            view.sizingOptions = []
            window.contentView = view
            func areBuilt() -> Bool { view.layoutSubtreeIfNeeded(); return (14...20).contains(model.built.inList.now) }
            try await RunApp.wait("14 to 20 rows are built", limit: 2, until: areBuilt)
            #expect((14...20).contains(model.built.inList.now))

            func scrollViews(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
            let long = try #require(scrollViews(view).max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) })
            for y in stride(from: 0.0, through: 80_000, by: 400) {
                long.contentView.scroll(to: CGPoint(x: 0, y: y))
                long.reflectScrolledClipView(long.contentView)
                view.layoutSubtreeIfNeeded()
                // Not a wait for anything: a moment for SwiftUI between two steps, as between two frames.
                try await Task.sleep(for: .milliseconds(2))
            }
            #expect(long.contentView.bounds.minY > 70_000)
            // Rows that are scrolled away are counted out again.
            try await RunApp.wait("the rows that are scrolled away are counted out", limit: 2, until: areBuilt)
            #expect((14...20).contains(model.built.inList.now))
            #expect(model.built.inList.highest < 60)
            #expect(!window.isVisible)
            window.contentView = nil
        }

        /// A run presses where the plan says the marked row is, and looks for its color there.
        @Test(arguments: DemoHeights.allCases, ReorderProvider.allCases) func theMarkedRowIsSeenWhereThePlanSays(heights: DemoHeights, provider: ReorderProvider) async throws {
            let model = DemoModel(lists: .sample(heights: heights), provider: provider, markedItem: 5)
            // Either color is painted and found.
            model.mark = provider == .library ? .green : .fuchsia
            model.showsScrollers = false
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 760, height: 640), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoListsView(model: model))
            view.sizingOptions = []
            window.contentView = view

            func seen() throws -> [PixelRange] {
                view.layoutSubtreeIfNeeded()
                let picture = try #require(NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: 760, pixelsHigh: 640, bitsPerSample: 8, samplesPerPixel: 4,
                    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 760 * 4, bitsPerPixel: 32
                ))
                view.cacheDisplay(in: view.bounds, to: picture)
                // Red and blue are swapped here, which the mark's color does not mind.
                let data = try #require(picture.bitmapData)
                return MarkedPixels.read(UnsafeRawBufferPointer(start: data, count: 760 * 4 * 640), width: 760, height: 640, bytesPerRow: 760 * 4, mark: model.mark).marked
            }
            func planned() throws -> ClosedRange<CGFloat> {
                let items = model.firstList[0].items, index = try #require(items.firstIndex { $0.id == 5 })
                return DropPlan(heights: items.prefix(60).map(\.height), heading: DemoGroup.headingHeight).slot(from: index, to: index)
            }
            for next in [nil, 2, 8] as [Int?] {
                if let next { model.move(5, toGroup: 0, before: next) }
                let slot = try planned()
                func isThere(_ marked: [PixelRange]) -> Bool {
                    marked.count == 1 && abs(CGFloat(marked[0].top) - slot.lowerBound) <= 1 && abs(CGFloat(marked[0].bottom + 1) - slot.upperBound) <= 1
                }
                // Until it is drawn there, or 2 s: the lines below say what was drawn instead.
                var marked = try seen()
                let end = ContinuousClock.now + .seconds(2)
                while !isThere(marked), .now < end {
                    try await Task.sleep(for: .milliseconds(5))
                    marked = try seen()
                }
                #expect(marked.count == 1)
                #expect(abs(CGFloat(marked.first?.top ?? -99) - slot.lowerBound) <= 1)
                #expect(abs(CGFloat((marked.first?.bottom ?? -99) + 1) - slot.upperBound) <= 1)
            }
            #expect(!window.isVisible)
            window.contentView = nil
        }

        @Test func countsARowOnceAndUntilItIsGone() {
            let items = BuiltRowCounter()
            items.isRecording = true
            var token: BuiltRowCounter.Token? = BuiltRowCounter.Token()
            token?.noteEvaluated(in: items)
            token?.noteEvaluated(in: items)
            #expect(items.inMemory.now == 1 && items.inMemory.highest == 1 && items.evaluations.count == 2)
            token?.noteDisappeared()
            #expect(items.inList.now == 0)
            token?.noteAppeared()
            token?.noteAppeared()
            #expect(items.inList.now == 1)
            token = nil
            #expect(items.inList.now == 0 && items.inList.highest == 1)
            #expect(items.inMemory.now == 0 && items.inMemory.highest == 1)
            items.clear(before: .infinity)
            #expect(items.inMemory.highest == 0 && items.evaluations.isEmpty)
        }
    }
}
