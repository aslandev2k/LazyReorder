import AppKit

/// How far a press of the left button has gone, by its events.
struct PressPath {
    /// SwiftUI gives the list a press on a row with a tap by 5.25 points, and on one with a long press of SwiftUI's
    /// default `maximumDistance` by 10.25. A press that was already further than this when the list is told of it is
    /// refused: a button's that ended while pressed, and also one that a row's own gesture gives up that late.
    static let maximumDistance: CGFloat = 12

    private let start: CGPoint
    /// The furthest of the events that are over.
    private var furthestDistance: CGFloat = 0
    /// Of the newest event, which may still be handled.
    private var newestDistance: CGFloat = 0

    /// Whether another button came up during the press. SwiftUI ends a drag for that, also one that it has not told the
    /// list of yet: the list is told of it later, and the item would be moved with nothing seen held.
    var otherButtonWasReleased = false

    init(at start: CGPoint) { self.start = start }

    /// Whether an event that is over was further from the press than `maximumDistance`.
    var wentTooFar: Bool { furthestDistance > Self.maximumDistance }

    /// A new event, so the ones before it are over.
    mutating func moved(to point: CGPoint) {
        finishEvent()
        newestDistance = hypot(point.x - start.x, point.y - start.y)
    }

    /// The newest event is over, too.
    mutating func finishEvent() { furthestDistance = max(furthestDistance, newestDistance) }
}

/// Follows the left button while the list is in a window, and hands every event on. When a button in a row is taken
/// away or disabled while it is pressed, SwiftUI gives the rest of the press to the list, and does not say that it was a
/// button's. So only a press that was already more than 12 points away by then is refused: a nearer one is held as in
/// any drag.
///
/// It also sees another button come up during the press: that press is refused at any distance.
final class PressWatch {
    /// `nil`: the button is up, or its press did not come through the app.
    private(set) var path: PressPath?
    private var eventMonitor: Any?
    private weak var window: NSWindow?

    #if DEBUG
    /// For a test: whether it listens.
    var isActive: Bool { eventMonitor != nil }
    /// For a test: told each time it stops listening.
    var didStop: (() -> Void)?
    #endif

    isolated deinit { stop() }

    /// - Parameter window: the one with the list. The button in another window is not for it.
    func start(in window: NSWindow) {
        self.window = window
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [
            .leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseUp, .otherMouseUp,
        ]) { [weak self] event in
            self?.handle(event)
            return event
        }
    }

    func stop() {
        path = nil
        guard let eventMonitor else { return }
        NSEvent.removeMonitor(eventMonitor)
        self.eventMonitor = nil
        #if DEBUG
        didStop?()
        #endif
    }

    private func handle(_ event: NSEvent) {
        guard event.window === window else { return }
        switch event.type {
        case .leftMouseDown: path = PressPath(at: event.locationInWindow)
        case .leftMouseDragged:
            path?.moved(to: event.locationInWindow)
            // SwiftUI tells of a button that is taken away between two events, when it updates its views, which may be in
            // the turn of this event still. A block of the run loop runs before that, a task may not. Once the press is
            // known to be far there is nothing more to learn.
            if path?.wentTooFar == false {
                RunLoop.main.perform(inModes: [.common]) { [weak self] in MainActor.assumeIsolated { self?.path?.finishEvent() } }
            }
        case .rightMouseUp, .otherMouseUp: path?.otherButtonWasReleased = true
        default: path = nil
        }
    }
}
