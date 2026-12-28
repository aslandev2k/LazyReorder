import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The cases in which some drags must not start, with mouse events sent to a window that is beside every screen.
    @Suite(.serialized) struct LockCasesTests {
        private final class Page {
            static let size = CGSize(width: 820, height: 640)
            let model: DemoModel
            private let window: NSWindow
            private let view: NSView

            init(_ id: String) async throws {
                let demoCase = try #require(DemoCase.all.first { $0.id == id })
                #expect(demoCase.provider() == .library)
                model = DemoModel(lists: demoCase.lists, provider: .library, look: demoCase.look)
                model.showsScrollers = false
                let host = NSHostingView(rootView: DemoListsView(model: model))
                host.sizingOptions = []
                view = host
                window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: Self.size), styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                window.orderFrontRegardless()
                #expect(window.screen == nil)
                let built = model.built
                view.layoutSubtreeIfNeeded()
                try await RunApp.wait("the rows of \(id) are built", limit: 2) { built.inList.now >= 5 }
                try await settle()
            }

            func close() { window.contentView = nil; window.orderOut(nil) }

            /// An event tells of no end of its work, and after most of them nothing is to happen: these turns are its time.
            private func settle() async throws {
                for _ in 0..<5 { try await Task.sleep(for: .milliseconds(8)); view.layoutSubtreeIfNeeded() }
            }

            /// From one item to the lower half of the one after it.
            /// - Returns: how many moves the app was told of.
            func drag(_ item: Int, x: CGFloat = 40) async throws -> Int {
                let before = model.moveHistory.count, start = DemoGroup.headingHeight + CGFloat(item) * 40 + 20
                for (type, y) in [(.leftMouseDown, start), (.leftMouseDragged, start + 8), (.leftMouseDragged, start + 16), (.leftMouseDragged, start + 50), (.leftMouseDragged, start + 50), (.leftMouseUp, start + 50)] as [(NSEvent.EventType, CGFloat)] {
                    window.sendEvent(try #require(NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: x, y: Self.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                    )))
                    try await settle()
                }
                return model.moveHistory.count - before
            }

            var order: [Int] { Array(model.firstList[0].items.map(\.id).prefix(8)) }
        }

        @Test func lockedItemsStayAndArePassed() async throws {
            let page = try await Page("locked")
            defer { page.close() }
            for item in [2, 5, 6] { #expect(try await page.drag(item) == 0, "\(item)") }
            #expect(try await page.drag(1) == 1)
            #expect(page.order == [0, 2, 1, 3, 4, 5, 6, 7])
        }

        @Test func onlyTheHandleDrags() async throws {
            let page = try await Page("handle")
            defer { page.close() }
            #expect(try await page.drag(1) == 0)
            // 24 wide, 12 from the right edge.
            #expect(try await page.drag(1, x: Page.size.width - 24) == 1)
            #expect(page.order == [0, 2, 1, 3, 4, 5, 6, 7])
        }

        @Test func turnedOffNothingDrags() async throws {
            // The same drag moves a row where dragging is on.
            let on = try await Page("locked")
            #expect(try await on.drag(1) == 1)
            on.close()
            let page = try await Page("dragging-off")
            defer { page.close() }
            for item in 0..<3 { #expect(try await page.drag(item) == 0) }
            #expect(page.order == Array(0..<8))
        }
    }
}
