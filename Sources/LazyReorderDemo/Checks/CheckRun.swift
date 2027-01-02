import AppKit
import SwiftUI

/// Drags by itself and says of each thing whether it is right, or that it could not be checked: one line for each.
///
/// The checks of each name are in a file of their own.
final class CheckRun {
    private(set) var lines: [String] = []
    private var failed = 0
    private var unchecked = 0
    /// Whether macOS hides the pointer now. Another one in a test, where nobody types.
    var isPointerHidden: () -> Bool = HoverResult.isPointerHidden
    /// Moves the pointer over the list, with no button down. Another one in a test, to have a hover that is not told.
    var hover: (DemoListWindow, CGPoint) throws -> Void = { try $0.hover(at: $1) }
    private var currentList: DemoListWindow?
    /// For a test: beside every screen and without the keyboard.
    let isOffScreen: Bool
    /// For a test: there no display says when a frame is due, so the test does the work of one. The view is that of the list.
    private let performFrame: ((NSView) -> Void)?
    /// The app in front now if it is not this one, and all that were since the last check.
    private var appInFront: String?
    private var appsInFrontSinceLastCheck: [String] = []
    /// All that were since the last `watchKeyboard()`: a `check` on the way does not empty these.
    private var appsInFrontSinceWatch: [String] = []
    /// The apps that were in front of this one since then, and the one that is now.
    var appsInFront: [String] { appInFront.map { appsInFrontSinceWatch.contains($0) ? appsInFrontSinceWatch : appsInFrontSinceWatch + [$0] } ?? appsInFrontSinceWatch }

    /// From here on `appsInFront` tells who else had the keyboard.
    func watchKeyboard() { appsInFrontSinceWatch = [] }
    /// Whether the demo is active, with this window the key one. Another one in a test: that one takes the keyboard from nobody.
    var hasKeyboard: (NSWindow) -> Bool = { NSApp.isActive && $0.isKeyWindow }

    init(isOffScreen: Bool = false, performFrame: ((NSView) -> Void)? = nil) {
        (self.isOffScreen, self.performFrame) = (isOffScreen, performFrame)
        guard !isOffScreen else { return }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let name = app?.processIdentifier == getpid() ? nil : app?.localizedName ?? "another app"
            MainActor.assumeIsolated { self?.cameToFront(name) }
        }
    }

    /// The keyboard and the pointer then belong to that app, so a check that fails may fail for that.
    /// - Parameter app: `nil`: it is this one.
    func cameToFront(_ app: String?) {
        appInFront = app
        if let app, !appsInFrontSinceLastCheck.contains(app) { appsInFrontSinceLastCheck.append(app) }
        if let app, !appsInFrontSinceWatch.contains(app) { appsInFrontSinceWatch.append(app) }
    }

    /// Beside the screen, frames come from here on until the task is canceled.
    func startFeedingFrames(to list: DemoListWindow) -> Task<Void, Never>? {
        guard isOffScreen, let performFrame else { return nil }
        return Task {
            while !Task.isCancelled {
                performFrame(list.view)
                try? await Task.sleep(for: .milliseconds(8))
            }
        }
    }

    /// For a check with a window of its own.
    func closeList() {
        currentList?.close()
        currentList = nil
    }

    /// - Returns: whether all was right.
    func run(_ name: CheckName) async throws -> Bool {
        do {
            switch name {
            case .edges: try await checkEdges()
            case .groups: try await checkGroups()
            case .lists: try await checkLists()
            case .controls: try await checkControls()
            case .cancel: try await checkCancel()
            case .locks: try await checkLocks()
            case .heights: try await checkHeights()
            case .horizontal: try await checkHorizontal()
            }
        } catch {
            await currentList?.mouse.abort()
            throw error
        }
        currentList?.close()
        print(summary)
        return failed == 0 && !lines.isEmpty
    }

    /// The last line of a run. It ends with "right": what reads the log looks for that.
    var summary: String {
        let checked = lines.count - unchecked
        let not = unchecked == 0 ? "" : "\(unchecked) could not be checked (\(HoverResult.whyNotChecked)), "
        return "\(not)\(checked - failed) of \(checked) right"
    }

    /// - Parameters:
    ///   - seen: what came out, also told when it is right.
    ///   - wanted: what should have come out.
    /// - Returns: `isRight`, for a check that others depend on.
    @discardableResult func check(_ name: String, _ isRight: Bool, seen: String, wanted: String) -> Bool {
        let note = appsInFrontSinceLastCheck.isEmpty ? "" : ". Since the last check another app was in front, which may be why: \(appsInFrontSinceLastCheck.joined(separator: ", "))"
        appsInFrontSinceLastCheck = appInFront.map { [$0] } ?? []
        let line = isRight ? "PASS \(name): \(seen)" : "FAIL \(name): wanted \(wanted), seen \(seen)\(note)"
        lines.append(line)
        if !isRight { failed += 1 }
        print(line)
        return isRight
    }

    /// As `check`, for something that has to come about.
    @discardableResult func check(_ name: String, within limit: Double, wanted: String, _ isTrue: () -> Bool, seen: () -> String) async throws -> Bool {
        do { try await RunApp.wait(name, limit: limit, until: isTrue) } catch is RunFailure {}
        return check(name, isTrue(), seen: seen(), wanted: "\(wanted) within \(limit) s")
    }

    /// As `check` within a time, for a hover: one that is not told while the pointer is hidden is neither right nor wrong.
    /// - Returns: `false` when it failed. One that could not be checked is no failure, so what comes after it is checked.
    @discardableResult func checkHoverIsTold(_ name: String, within limit: Double, wanted: String, _ isTold: () -> Bool, seen: () -> String) async throws -> Bool {
        do { try await RunApp.wait(name, limit: limit, until: isTold) } catch is RunFailure {}
        let result = HoverResult.of(isTold: isTold(), isPointerHidden: isPointerHidden())
        guard result != .notChecked else {
            notChecked(name)
            return true
        }
        return check(name, result == .told, seen: seen(), wanted: "\(wanted) within \(limit) s")
    }

    /// For a check of a hover that can say nothing now, as the pointer is hidden.
    func notChecked(_ name: String) {
        let line = "NOT CHECKED \(name): the hover could not be checked, \(HoverResult.whyNotChecked)"
        lines.append(line)
        unchecked += 1
        print(line)
    }

    /// Closes the last list. This one is closed in its place, or let go of if the run fails.
    func replaceList(with list: DemoListWindow) {
        currentList?.close()
        currentList = list
    }

    /// Closes the last list and shows another one, in front and with the keyboard.
    func show(_ lists: DemoLists, marked: Int, look: DemoLook = DemoLook(hasSecondList: false, hasPulse: false), size: CGSize = DemoListWindow.size) async throws -> DemoListWindow {
        let model = DemoModel(lists: lists, provider: .library, markedItem: marked, look: look)
        model.showsScrollers = false
        return try await show(model, size: size, content: DemoListWindow.content)
    }

    /// The same with more in the window than the list.
    func show(_ model: DemoModel, size: CGSize = DemoListWindow.size, hasToolbar: Bool = false, @ViewBuilder content: (DemoModel) -> some View) async throws -> DemoListWindow {
        currentList?.close()
        let (window, view) = try RunApp.openWindow(content(model), size: size, hasToolbar: hasToolbar, isOffScreen: isOffScreen)
        let list = DemoListWindow(model: model, window: window, view: view)
        // Nothing takes events out of the queue there: the window gets each one right away.
        if isOffScreen { list.mouse.post = { [weak window] in window?.sendEvent($0) } }
        currentList = list
        if !isOffScreen { try await RunApp.takeKeyboard(window) }
        try await RunApp.wait("the rows are built", limit: 3) { model.built.inList.now > 0 && list.scrollView != nil }
        return list
    }
}
