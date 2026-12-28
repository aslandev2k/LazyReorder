import AppKit

/// Tells when a held item has to be let go of with no release: Esc, or the window or the app losing the
/// keyboard. It listens only while an item is held, and for the rest of the Esc that cancelled, so at any
/// other time Esc reaches the app as usual.
///
/// While the button of a drag is down the app takes keys out of its queue and drops them: no view and no
/// monitor is told of one. So the keyboard itself is asked, too. That Esc came up is dropped as well: then the
/// next key tells that it is over.
final class CancelWatch {
    /// The key code of Esc, the same on every keyboard layout.
    private static let escapeKeyCode: UInt16 = 53

    private(set) var keyMonitor: Any?
    private var observers: [any NSObjectProtocol] = []
    private var onCancel: (() -> Void)?
    /// The Esc that is down now has cancelled a drag. The rest of it is not for the app: it could close a
    /// sheet, or leave full screen.
    private var isEscapeConsumed = false

    /// When the keyboard was seen with the Esc that is taken, on the clock of the events.
    private var escapeSeenAt: TimeInterval?
    private var escapePollTimer: Timer?
    private weak var window: NSWindow?
    private var wasEscapeDown = false

    /// A press that is over between two looks is not seen.
    private static let pollInterval = 0.01

    // Both are other ones in a test: that can press no key, and takes the keyboard from nobody.
    var isEscapeDown: () -> Bool = { CGEventSource.keyState(.combinedSessionState, key: CancelWatch.escapeKeyCode) }
    /// The keyboard is asked for all apps at once. A panel can have it while its app is not the active one.
    var hasKeyboard: (NSWindow) -> Bool = { $0.isKeyWindow }

    var isActive: Bool { onCancel != nil }
    var isListening: Bool { keyMonitor != nil || escapePollTimer != nil || !observers.isEmpty }

    isolated deinit { end() }

    /// - Parameters:
    ///   - window: the one with the list. Esc in another window is not for the drag.
    ///   - onCancel: called at most once, and not after `stop()`.
    func start(in window: NSWindow, onCancel: @escaping () -> Void) {
        // An Esc may still be down from the last drag. It stays taken.
        stopKeyMonitor()
        stop()
        self.onCancel = onCancel
        self.window = window
        // Before any view gets the key: the focus may be in a field of a row.
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self, weak window] event in
            guard let self, let window, event.window === window else { return event }
            return consumesKey(event) ? nil : event
        }
        // One that is down already was not pressed for this drag.
        wasEscapeDown = isEscapeDown()
        let looks = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkForEscape() }
        }
        RunLoop.main.add(looks, forMode: .common)
        self.escapePollTimer = looks
        // A window that is not the key one can close too: nothing says then that it lost the keyboard.
        observers = [
            (NSWindow.didResignKeyNotification, window), (NSWindow.willCloseNotification, window),
            (NSApplication.didResignActiveNotification, NSApplication.shared),
        ].map { name, sender in
            NotificationCenter.default.addObserver(forName: name, object: sender, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.keyboardLost() }
            }
        }
    }

    /// The item was let go of. An Esc that was taken is still listened for, for the rest of it.
    func stop() {
        onCancel = nil
        escapePollTimer?.invalidate()
        escapePollTimer = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        if !isEscapeConsumed { stopKeyMonitor() }
    }

    /// Asks the keyboard now. The button may come up before the next look.
    func checkForEscape() {
        guard let onCancel, let window else { return }
        let isDown = isEscapeDown()
        defer { wasEscapeDown = isDown }
        guard isDown, !wasEscapeDown, hasKeyboard(window) else { return }
        isEscapeConsumed = true
        escapeSeenAt = ProcessInfo.processInfo.systemUptime
        stop()
        onCancel()
    }

    /// - Parameter event: a key in the window of the list.
    /// - Returns: whether it is not for the app.
    func consumesKey(_ event: NSEvent) -> Bool {
        let isEsc = event.keyCode == Self.escapeKeyCode
        if event.type == .keyUp {
            guard isEsc, isEscapeConsumed else { return false }
            isEscapeConsumed = false
            if !isActive { stopKeyMonitor() }
            return true
        }
        // An Esc that was down before the item was held does not cancel. The app does not get it either while
        // the item is held: it could close what the list is in.
        if event.isARepeat { return isEsc && (isEscapeConsumed || isActive) }
        // From before the Esc was seen on the keyboard, or that one itself. It may come after all.
        if isEscapeConsumed, let escapeSeenAt, event.timestamp <= escapeSeenAt { return isEsc }
        // Another press, so the last Esc is over, also when nothing told that it came up.
        isEscapeConsumed = false
        escapeSeenAt = nil
        guard let onCancel else { stopKeyMonitor(); return false }
        guard isEsc else { return false }
        isEscapeConsumed = true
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
        isEscapeConsumed = false
        stop()
    }

    private func stopKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}
