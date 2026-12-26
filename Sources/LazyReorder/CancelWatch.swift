import AppKit

/// Tells when a held item has to be let go of with no release: Esc, or the window or the app losing the
/// keyboard. It listens only while an item is held, and until the Esc that cancelled is up again, so at any
/// other time Esc reaches the app as usual.
final class CancelWatch {
    /// The key code of Esc, the same on every keyboard layout.
    private static let esc: UInt16 = 53

    private(set) var keys: Any?
    private var notices: [any NSObjectProtocol] = []
    private var onCancel: (() -> Void)?
    /// The Esc that is down now has cancelled a drag. The rest of it is not for the app: it could close a
    /// sheet, or leave full screen.
    private var isEscTaken = false

    var isOn: Bool { onCancel != nil }
    var isListening: Bool { keys != nil || !notices.isEmpty }

    isolated deinit { end() }

    /// - Parameters:
    ///   - window: the one with the list. Esc in another window is not for the drag.
    ///   - onCancel: called at most once, and not after `stop()`.
    func start(in window: NSWindow, onCancel: @escaping () -> Void) {
        // An Esc may still be down from the last drag. It stays taken.
        stopKeys()
        stop()
        self.onCancel = onCancel
        // Before any view gets the key: the focus may be in a field of a row.
        keys = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self, weak window] event in
            guard let self, let window, event.window === window else { return event }
            return takes(event) ? nil : event
        }
        // A window that is not the key one can close too: nothing says then that it lost the keyboard.
        notices = [
            (NSWindow.didResignKeyNotification, window), (NSWindow.willCloseNotification, window),
            (NSApplication.didResignActiveNotification, NSApplication.shared),
        ].map { name, sender in
            NotificationCenter.default.addObserver(forName: name, object: sender, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.keyboardLost() }
            }
        }
    }

    /// The item was let go of. An Esc that was taken is still listened for, until it is up.
    func stop() {
        onCancel = nil
        notices.forEach(NotificationCenter.default.removeObserver)
        notices = []
        if !isEscTaken { stopKeys() }
    }

    /// - Parameter event: a key in the window of the list.
    /// - Returns: whether it is not for the app.
    func takes(_ event: NSEvent) -> Bool {
        let isEsc = event.keyCode == Self.esc
        if event.type == .keyUp {
            guard isEsc, isEscTaken else { return false }
            isEscTaken = false
            if !isOn { stopKeys() }
            return true
        }
        // An Esc that was down before the item was held does not cancel. The app does not get it either while
        // the item is held: it could close what the list is in.
        if event.isARepeat { return isEsc && (isEscTaken || isOn) }
        // Another press, so the last Esc is over, also when nothing told that it came up.
        isEscTaken = false
        guard let onCancel else { stopKeys(); return false }
        guard isEsc else { return false }
        isEscTaken = true
        stop()
        onCancel()
        return true
    }

    private func keyboardLost() {
        let onCancel = onCancel
        end()
        onCancel?()
    }

    /// The list is taken out of its window, maybe while views are updated: the drag is told right after that.
    func leftWindow() {
        let onCancel = onCancel
        end()
        if let onCancel { Task { onCancel() } }
    }

    private func end() {
        isEscTaken = false
        stop()
    }

    private func stopKeys() {
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
    }
}
