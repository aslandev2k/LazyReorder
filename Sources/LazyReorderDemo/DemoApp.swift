import LazyReorder
import SwiftUI

/// The window to drag in by hand.
struct DemoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate

    var body: some Scene {
        Window("LazyReorder", id: "demo") { DemoWindow() }
            .defaultSize(width: 760, height: 640)
    }

    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationDidFinishLaunching(_ notification: Notification) {
            // Started from a terminal there is no app bundle that says this is an app with windows.
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
        }

        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    }
}

private struct DemoWindow: View {
    @State private var model: DemoModel
    @State private var hand: HandRecording

    init() {
        let model = DemoModel(way: DragWay.possible.last ?? .none)
        _model = State(initialValue: model)
        _hand = State(initialValue: HandRecording(model: model))
    }

    var body: some View {
        VStack(spacing: 0) {
            DemoListsView(model: model)
                .background(ViewFinder { hand.view = $0 })
            Divider()
            HStack(spacing: 12) {
                BuiltText(model: model, isPaused: hand.isOn)
                Text(hand.text).lineLimit(1).truncationMode(.tail).help(hand.text)
                Spacer()
                Picker("Drag", selection: $model.way) {
                    ForEach(DragWay.possible, id: \.self) { Text($0.rawValue) }
                }
                .fixedSize()
                Toggle("Record", isOn: Binding { hand.isOn } set: { hand.turn($0) })
            }
            .font(.callout)
            .padding(8)
        }
    }
}

/// How many rows are built. Stands still while drags are recorded, so that it is not measured itself.
private struct BuiltText: View {
    let model: DemoModel
    let isPaused: Bool
    @State private var text = ""

    var body: some View {
        Text(text)
            .monospacedDigit()
            .task(id: isPaused) {
                while !isPaused, !Task.isCancelled {
                    let new = "Built: \(model.built.inList.now) of \(model.lists.itemCount), still kept: \(model.built.kept.now)"
                    if new != text { text = new }
                    try? await Task.sleep(for: .milliseconds(500), tolerance: .milliseconds(250))
                }
            }
    }
}

/// Hands out the AppKit view behind a SwiftUI one, to know which part of the screen it covers.
private struct ViewFinder: NSViewRepresentable {
    let found: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        found(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

/// Records what the user drags by hand: one line for each drop, and the middle and worst at the end in the terminal.
@Observable final class HandRecording {
    private(set) var isOn = false
    private(set) var text = ""
    @ObservationIgnored weak var view: NSView?
    @ObservationIgnored private let model: DemoModel
    @ObservationIgnored private let recorder: Recorder
    @ObservationIgnored private var records: [DropRecord] = []
    @ObservationIgnored private var isPressed = false
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    init(model: DemoModel) {
        self.model = model
        recorder = Recorder(model: model)
    }

    func turn(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        model.showsScrollers = !on
        model.markedItem = on ? 3 : nil
        if on { begin() } else { end() }
    }

    private func begin() {
        guard let view, let window = view.window else { return turn(false) }
        records = []
        text = "Drag the pink item, or any other"
        recorder.watch.onTick = { [weak self] in self?.look() }
        // The recorded part of the screen is fixed: elsewhere it would show something else.
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.willCloseNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.turn(false)
                    self?.text = "The window has changed: turn on Record again"
                }
            })
        }
        Task {
            if !ScreenEye.isAllowed { CGRequestScreenCaptureAccess() }
            do { try await recorder.start(view) } catch {
                turn(false)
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
                way: model.way.rawValue, items: model.lists.itemCount, heights: DemoHeights.mixed.rawValue, mouse: RunConditions.byHand,
                isRelease: RunConditions.isReleaseBuild, framesPerSecond: recorder.framesPerSecond
            )).text)
        }
        Task { await recorder.stop() }
    }

    /// At every tick of the display. The tick may come late, after the drop's own work, so the time of
    /// the press and of the release is asked for, not taken from the tick.
    private func look() {
        let pressed = NSEvent.pressedMouseButtons & 1 == 1
        guard pressed != isPressed else { return }
        isPressed = pressed
        waiting?.cancel()
        let ago = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: pressed ? .leftMouseDown : .leftMouseUp)
        let time = CACurrentMediaTime() - ago
        if pressed { return recorder.press(at: time) }
        recorder.letGo(at: time)
        waiting = Task {
            do { try await recorder.finish(isRun: false) } catch {
                if !Task.isCancelled, !model.calls.isEmpty { text = (error as? RunFailure)?.message ?? error.localizedDescription }
                return
            }
            // A click, or a press somewhere else, is not a drag.
            guard !Task.isCancelled, !model.calls.isEmpty || recorder.hasMovedMark else { return }
            let record = recorder.record(number: records.count + 1)
            records.append(record)
            text = record.line
            print(record.line)
        }
    }
}
