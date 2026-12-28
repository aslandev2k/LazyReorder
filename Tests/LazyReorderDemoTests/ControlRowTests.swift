import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The rows of the run for clicks, in a window beside every screen. The menu and the keyboard need one on it.
    @Suite(.serialized) struct ControlRowTests {
        @Test func aRowTellsOfClicksAndHover() async throws {
            let model = DemoModel(
                lists: DemoLists(firstList: DemoGroup.sample(items: 30, groups: 1, heights: .same), secondList: []), provider: .library, markedItem: 2,
                look: DemoLook(rows: .controls, hasSecondList: false, hasPulse: false)
            )
            model.showsScrollers = false
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: DemoListWindow.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoListWindow.content(model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            let list = DemoListWindow(model: model, window: window, view: view), log = model.controls
            defer { list.close() }
            list.sampledX = DemoListWindow.size.width - 5
            // The row is marked over its whole height there: no control is in the way.
            try await RunApp.wait("the marked row is drawn", limit: 2) { view.layoutSubtreeIfNeeded(); return list.takeSnapshot()?.marked == [PixelRange(top: 116, bottom: 155)] }

            func click(_ x: CGFloat) throws {
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    window.sendEvent(try #require(NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: x, y: DemoListWindow.size.height - 136), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                    )))
                }
            }
            try click(40)
            try await RunApp.wait("the row counts", limit: 2) { log.rowClicks == [2: 1] }
            try click(DemoListWindow.size.width - 42)
            try await RunApp.wait("the button counts", limit: 2) { log.buttonClicks == [2: 1] }
            #expect(log.rowClicks == [2: 1] && model.movesSinceReset.isEmpty)

            // The run's own events are of the button that they name, at the place that is asked for.
            var posted: [NSEvent] = []
            list.mouse.post = { posted.append($0) }
            try list.mouse.click(at: DemoListWindow.rowGrabPoint(2))
            for type in [NSEvent.EventType.rightMouseDown, .rightMouseUp] { try list.mouse.put(type, at: DemoListWindow.rowGrabPoint(2)) }
            #expect(posted.map(\.type) == [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp] && posted.map(\.buttonNumber) == [0, 0, 1, 1])
            #expect(posted.allSatisfy { $0.window === window && $0.locationInWindow == posted[0].locationInWindow && $0.clickCount == 1 })

            // The first hover of a new window is sent once more at each look. No hover is told while the pointer is hidden.
            for row in [1, 4, 2] {
                if row != 1 { try list.hover(at: DemoListWindow.rowGrabPoint(row)) }
                do {
                    try await RunApp.wait("the pointer over Item \(row) is told", limit: 2) {
                        if log.hovered == [row] { return true }
                        if row == 1 {
                            try? list.enter(at: DemoListWindow.rowGrabPoint(row))
                            try? list.hover(at: DemoListWindow.rowGrabPoint(row))
                        }
                        return false
                    }
                } catch let late as RunFailure {
                    guard HoverResult.of(isTold: false, isPointerHidden: HoverResult.isPointerHidden()) == .notChecked else { throw late }
                    withKnownIssue("The hover could not be checked: \(HoverResult.whyNotChecked)") { throw late }
                    return
                }
            }
        }
    }
}
