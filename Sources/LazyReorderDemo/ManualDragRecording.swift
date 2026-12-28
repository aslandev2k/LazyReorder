import SwiftUI

/// Records what the user drags by hand: one line for each drop, and the middle and worst at the end in the terminal.
@Observable final class ManualDragRecording {
    private(set) var isOn = false
    private(set) var text = ""
    @ObservationIgnored weak var view: NSView?
    @ObservationIgnored private let model: DemoModel
    @ObservationIgnored private let recorder: DragRecorder
    @ObservationIgnored private var records: [DropRecord] = []
    @ObservationIgnored private var isPressed = false
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    init(model: DemoModel) {
        self.model = model
        recorder = DragRecorder(model: model)
    }

    func setRecording(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        model.showsScrollers = !on
        model.markedItem = on ? 3 : nil
        if on { begin() } else { end() }
    }

    private func begin() {
        guard let view, let window = view.window else { return setRecording(false) }
        records = []
        text = "Drag the marked item, or any other"
        recorder.mainThreadWatch.onTick = { [weak self] in self?.checkMouseButton() }
        // The recorded part of the screen is fixed: elsewhere it would show something else.
        // The sidebar changes the lists too, with no change of the window.
        view.postsFrameChangedNotifications = true
        let changes: [(Notification.Name, NSObject)] = [
            (NSView.frameDidChangeNotification, view), (NSWindow.didMoveNotification, window),
            (NSWindow.didResizeNotification, window), (NSWindow.willCloseNotification, window),
        ]
        for (name, object) in changes {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.setRecording(false)
                    self?.text = "The window or the lists have changed: turn on Record again"
                }
            })
        }
        Task {
            if !ScreenWatch.isAllowed { CGRequestScreenCaptureAccess() }
            do { try await recorder.start(view) } catch {
                setRecording(false)
                text = (error as? RunFailure)?.message ?? error.localizedDescription
            }
            // Turned off again while it was starting.
            if !isOn { await recorder.stop() }
        }
    }

    private func end() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        waiting?.cancel()
        let count = records.count
        if count > 0 {
            print(DropSummary(records, conditions: RunConditions(
                provider: model.provider.rawValue, items: model.lists.itemCount, heights: DemoHeights.mixed.rawValue, mouse: RunConditions.byHand,
                isReleaseBuild: RunConditions.isReleaseBuild, framesPerSecond: recorder.framesPerSecond,
                isMotionReduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            )).text)
        }
        Task { await recorder.stop() }
    }

    /// At every tick of the display. The tick may come late, after the drop's own work, so the time of
    /// the press and of the release is asked for, not taken from the tick.
    private func checkMouseButton() {
        let pressed = NSEvent.pressedMouseButtons & 1 == 1
        guard pressed != isPressed else { return }
        isPressed = pressed
        waiting?.cancel()
        let ago = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: pressed ? .leftMouseDown : .leftMouseUp)
        let time = CACurrentMediaTime() - ago
        if pressed { return recorder.markPress(at: time) }
        recorder.markRelease(at: time)
        waiting = Task {
            do { try await recorder.waitUntilDropIsOver(isRun: false) } catch {
                if !Task.isCancelled, !model.movesSinceReset.isEmpty { text = (error as? RunFailure)?.message ?? error.localizedDescription }
                return
            }
            // A click, or a press somewhere else, is not a drag.
            guard !Task.isCancelled, !model.movesSinceReset.isEmpty || recorder.hasMovedMark else { return }
            let record = recorder.makeDropRecord(number: records.count + 1)
            records.append(record)
            text = record.line
            print(record.line)
        }
    }
}
