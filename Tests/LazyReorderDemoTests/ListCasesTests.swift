import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The cases with two lists, with mouse events sent to a window that is beside every screen.
    @Suite(.serialized) struct ListCasesTests {
        struct Way: Sendable, CustomTestStringConvertible {
            let id: String
            let item: Int
            let from: CGPoint
            let to: CGPoint
            /// Where it must be then. `nil`: the app is told of no move.
            let after: (group: Int, before: Int?)?
            var testDescription: String { "\(id), item \(item)" }
        }

        /// A heading is 36 high, a row 40. The window is 820 wide, each list half of it or the right one 180.
        @Test(arguments: [
            Way(id: "long-and-short", item: 0, from: CGPoint(x: 40, y: 46), to: CGPoint(x: 600, y: 40), after: (100_000, 100_000)),
            Way(id: "widths", item: 0, from: CGPoint(x: 40, y: 46), to: CGPoint(x: 730, y: 85), after: (1, 101)),
            Way(id: "widths", item: 100, from: CGPoint(x: 700, y: 46), to: CGPoint(x: 600, y: 85), after: (0, 1)),
            // No heading, so the list holds nothing at all: anywhere in it.
            Way(id: "empty-list", item: 0, from: CGPoint(x: 40, y: 46), to: CGPoint(x: 600, y: 600), after: (1, nil)),
            Way(id: "refusing-list", item: 0, from: CGPoint(x: 40, y: 46), to: CGPoint(x: 600, y: 85), after: nil),
            // Its own items may leave it, and move in it.
            Way(id: "refusing-list", item: 100, from: CGPoint(x: 600, y: 46), to: CGPoint(x: 40, y: 85), after: (0, 1)),
            Way(id: "refusing-list", item: 100, from: CGPoint(x: 600, y: 46), to: CGPoint(x: 600, y: 125), after: (1, 102)),
        ]) func theItemGoesToTheListUnderThePointer(way: Way) async throws {
            let demoCase = try #require(DemoCase.all.first { $0.id == way.id })
            #expect(demoCase.way() == .library)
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
            func mouse(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: point.x, y: size.height - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                try await settle()
            }
            try await RunApp.wait("the rows are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= min(demoCase.lists.itemCount, 5) }
            try await settle()
            try await mouse(.leftMouseDown, way.from)
            for part in [0.05, 0.5, 1, 1] {
                try await mouse(.leftMouseDragged, CGPoint(x: way.from.x + (way.to.x - way.from.x) * part, y: way.from.y + (way.to.y - way.from.y) * part))
            }
            #expect(model.told.isEmpty)
            try await mouse(.leftMouseUp, way.to)
            var after = demoCase.lists
            if let place = way.after {
                let isChanged = after.move(way.item, toGroup: place.group, before: place.before)
                #expect(isChanged)
                #expect(model.told.map(\.item) == [way.item] && model.told.map(\.group) == [place.group] && model.told.map(\.before) == [place.before])
            }
            #expect(model.told.count == (way.after == nil ? 0 : 1) && model.lists == after)
        }
    }
}
