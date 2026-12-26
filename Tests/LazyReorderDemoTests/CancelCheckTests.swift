import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The part of `--check cancel` that needs no keyboard, in a window beside every screen.
    @Suite(.serialized) struct CancelCheckTests {
        /// Hands the mouse events to the window, one in each turn, as the app's own loop would. That loop itself can't
        /// be used: it ends the one the tests run in, and with it the whole run, with no failure.
        private final class Queue {
            private var events: [NSEvent] = []
            private var handing: Task<Void, Never>?

            init(_ window: NSWindow, _ view: NSView) {
                handing = Task { [weak self] in
                    while !Task.isCancelled {
                        if let self, !events.isEmpty { window.sendEvent(events.removeFirst()) }
                        view.layoutSubtreeIfNeeded()
                        try? await Task.sleep(for: .milliseconds(1))
                    }
                }
            }
            func add(_ event: NSEvent) { events.append(event) }
            func stop() { handing?.cancel() }
        }

        private func run(_ check: (CheckRun, CheckList, AppKeys) async throws -> Void) async throws -> [String] {
            let keys = AppKeys(), model = CheckRun.model()
            defer { keys.stop() }
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: CheckList.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: CancelContent(model: model, keys: keys))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            let list = CheckList(model: model, window: window, view: view), queue = Queue(window, view), run = CheckRun()
            list.hand.post = queue.add
            defer { queue.stop(); list.close() }
            try await RunApp.wait("the rows are built", limit: 3) { model.built.inList.now >= 16 && list.read()?.marked.count == 1 }
            try await check(run, list, keys)
            return run.lines
        }

        @Test func allIsRightWhereTheListStandsStill() async throws {
            let lines = try await run { run, list, keys in
                try await run.checkInPlace(list, keys, losses: [CheckRun.End(name: "the window loses the keyboard", isAtOnce: true) {
                    NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window)
                }])
            }
            #expect(lines.count == 28 && lines.allSatisfy { $0.hasPrefix("PASS") }, "\(lines.joined(separator: "\n"))")
        }

        /// Nothing ends the drag, so its release is a move: the check has to say so.
        @Test func aDragThatGoesOnIsSeen() async throws {
            let lines = try await run { run, list, _ in try await run.checkEnd(CheckRun.End(name: "nothing") {}, in: list) }
            let failed = lines.filter { $0.hasPrefix("FAIL") }
            #expect(lines.first?.hasPrefix("PASS") == true && failed.count == 3, "\(lines.joined(separator: "\n"))")
        }
    }
}
