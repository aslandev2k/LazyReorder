import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The cases of a list with groups, with mouse events sent to a window that is beside every screen.
    @Suite(.serialized) struct GroupCasesTests {
        struct DragCase: Sendable, CustomTestStringConvertible {
            let id: String
            /// Where Item 0 is taken: a heading is 36 high, a row 40, an empty group 32.
            let from: CGFloat
            let to: CGFloat
            /// The groups with Item 0 left out, and where it must be.
            let group: Int
            let before: Int?
            var testDescription: String { "\(id) to \(to)" }
        }

        @Test(arguments: [
            DragCase(id: "empty-first", from: 114, to: 50, group: 0, before: nil),
            DragCase(id: "empty-last", from: 46, to: 540, group: 2, before: nil),
            // The heading of Group 2 is at 236 to 272: its upper half, its lower half.
            DragCase(id: "empty-last", from: 46, to: 245, group: 0, before: nil),
            DragCase(id: "empty-last", from: 46, to: 265, group: 1, before: 5),
            DragCase(id: "empty-in-a-row", from: 46, to: 285, group: 1, before: nil),
            DragCase(id: "empty-in-a-row", from: 46, to: 355, group: 2, before: nil),
        ]) func theItemGoesWhereThePointerIs(dragCase: DragCase) async throws {
            let demoCase = try #require(DemoCase.all.first { $0.id == dragCase.id })
            #expect(demoCase.provider() == .library)
            let size = CGSize(width: 820, height: 640), model = DemoModel(demoCase)
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.contentView = nil; window.orderOut(nil) }
            let view = NSHostingView(rootView: DemoListsView(model: model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            /// An event tells of no end of its work: these turns are its time, as between two frames of a pointer.
            func settle(_ turns: Int = 5) async throws {
                for _ in 0..<turns { try await Task.sleep(for: .milliseconds(8)); view.layoutSubtreeIfNeeded() }
            }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                try await settle()
            }
            try await RunApp.wait("the rows are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= min(demoCase.lists.itemCount, 5) }
            try await settle()
            try await mouse(.leftMouseDown, dragCase.from)
            for y in [dragCase.from + 8, dragCase.from + 16, dragCase.to, dragCase.to] { try await mouse(.leftMouseDragged, y) }
            #expect(model.moveHistory.isEmpty)
            try await mouse(.leftMouseUp, dragCase.to)
            #expect(model.moveHistory.map(\.item) == [0] && model.moveHistory.map(\.group) == [dragCase.group] && model.moveHistory.map(\.before) == [dragCase.before])
            var after = demoCase.lists
            _ = after.move(0, toGroup: dragCase.group, before: dragCase.before)
            #expect(model.lists == after && after != demoCase.lists)
        }
    }
}
