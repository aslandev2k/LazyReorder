import AppKit

/// Keeps the other mouse buttons from the app while an item is held: SwiftUI ends the drag for a press of one
/// and drops the item for its release, and a menu that opens would keep the release from the list. So in every
/// window of the app: the pointer is the same one.
///
/// The app is told of a click from its press to its release, or of nothing of it.
final class OtherButtons {
    private var watch: Any?
    private var isOn = false
    private weak var window: NSWindow?
    /// The buttons whose press was kept back, and that are still down.
    private var keptBack: Set<Int> = []

    isolated deinit { stop() }

    /// - Parameter window: the one with the list. While it is hidden, which nobody tells the list, every click is the app's.
    func keep(_ isOn: Bool, in window: NSWindow? = nil) {
        self.isOn = isOn
        self.window = window
        if isOn, watch == nil {
            watch = NSEvent.addLocalMonitorForEvents(matching: [
                .rightMouseDown, .rightMouseDragged, .rightMouseUp, .otherMouseDown, .otherMouseDragged, .otherMouseUp,
            ]) { [weak self] event in self?.keepsBack(event) == true ? nil : event }
        }
        stopIfDone()
    }

    private func keepsBack(_ event: NSEvent) -> Bool {
        let button = event.buttonNumber
        switch event.type {
        case .rightMouseDown, .otherMouseDown:
            // A new press, so the last one is over, also when nothing told that the button came up.
            let isKept = isOn && window?.isVisible == true
            if isKept { keptBack.insert(button) } else { keptBack.remove(button) }
            stopIfDone()
            return isKept
        case .rightMouseUp, .otherMouseUp:
            let isKept = keptBack.remove(button) != nil
            stopIfDone()
            return isKept
        default:
            return keptBack.contains(button)
        }
    }

    private func stopIfDone() {
        if !isOn, keptBack.isEmpty { stop() }
    }

    private func stop() {
        if let watch { NSEvent.removeMonitor(watch) }
        watch = nil
    }
}
