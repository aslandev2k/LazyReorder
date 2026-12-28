import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The reading of a window, in one beside every screen. There a list does not scroll by itself, so each place is set.
    @Suite(.serialized) struct DemoListWindowTests {
        @Test func readsTheLineThePictureAndTheRow() async throws {
            let model = DemoModel(lists: DemoLists(firstList: DemoGroup.sample(items: 60, groups: 1, heights: .same), secondList: []), provider: .library, markedItem: 5, look: DemoLook(hasSecondList: false, hasPulse: false))
            model.showsScrollers = false
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: DemoListWindow.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoListWindow.content(model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            let list = DemoListWindow(model: model, window: window, view: view)
            defer { list.close() }
            try await RunApp.wait("the rows are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= 16 }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: DemoListWindow.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                view.layoutSubtreeIfNeeded()
            }
            func snapshot(sourceLocation: SourceLocation = #_sourceLocation, until isTrue: (DemoListWindow.WindowSnapshot) -> Bool) async throws -> DemoListWindow.WindowSnapshot {
                var snapshot = try await list.snapshotAfterNextTurn()
                for _ in 0..<100 where !isTrue(snapshot) {
                    try await Task.sleep(for: .milliseconds(10))
                    snapshot = try await list.snapshotAfterNextTurn()
                }
                #expect(isTrue(snapshot), "waited 1 s in vain for what is looked for, at last \(snapshot)", sourceLocation: sourceLocation)
                return snapshot
            }
            // Nothing held: the row alone.
            #expect(DemoListWindow.rowGrabPoint(5).y == 256)
            let calm = try await snapshot { $0.marked.count == 1 }
            #expect(calm.scrollOffset == 0 && calm.line == nil && calm.marked == [PixelRange(top: 236, bottom: 275)] && calm.dimmed.isEmpty)
            #expect((16...40).contains(calm.builtRows))
            // SwiftUI guesses the heights of what is not built yet, and not the same in the first list of a process
            // and in a later one. So all of it is shown once, down and up again.
            let whole = try #require(list.scrollView)
            for y in Array(stride(from: 0.0, through: 1_796, by: 200)) + [1_796, 0] {
                whole.contentView.scroll(to: CGPoint(x: 0, y: y))
                whole.reflectScrolledClipView(whole.contentView)
                view.layoutSubtreeIfNeeded()
                _ = try await list.snapshotAfterNextTurn()
            }
            #expect(abs(list.maxScrollOffset - 1_796) < 1 && list.scrollOffset == 0, "\(list.maxScrollOffset)")

            for (type, y) in [(.leftMouseDown, 256), (.leftMouseDragged, 300), (.leftMouseDragged, 400), (.leftMouseDragged, 410)] as [(NSEvent.EventType, CGFloat)] { try await mouse(type, y) }
            let point = CGPoint(x: 40, y: 410)
            let held = try await snapshot { $0.line != nil && !$0.dimmed.isEmpty }
            #expect(list.isLineRight(held, pointer: point) && !list.isLineRight(held, pointer: CGPoint(x: 40, y: 450)), "\(held)")
            // The picture is held in its middle, 390 to 429, with the line at 396 over it.
            #expect(held.line == 396 && held.dimmed == [PixelRange(top: 236, bottom: 275)] && held.marked.map(\.top) == [236, 390, 397] && held.marked.last?.bottom == 429, "\(held)")

            // Scrolled under a pointer that stands still.
            let scrollView = try #require(list.scrollView)
            scrollView.contentView.scroll(to: CGPoint(x: 0, y: 1_010))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            let away = try await snapshot { $0.scrollOffset == 1_010 && $0.dimmed.isEmpty && list.isLineRight($0, pointer: point) }
            #expect(list.isLineRight(away, pointer: point) && away.dimmed.isEmpty && away.marked.first?.top == 390, "\(away)")

            try await mouse(.leftMouseUp, 410)
            try await RunApp.wait("the item lands", limit: 2) { model.movesSinceReset.count == 1 }
            #expect(list.recentScrollOffsets.last == 1_010)
            try await RunApp.wait("the first frame is read", limit: 2) { list.firstFrameAfterDrop != nil }
            #expect(list.firstFrameAfterDrop?.line == nil && list.firstFrameAfterDrop?.marked.count == 1 && list.firstFrameAfterDrop?.marked.first?.height == 40, "\(list.firstFrameAfterDrop as Any)")
            #expect(model.movesSinceReset[0].before == DemoListWindow.rowsAbove(410, scrollOffset: 1_010, count: 60))
            // Both ends of the move, as the library told them, in the window's own words too. Item 5 comes from above.
            let call = model.movesSinceReset[0], before = try #require(call.before)
            #expect(call.source?.indexInGroup == 5 && call.destination?.indexInGroup == before - 1 && call.destination?.nextItemID == before, "\(call)")
            #expect(model.words(for: call) == "Item 5 from Group 1 index 5 (between Item 4 and Item 6) to Group 1 index \(before - 1) (between Item \(before - 1) and Item \(before))")
            let over = try await snapshot { $0.line == nil }
            #expect(over.line == nil && over.dimmed.isEmpty)
            // To stand still is to do so for a time: nothing tells that nothing moves. That it could, the snapshots above show.
            let isStill = try await list.isStill(for: 0.05)
            #expect(isStill)
        }

        /// The run puts each movement in the queue of the app, where it waits. Here it waits in a task.
        @Test func aSnapshotWaitsUntilTheMovementIsHandled() async throws {
            let model = DemoModel(lists: DemoLists(firstList: DemoGroup.sample(items: 60, groups: 1, heights: .same), secondList: []), provider: .library, markedItem: 5, look: DemoLook(hasSecondList: false, hasPulse: false))
            model.showsScrollers = false
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: DemoListWindow.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoListWindow.content(model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            let list = DemoListWindow(model: model, window: window, view: view)
            defer { list.close() }
            try await RunApp.wait("the rows are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= 16 }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: DemoListWindow.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                view.layoutSubtreeIfNeeded()
            }
            try await RunApp.wait("the row is drawn", limit: 2) { list.takeSnapshot()?.marked.count == 1 }
            // Over the middle of a row with the last of its movements: at 418 the line is below it, at 414 above.
            let before = CGPoint(x: 40, y: 418), point = CGPoint(x: 40, y: 414)
            for (type, y) in [(.leftMouseDown, 256), (.leftMouseDragged, 300), (.leftMouseDragged, 400), (.leftMouseDragged, before.y)] as [(NSEvent.EventType, CGFloat)] { try mouse(type, y) }
            let (first, _) = try await list.snapshot(heldAt: before)
            #expect(DemoListWindow.isPicture(first, at: before) && list.isLineRight(first, pointer: before) && first.line == 436, "\(first)")

            // The movement to 414 is not handled yet: this is what one snapshot sees, and it is told apart by the picture.
            let (early, count) = try await list.snapshot(heldAt: point, limit: 0)
            #expect(early.line == 436 && !DemoListWindow.isPicture(early, at: point) && !list.isLineRight(early, pointer: point) && count == 2, "\(early)")
            // Later than the snapshot starts: it is the snapshot that has to wait for it.
            let later = Task { try await Task.sleep(for: .milliseconds(20)); try mouse(.leftMouseDragged, point.y) }
            let (snapshot, _) = try await list.snapshot(heldAt: point)
            try await later.value
            #expect(snapshot.line == 396 && DemoListWindow.isPicture(snapshot, at: point) && list.isLineRight(snapshot, pointer: point), "\(snapshot)")
            try mouse(.leftMouseUp, -50)
        }
    }
}
