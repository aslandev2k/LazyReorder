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

        private func run(_ check: (CheckRun, DemoListWindow, AppKeyCounter) async throws -> Void) async throws -> [String] {
            let keys = AppKeyCounter(), model = CheckRun.model()
            defer { keys.stop() }
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: DemoListWindow.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: CancelContent(model: model, keys: keys))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            // Off the screen: the app that is in front on this Mac has no say.
            let list = DemoListWindow(model: model, window: window, view: view), queue = Queue(window, view), run = CheckRun(isOffScreen: true)
            list.mouse.post = queue.add
            defer { queue.stop(); list.close() }
            try await RunApp.wait("the rows are built", limit: 3) { model.built.inList.now >= 16 && list.takeSnapshot()?.marked.count == 1 }
            try await check(run, list, keys)
            return run.lines
        }

        @Test func allIsRightWhereTheListStandsStill() async throws {
            let lines = try await run { run, list, keys in
                try await run.checkEndingsWhileListStands(list, keys, keyboardLosses: [CheckRun.DragEnding(name: "the window loses the keyboard", isAtOnce: true) {
                    NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window)
                }])
            }
            #expect(lines.count == 28 && lines.allSatisfy { $0.hasPrefix("PASS") }, "\(lines.joined(separator: "\n"))")
        }

        /// What the step in which the app loses the keyboard says when the press of the next drag is lost.
        /// - Parameters:
        ///   - hasKeyboard: what is said when the keyboard is asked. `nil`: the window is asked, and it never has it.
        ///   - meanwhile: a notice that is posted after the press, before the wait is over.
        ///   - appBeforePress: one that comes in front and goes again before the press.
        ///   - appMeanwhile: the same after the press.
        private func lostDrag(hasKeyboard: Bool? = nil, meanwhile: Notification.Name? = nil, appBeforePress: String? = nil, appMeanwhile: String? = nil) async throws -> String {
            var message = ""
            _ = try await run { run, list, _ in
                if let hasKeyboard { run.hasKeyboard = { _ in hasKeyboard } }
                let post = list.mouse.post
                @MainActor func comeAndGo(_ app: String?) {
                    guard let app else { return }
                    run.cameToFront(app)
                    run.cameToFront(nil)
                }
                var isPressed = false
                let end = CheckRun.DragEnding(name: "the app loses the keyboard", isAtOnce: true, isAppLoss: true) {
                    NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window)
                } after: {
                    comeAndGo(appBeforePress)
                    list.mouse.post = { event in
                        if event.type == .leftMouseDown { isPressed = true } else { post(event) }
                        // The release of the drag before comes this way too.
                        guard isPressed, event.type == .leftMouseUp else { return }
                        comeAndGo(appMeanwhile)
                        guard let meanwhile else { return }
                        let isOfTheApp = meanwhile == NSApplication.didResignActiveNotification
                        NotificationCenter.default.post(name: meanwhile, object: isOfTheApp ? NSApplication.shared : list.window)
                    }
                }
                let failure = await #expect(throws: RunFailure.self) { try await run.checkDragEnding(end, in: list) }
                message = failure?.message ?? ""
            }
            return message
        }

        @Test func aLostDragWithoutTheKeyboardIsNotBlamedOnTheLibrary() async throws {
            let message = try await lostDrag()
            #expect(message == noKeyboard)
        }

        @Test func aLostDragWithTheKeyboardIsAFailedDrag() async throws {
            let message = try await lostDrag(hasKeyboard: true)
            #expect(message == didNotLand.message)
        }

        @Test(arguments: [NSWindow.didResignKeyNotification, NSApplication.didResignActiveNotification])
        func aKeyboardLostMeanwhileIsNotBlamedOnTheLibrary(notice: Notification.Name) async throws {
            let message = try await lostDrag(hasKeyboard: true, meanwhile: notice)
            #expect(message == noKeyboard)
        }

        @Test func anAppThatWasInFrontMeanwhileIsNamed() async throws {
            let message = try await lostDrag(hasKeyboard: true, appMeanwhile: "Mail")
            #expect(message == "\(noKeyboard). In front was: Mail")
        }

        @Test func anAppThatWasInFrontBeforeThePressHasNoSay() async throws {
            let message = try await lostDrag(hasKeyboard: true, appBeforePress: "Mail")
            #expect(message == didNotLand.message)
        }

        /// Nothing ends the drag, so its release is a move: the check has to say so.
        @Test func aDragThatGoesOnIsSeen() async throws {
            let lines = try await run { run, list, _ in try await run.checkDragEnding(CheckRun.DragEnding(name: "nothing") {}, in: list) }
            let failed = lines.filter { $0.hasPrefix("FAIL") }
            #expect(lines.first?.hasPrefix("PASS") == true && failed.count == 3, "\(lines.joined(separator: "\n"))")
        }
    }
}
