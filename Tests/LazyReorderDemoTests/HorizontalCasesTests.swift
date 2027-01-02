import AppKit
import SwiftUI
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

        /// With mouse events sent to a window that is beside every screen.
        @Test func theCaseThatTurnsCanBeDraggedAsCardsAndAsRows() async throws {
            let demoCase = try #require(DemoCase.all.first { $0.look.turnsWhenNarrow })
            let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 820, height: 640), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.contentView = nil; window.orderOut(nil) }
            let model = DemoModel(lists: demoCase.lists, provider: .library, look: demoCase.look, change: nil, changeDelay: .zero)
            let view = NSHostingView(rootView: DemoListsView(model: model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            func height() -> CGFloat {
                func scrollViews(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
                view.layoutSubtreeIfNeeded()
                return scrollViews(view).first?.frame.height ?? 0
            }
            /// An event tells of no end of its work: these turns are its time, as between two frames of a pointer.
            func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: point.x, y: 640 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                for _ in 0..<5 { try await Task.sleep(for: .milliseconds(8)); view.layoutSubtreeIfNeeded() }
            }
            // Wide, narrow, wide: each time the first item goes after the second one.
            for (width, isRows) in [(820.0, false), (400, true), (820, false)] {
                window.setContentSize(CGSize(width: width, height: 640))
                try await RunApp.wait("the list turns at \(width)", limit: 2) { isRows ? height() > 300 : height() == DemoItem.cardHeight }
                try await RunApp.wait("the items are built at \(width)", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= 5 }
                for _ in 0..<5 { try await Task.sleep(for: .milliseconds(8)); view.layoutSubtreeIfNeeded() }
                let items = model.firstList[0].items, moves = model.moveHistory.count
                let end = items[0].height + items[1].height * 0.75
                func point(_ along: CGFloat) -> CGPoint { isRows ? CGPoint(x: 40, y: along) : CGPoint(x: along, y: DemoItem.cardHeight / 2) }
                try await mouse(.leftMouseDown, point(10))
                for along in [18, 26, end, end] { try await mouse(.leftMouseDragged, point(along)) }
                try await mouse(.leftMouseUp, point(end))
                #expect(model.moveHistory.count == moves + 1, "at \(width)")
                #expect(model.firstList[0].items.prefix(2).map(\.id) == [items[1].id, items[0].id], "at \(width)")
                #expect(!model.isHeld, "at \(width)")
            }
        }
    }
}
