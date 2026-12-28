import AppKit

/// Keeps the other mouse buttons from the app while an item is held: SwiftUI ends the drag for a press of one
/// and drops the item for its release, and a menu that opens would keep the release from the list. So in every
/// window of the app: the pointer is the same one.
///
/// The app is told of a click from its press to its release, or of nothing of it.
final class OtherMouseButtonFilter {
    private var eventMonitor: Any?
    private var isActive = false
    private weak var window: NSWindow?
    /// The buttons whose press was kept back, and that are still down.
    private var blockedButtons: Set<Int> = []

    /// The buttons that are down now, as `NSEvent` tells them: bit 0 is the left one. A test answers in its place,
    /// as events that are made do not change what the system says.
    var pressedButtons: () -> Int = { NSEvent.pressedMouseButtons }

    /// Whether a button other than the left one is down. No drag starts then: the app was told of its press, so it is
    /// told of its release too, and SwiftUI ends a drag for that.
    var isAnyDown: Bool { pressedButtons() & ~1 != 0 }

    isolated deinit { stop() }

    /// - Parameter window: the one with the list. While it is hidden, which nobody tells the list, every click is the app's.
    func setActive(_ isOn: Bool, in window: NSWindow? = nil) {
        self.isActive = isOn
        self.window = window
        if isOn, eventMonitor == nil {
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [
                .rightMouseDown, .rightMouseDragged, .rightMouseUp, .otherMouseDown, .otherMouseDragged, .otherMouseUp,
            ]) { [weak self] event in self?.blocks(event) == true ? nil : event }
        }
        stopIfDone()
    }

    private func blocks(_ event: NSEvent) -> Bool {
        let button = event.buttonNumber
        switch event.type {
        case .rightMouseDown, .otherMouseDown:
            // A new press, so the last one is over, also when nothing told that the button came up.
            let isKept = isActive && window?.isVisible == true
            if isKept { blockedButtons.insert(button) } else { blockedButtons.remove(button) }
            stopIfDone()
            return isKept
        case .rightMouseUp, .otherMouseUp:
            let isKept = blockedButtons.remove(button) != nil
            stopIfDone()
            return isKept
        default:
            return blockedButtons.contains(button)
        }
    }

    private func stopIfDone() {
        if !isActive, blockedButtons.isEmpty { stop() }
    }

    private func stop() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
    }
}
