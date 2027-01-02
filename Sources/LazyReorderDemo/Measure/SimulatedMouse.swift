import AppKit
import SwiftUI

/// Presses, drags and lets go in one window, in one of three ways.
final class SimulatedMouse {
    let eventRoute: MouseEventRoute
    let view: NSView
    private let model: DemoModel
    /// A drop of the system lands where the real pointer is, the library's where the events say: then the
    /// real pointer may be anywhere, and is never touched.
    private var needsPointer: Bool { model.provider == .system }
    /// Where the button is held down. None: it is up.
    private(set) var held: CGPoint?
    private var wheelWatch: Any?
    /// Puts a mouse event into the queue of the app. A test has no app that empties it, and hands them on itself.
    var post: (NSEvent) -> Void = { NSApp.postEvent($0, atStart: false) }

    init(route: MouseEventRoute, view: NSView, model: DemoModel) {
        self.eventRoute = route
        self.view = view
        self.model = model
    }

    enum Act {
        case press, drag, release

        var event: NSEvent.EventType {
            switch self {
            case .press: .leftMouseDown
            case .drag: .leftMouseDragged
            case .release: .leftMouseUp
            }
        }

        var systemEvent: CGEventType {
            switch self {
            case .press: .leftMouseDown
            case .drag: .leftMouseDragged
            case .release: .leftMouseUp
            }
        }
    }

    /// - Parameter point: from the top left corner of the view.
    private func send(_ act: Act, at point: CGPoint) throws {
        guard let window = view.window else { throw RunFailure("the window is gone") }
        held = act == .release ? nil : point
        let inWindow = view.convert(view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y), to: nil)
        let onDisplay = Self.fromTop(window.convertPoint(toScreen: inWindow))
        if eventRoute == .pointer { movePointer(to: point) }
        switch eventRoute {
        case .queue, .pointer:
            guard let event = NSEvent.mouseEvent(
                with: act.event, location: inWindow, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: act == .release ? 0 : 1
            ) else { throw RunFailure("no mouse event could be made") }
            post(event)
        case .process:
            guard let event = CGEvent(mouseEventSource: nil, mouseType: act.systemEvent, mouseCursorPosition: onDisplay, mouseButton: .left)
            else { throw RunFailure("no mouse event could be made") }
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(window.windowNumber))
            event.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(window.windowNumber))
            event.postToPid(getpid())
        }
    }

    /// Presses at a point and drags to another, about 120 events a second.
    func pressAndDrag(from start: CGPoint, to end: CGPoint) async throws {
        try send(.press, at: start)
        try await continueDrag(to: end)
    }

    /// Drags on, with the button held down.
    func continueDrag(to end: CGPoint) async throws {
        guard let start = held else { throw RunFailure("nothing is held") }
        for point in DropPlan.path(from: start, to: end, step: 4) {
            try await Task.sleep(for: .milliseconds(8))
            try send(.drag, at: point)
        }
    }

    /// Turns the wheel over a point, by the app's own queue of events.
    /// - Parameters:
    ///   - points: above 0 shows what is further down, or further right.
    ///   - axis: the way the wheel turns.
    func wheel(by points: Int, at point: CGPoint, axis: Axis = .vertical) throws {
        guard let window = view.window, let screen = NSScreen.screens.first else { throw RunFailure("the window is gone") }
        let turn = Int32(-points), isVertical = axis == .vertical
        guard let system = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: isVertical ? 1 : 2, wheel1: isVertical ? turn : 0, wheel2: isVertical ? 0 : turn, wheel3: 0)
        else { throw RunFailure("no wheel event could be made") }
        // Such an event can't be told its window. So its place on the screen is the one it is to have in the
        // window, and it is handed to the window when it comes out of the queue. A real one has a window.
        if wheelWatch == nil {
            wheelWatch = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak window] event in
                guard event.window == nil, let window else { return event }
                window.sendEvent(event)
                return nil
            }
        }
        let inWindow = view.convert(view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y), to: nil)
        system.location = CGPoint(x: inWindow.x, y: screen.frame.maxY - inWindow.y)
        guard let event = NSEvent(cgEvent: system) else { throw RunFailure("no wheel event could be made") }
        NSApp.postEvent(event, atStart: false)
    }

    func stopWheel() {
        if let wheelWatch { NSEvent.removeMonitor(wheelWatch) }
        wheelWatch = nil
    }

    /// Lets go over the window only. A drop of the system lands where the real pointer is: outside
    /// the window that would be in another app.
    /// - Parameter beforeRelease: runs right before the button goes up.
    /// - Returns: whether the pointer had been moved by hand, so that the drop says nothing.
    func release(at point: CGPoint, beforeRelease: () -> Void = {}) async throws -> Bool {
        var wasMoved = false
        if eventRoute == .pointer {
            wasMoved = pointerInView.map { hypot($0.x - point.x, $0.y - point.y) > 3 } ?? true
        } else if needsPointer, !isPointerInView {
            wasMoved = true
        }
        if wasMoved {
            // Put back, and time for the drag to come back over the window. Again if the pointer still moves.
            let back = eventRoute == .pointer ? point : CGPoint(x: view.bounds.midX, y: view.bounds.midY)
            for _ in 0..<10 {
                movePointer(to: back)
                try send(.drag, at: point)
                try await Task.sleep(for: .milliseconds(200))
                if isPointerInView { break }
            }
        }
        beforeRelease()
        try send(.release, at: point)
        return wasMoved
    }

    /// Ends a drag that is still going on, and waits until the system has ended it too.
    func abort() async {
        guard let held else { return }
        // A task of its own: the one of a run that is stopped no longer waits for anything.
        await Task {
            _ = try? await release(at: held)
            try? await Task.sleep(for: .milliseconds(100))
            try? await RunApp.wait("the drag ends", limit: 1.5) { !model.isHeld }
        }.value
    }

    var isPointerInView: Bool {
        pointerInView.map { $0.x > 0 && $0.y > 0 && $0.x < view.bounds.width && $0.y < view.bounds.height } ?? false
    }

    func checkPointer() throws {
        guard eventRoute != .pointer, needsPointer else { return }
        guard isPointerInView else { throw RunFailure("the real pointer is not over the window, so a drop could land in another app") }
    }

    private func movePointer(to point: CGPoint) {
        guard let window = view.window else { return }
        let inWindow = view.convert(view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y), to: nil)
        CGWarpMouseCursorPosition(Self.fromTop(window.convertPoint(toScreen: inWindow)))
    }

    /// The real pointer, from the top left corner of the main display.
    static var pointer: CGPoint { fromTop(NSEvent.mouseLocation) }

    /// The real pointer, from the top left corner of the view.
    var pointerInView: CGPoint? {
        guard let window = view.window else { return nil }
        let point = view.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        return view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y)
    }

    private static func fromTop(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
    }
}
