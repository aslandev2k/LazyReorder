import AppKit
import SwiftUI

nonisolated struct RunFailure: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}

/// A run that opens its own window, does its work and ends by itself.
final class RunApp: NSObject, NSApplicationDelegate {
    enum Work {
        case probe
        case measure(DemoCommand.Measure)
        case check(CheckName)
        case firstPress(DemoHeights)
        case scroll(drops: Int, readers: ReaderRunName?)

        /// Seconds after which the run is stopped, whatever it is doing.
        var timeLimit: Double {
            switch self {
            case .probe: 60
            // Each drop of a run of closing waits for its group to open.
            case .measure(let measure) where measure.closesOpenedGroup: 60 + 12 * Double(measure.drops + MeasureRun.spareDrops)
            case .measure(let measure): 15 + 4 * Double(MeasureRun.pulseSettings(for: measure.provider).count * (measure.drops + MeasureRun.spareDrops))
            case .check(let name): name.timeLimit
            // Up to 20 s of it to wait for a click.
            case .firstPress: 45
            case .scroll(let drops, nil): 75 + 8 * Double(drops)
            case .scroll: 150
            }
        }
    }

    private let work: Work
    /// Only a run that moves the pointer puts it back: one the user moves is left alone.
    private var movesPointer: Bool {
        if case .measure(let measure) = work { measure.mouse == .pointer } else { false }
    }
    private static var running: Task<Void, Never>?
    private init(_ work: Work) { self.work = work }

    static func start(_ work: Work) -> Never {
        setvbuf(stdout, nil, _IONBF, 0)
        let delegate = RunApp(work)
        let pointer = delegate.movesPointer ? SimulatedMouse.pointer : nil
        let limit = work.timeLimit
        DispatchQueue.global().asyncAfter(deadline: .now() + limit) { @Sendable in
            print("stopped: longer than \(Int(limit)) s")
            // The run lets go of an item it holds and ends. If the main thread hangs it can't: then it is ended.
            DispatchQueue.main.async { MainActor.assumeIsolated { running?.cancel() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 4) { @Sendable in
                if let pointer { CGWarpMouseCursorPosition(pointer) }
                exit(5)
            }
        }
        let app = NSApplication.shared
        app.delegate = delegate
        // No icon in the Dock and no menu: a run is over soon.
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
        exit(0)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let pointer = SimulatedMouse.pointer, before = NSWorkspace.shared.frontmostApplication
        Self.running = Task {
            var code: Int32 = 0
            do {
                switch work {
                case .probe: try await EventDeliveryProbe().run()
                case .measure(let measure):
                    let run = MeasureRun(measure)
                    code = DropSummary.exitCode(for: try await measure.closesOpenedGroup ? run.runClosing() : run.run())
                case .check(let name): if try await !CheckRun().run(name) { code = 1 }
                case .firstPress(let heights): try await MeasureRun(.init(provider: .library, drops: 1, mouse: .queue, heights: heights)).runFirstPress()
                case .scroll(let drops, nil):
                    let run = try ScrollRun(drops: drops)
                    // Also what is known when it fails or is stopped.
                    defer { print(run.costs.text(run.conditions)) }
                    try await run.run()
                case .scroll(_, .light):
                    let run = try ScrollRun(drops: 0)
                    do { try await run.runAtEdgeWithReaders() } catch {
                        print(run.readerCosts.text(run.conditions))
                        throw error
                    }
                    let shortfalls = run.readerCosts.shortfalls(run.conditionProblems)
                    print(run.readerCosts.text(run.conditions))
                    print(DropSummary.text(forReaders: shortfalls))
                    code = DropSummary.exitCode(for: shortfalls)
                case .scroll(_, .slow):
                    let run = try ScrollRun(drops: 0)
                    let slow = try await run.runWithSlowReader()
                    print(slow.text(run.conditions))
                    if !slow.isRight { code = 1 }
                }
            } catch is CancellationError {
                code = 5
            } catch {
                print("failed: \((error as? RunFailure)?.message ?? error.localizedDescription)")
                code = 1
            }
            if movesPointer { CGWarpMouseCursorPosition(pointer) }
            if NSApp.isActive { before?.activate() }
            exit(code)
        }
    }

    /// A window above all others that does not take the keyboard. With `holding`, it is placed so that
    /// this point of the screen is at `anchor` of the content, as far as the screen allows. Without it the window is put
    /// beside the real pointer: a row under that would be hovered too.
    /// - Parameters:
    ///   - hasToolbar: the window shows the toolbar of the content, and the content goes under its title bar.
    ///   - isOffScreen: for a test, beside every screen.
    static func openWindow<Content: View>(_ content: Content, size: CGSize, hasToolbar: Bool = false, holding point: CGPoint? = nil, at anchor: CGPoint = .zero, isOffScreen: Bool = false) throws -> (NSWindow, NSView) {
        let screens = NSScreen.screens
        guard let screen = point.flatMap({ point in screens.first { $0.frame.contains(point) } }) ?? screens.first else { throw RunFailure("no screen") }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: hasToolbar ? [.titled, .fullSizeContentView] : [.titled], backing: .buffered, defer: false, screen: screen)
        window.title = "LazyReorder"
        window.isReleasedWhenClosed = false
        window.level = .floating
        let view = NSHostingView(rootView: content)
        view.sizingOptions = []
        if hasToolbar { view.sceneBridgingOptions = [.all] }
        window.contentView = view
        if isOffScreen {
            // One with a title is put back onto the screen by the system.
            window.styleMask = [.borderless]
            window.setFrameOrigin(CGPoint(x: -20_000, y: -20_000))
        } else {
            window.setFrameOrigin(windowOrigin(window: window.frame.size, content: size, in: screen.visibleFrame, holding: point, at: anchor, beside: NSEvent.mouseLocation))
        }
        window.orderFrontRegardless()
        return (window, view)
    }

    /// Lower left corner of the window. Without a point: the middle of the screen, or its side that is further from the pointer.
    /// - Parameters:
    ///   - anchor: from the top left corner of the content.
    ///   - pointer: where the real one is.
    nonisolated static func windowOrigin(window: CGSize, content: CGSize, in area: CGRect, holding point: CGPoint?, at anchor: CGPoint, beside pointer: CGPoint? = nil) -> CGPoint {
        guard let point else {
            let middle = CGPoint(x: area.midX - window.width / 2, y: area.midY - window.height / 2)
            guard let pointer, CGRect(origin: middle, size: window).insetBy(dx: -20, dy: -20).contains(pointer) else { return middle }
            return CGPoint(x: pointer.x < area.midX ? area.maxX - window.width : area.minX, y: middle.y)
        }
        return CGPoint(
            x: max(area.minX, min(area.maxX - window.width, point.x - anchor.x)),
            y: max(area.minY, min(area.maxY - window.height, point.y - (content.height - anchor.y)))
        )
    }

    static func wait(_ what: String, limit: Double, until isTrue: () -> Bool) async throws {
        let end = CACurrentMediaTime() + limit
        while !isTrue() {
            guard CACurrentMediaTime() < end else { throw RunFailure("waited \(limit) s for this: \(what)") }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    /// The apps that have a window over this one.
    static func coveringAppList(over window: NSWindow) -> String {
        let names = coveringAppNames(above: CGWindowID(window.windowNumber), at: frameFromTop(window))
        return names.isEmpty ? "none" : names.joined(separator: ", ")
    }

    /// Where a window is, from the top left corner of the main display.
    static func frameFromTop(_ window: NSWindow) -> CGRect {
        let height = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: window.frame.minX, y: height - window.frame.maxY, width: window.frame.width, height: window.frame.height)
    }

    /// The same as `coveringAppList(over:)`, from any thread.
    nonisolated static func coveringAppNames(above window: CGWindowID, at own: CGRect) -> [String] {
        coveringAppNames(in: CGWindowListCopyWindowInfo(.optionOnScreenAboveWindow, window) as? [[String: Any]] ?? [], over: own)
    }

    /// - Parameter windows: as the system lists them.
    /// - Returns: the app of each window that covers a part of `own` and can be seen, with its place there.
    nonisolated static func coveringAppNames(in windows: [[String: Any]], over own: CGRect) -> [String] {
        windows.compactMap { one -> String? in
            guard let place = (one[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), place.intersects(own),
                  (one[kCGWindowAlpha as String] as? Double ?? 1) > 0
            else { return nil }
            return "\(one[kCGWindowOwnerName as String] as? String ?? "?") at \(place.offsetBy(dx: -own.minX, dy: -own.minY))"
        }
    }

    /// - Returns: whether the user had to click the window.
    @discardableResult static func takeKeyboard(_ window: NSWindow) async throws -> Bool {
        func isTaken() -> Bool { NSApp.isActive && window.isKeyWindow }
        // The user was told that a run starts. `activate()` alone is refused while another app is in use.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // If that is refused too, a click by the user always does it.
        for _ in 0..<100 where !isTaken() { try await Task.sleep(for: .milliseconds(10)) }
        guard !isTaken() else { return false }
        print("click the window to start")
        window.title = "Click here to start"
        defer { window.title = "LazyReorder" }
        try await wait("the window is active (is the screen locked?)", limit: 20, until: isTaken)
        // The click is over before the first drag.
        try await Task.sleep(for: .milliseconds(500))
        return true
    }
}
