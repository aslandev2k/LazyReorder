import AppKit
import LazyReorder
import SwiftUI

/// What ends a drag without a move, and that nothing of it is left.
extension CheckRun {
    func checkCancel() async throws {
        let keys = AppKeyCounter()
        defer { keys.stop() }
        try await checkEndingsWhileListStands(try await showCancel(keys), keys)
        try await checkWhileItScrolls(try await showCancel(keys, items: 300), keys)
        try await checkInASheet(keys)
        // The last one: the system may not give the keyboard back without a click.
        try await checkAppLoss(try await showCancel(keys))
    }

    static let marked = 5

    static func model(items: Int = 60) -> DemoModel {
        let lists = DemoLists(firstList: DemoGroup.sample(items: items, groups: 1, heights: .same), secondList: [])
        let model = DemoModel(lists: lists, provider: .library, markedItem: marked, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        return model
    }

    private func showCancel(_ keys: AppKeyCounter, items: Int = 60) async throws -> DemoListWindow {
        try await show(Self.model(items: items)) { CancelContent(model: $0, keys: keys) }
    }

    // MARK: One end of a drag

    /// How a drag ends without a move.
    struct DragEnding {
        let name: String
        /// Whether it is handled right here, so that the very next frame has to be right. The others wait in the
        /// queue of the app or for the system: then the first frame that is seen with nothing dimmed has to be right.
        var isAtOnce = false
        /// Whether the button is up after it.
        var releasesButton = false
        /// Whether the app loses the keyboard. macOS does not always give it back, and then a drag that does not land
        /// says nothing about the library.
        var isAppLoss = false
        /// How the app is told the drag ended.
        var event = LazyReorderDragEvent.cancelled
        let act: () async throws -> Void
        /// What is left to do before the next drag, such as to let the key go.
        var after: () async throws -> Void = {}
    }

    /// Drags the marked item away, ends that, and drags it again right after, this time to land.
    func checkDragEnding(_ end: DragEnding, in list: DemoListWindow) async throws {
        let mouse = list.mouse, model = list.model
        func order() -> [Int] { model.firstList[0].items.map(\.id) }
        let before = order(), own = try await markedItemRange(in: list), start = CGPoint(x: 40, y: CGFloat(own.top) + 20)
        // Four rows further, 10 points off the middle of one.
        let isDown = start.y < 300, away = CGPoint(x: 40, y: start.y + (isDown ? 170 : -170))
        model.movesSinceReset = []
        model.dragEventsSinceReset = []

        try await mouse.pressAndDrag(from: start, to: away)
        let (held, _) = try await list.snapshot(heldAt: away)
        guard check(
            "\(end.name): before it the item is held", DemoListWindow.isPicture(held, at: away) && list.isLineRight(held, pointer: away) && held.dimmed == [own],
            seen: words(held), wanted: "the picture at \(away.y), a line there, \(words([own])) dimmed"
        ) else { return await mouse.abort() }

        try await end.act()
        var now = try await list.snapshotAfterNextTurn(), frames = 1
        let limit = CACurrentMediaTime() + 2
        while !now.dimmed.isEmpty, CACurrentMediaTime() < limit { now = try await list.snapshotAfterNextTurn(); frames += 1 }
        check(
            "\(end.name): \(end.isAtOnce ? "the next frame shows the list" : "then the list is") as before",
            now.line == nil && now.dimmed.isEmpty && now.marked == [own] && (!end.isAtOnce || frames == 1),
            seen: "\(words(now)) in frame \(frames)", wanted: "\(words([own])) alone, no line, nothing dimmed"
        )
        try await end.after()
        if !end.releasesButton {
            // The rest of the same drag, and its release over another row.
            let further = CGPoint(x: 40, y: away.y + (isDown ? 40 : -40))
            try await mouse.continueDrag(to: further)
            _ = try await mouse.release(at: further)
        }

        // The events come one after the other: when the next item is held, all of the last drag is over.
        // What came in front before this press is over by now, unless it still is there.
        watchKeyboard()
        let lossWatch = end.isAppLoss ? KeyboardLossWatch(list.window) : nil
        defer { lossWatch?.stop() }
        let hadKeyboard = hasKeyboard(list.window)
        try await mouse.pressAndDrag(from: start, to: away)
        let (next, _) = try await list.snapshot(heldAt: away)
        // Of the drag that ended: the next one may have been told to begin by now.
        let ofDrag = Array(model.dragEventsSinceReset.filter { $0 != .targetChanged }.prefix(2))
        check(
            "\(end.name): the app is told of the end, not of a move, and no item moves", ofDrag == [.began, end.event] && model.movesSinceReset.isEmpty && order() == before,
            seen: "\(ofDrag == [.began, end.event] ? "told the end" : "told \(ofDrag)"), \(model.movesSinceReset.count) moves, the order \(order() == before ? "as before" : "changed")",
            wanted: "told the end, 0 moves, the order as before"
        )
        let rows = DemoListWindow.rowsAbove(away.y, scrollOffset: next.scrollOffset, count: before.count), wanted = rows < before.count ? before[rows] : nil
        _ = try await mouse.release(at: away)
        do { try await RunApp.wait("the next drag lands", limit: 2) { !model.movesSinceReset.isEmpty } } catch is RunFailure where end.isAppLoss {}
        if end.isAppLoss {
            let kept = hadKeyboard && lossWatch?.isLost == false && hasKeyboard(list.window)
            if let failure = Self.failureOfNextDrag(hasLanded: !model.movesSinceReset.isEmpty, hadKeyboard: kept, appsInFront: appsInFront) { throw failure }
        }
        let there = try await markedItemRange(in: list), top = Int(DemoListWindow.rowGrabPoint(isDown ? rows - 1 : rows).y) - 20
        check(
            "\(end.name): the next drag starts at once and lands",
            DemoListWindow.isPicture(next, at: away) && model.movesSinceReset.count == 1 && model.movesSinceReset[0].before == wanted && there.top == top && there.height == 40,
            seen: "held: \(DemoListWindow.isPicture(next, at: away)), told \(model.movesSinceReset.count) times, before \(words(model.movesSinceReset.first?.before)), seen at \(words([there]))",
            wanted: "held, told once, before \(words(wanted)), seen from \(top)"
        )
    }

    /// The marked item, when nothing is held and all of it is seen.
    private func markedItemRange(in list: DemoListWindow) async throws -> PixelRange {
        var lastSnapshot: DemoListWindow.WindowSnapshot?
        for _ in 0..<200 {
            let snapshot = try await list.snapshotAfterNextTurn()
            if snapshot.line == nil, snapshot.dimmed.isEmpty, snapshot.marked.count == 1, snapshot.marked[0].height == 40 { return snapshot.marked[0] }
            lastSnapshot = snapshot
            try await Task.sleep(for: .milliseconds(5))
        }
        throw RunFailure("the item is not seen as a whole: \(lastSnapshot.map(words) ?? "")")
    }

    // MARK: Where the list stands still

    /// Also run by a test, in a window beside every screen. That one never has the keyboard.
    /// - Parameter keyboardLosses: the ways in which the window loses it.
    func checkEndingsWhileListStands(_ list: DemoListWindow, _ keys: AppKeyCounter, keyboardLosses: [DragEnding]? = nil) async throws {
        let window = list.window
        try await checkFreshEsc("Esc with nothing held reaches the app", in: window, keys)

        var count = keys.count
        try await checkDragEnding(escapeEnding(in: window), in: list)
        check("Esc in a drag does not reach the app", keys.count == count, seen: "\(keys.count - count) keys", wanted: "0")
        try await checkFreshEsc("Esc after that drag reaches the app again", in: window, keys)

        guard let field = Self.field(in: list.view), window.makeFirstResponder(field), let editor = window.firstResponder as? NSTextView
        else { throw RunFailure("the text field does not take the focus") }
        count = keys.count
        try await checkDragEnding(escapeEnding(in: window, name: "Esc with the focus in a text field"), in: list)
        check(
            "Esc in a drag is not for the text field", keys.count == count && window.firstResponder === editor,
            seen: "\(keys.count - count) keys, the focus \(window.firstResponder === editor ? "still there" : "gone")", wanted: "0 keys, the focus still there"
        )
        window.makeFirstResponder(nil)

        for end in keyboardLosses ?? self.keyboardLossEndings(of: window) { try await checkDragEnding(end, in: list) }
        for (name, offset) in [("a drop left of the window", CGSize(width: -100, height: 0)), ("a drop right of the window", CGSize(width: DemoListWindow.size.width + 20, height: 0))] {
            try await checkDragEnding(DragEnding(name: name, releasesButton: true) {
                guard let from = list.mouse.held else { throw RunFailure("nothing is held") }
                let out = CGPoint(x: from.x + offset.width, y: from.y)
                try await list.mouse.continueDrag(to: out)
                _ = try await list.mouse.release(at: out)
            }, in: list)
        }
        let own = try await markedItemRange(in: list)
        try await checkDragEnding(DragEnding(name: "a drop on its own place", releasesButton: true, event: .droppedWithoutMove) {
            // Not all the way: with the picture right over the row nobody sees that the row is dimmed.
            let isBelow = (list.mouse.held?.y ?? 0) > CGFloat(own.top)
            let back = CGPoint(x: 40, y: CGFloat(own.top) + (isBelow ? 30 : 10))
            try await list.mouse.continueDrag(to: back)
            _ = try await list.mouse.release(at: back)
        }, in: list)
    }

    private func escapeEnding(in window: NSWindow, name: String = "Esc") -> DragEnding {
        DragEnding(name: name, isAtOnce: true) { try AppKeyCounter.sendEscape(.keyDown, in: window) } after: { try AppKeyCounter.sendEscape(.keyUp, in: window) }
    }

    private func checkFreshEsc(_ name: String, in window: NSWindow, _ keys: AppKeyCounter) async throws {
        let count = keys.count
        try AppKeyCounter.sendEscape(.keyDown, in: window)
        try AppKeyCounter.sendEscape(.keyUp, in: window)
        try await check(name, within: 1, wanted: "a key", { keys.count > count }, seen: { "\(keys.count - count) keys" })
    }

    private static func field(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap(field).first
    }

    private func keyboardLossEndings(of window: NSWindow) -> [DragEnding] {
        func makeSmallWindow() -> NSWindow {
            let other = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
            other.isReleasedWhenClosed = false
            return other
        }
        let other = makeSmallWindow(), sheet = makeSmallWindow()
        return [
            DragEnding(name: "another window takes the keyboard") {
                other.level = window.level
                other.setFrameOrigin(CGPoint(x: window.frame.maxX + 20, y: window.frame.minY))
                other.makeKeyAndOrderFront(nil)
                try await RunApp.wait("the other window has the keyboard", limit: 2) { other.isKeyWindow }
            } after: {
                other.orderOut(nil)
                try await RunApp.takeKeyboard(window)
            },
            DragEnding(name: "a sheet opens") {
                window.beginSheet(sheet, completionHandler: nil)
                try await RunApp.wait("the sheet has the keyboard", limit: 2) { sheet.isKeyWindow }
            } after: {
                window.endSheet(sheet)
                try await RunApp.wait("the sheet is gone", limit: 3) { window.attachedSheet == nil && !sheet.isVisible }
                try await RunApp.takeKeyboard(window)
            },
        ]
    }

    // MARK: While the list scrolls

    private func checkWhileItScrolls(_ list: DemoListWindow, _ keys: AppKeyCounter) async throws {
        let nearBottomEdge = CGPoint(x: 40, y: DemoListWindow.size.height - 4), mouse = list.mouse, order = list.model.firstList[0].items.map(\.id)
        func scrollOffset() -> CGFloat { list.scrollOffset ?? -1 }
        func at() -> String { "at \(scrollOffset())" }
        let count = keys.count
        try await mouse.pressAndDrag(from: DemoListWindow.rowGrabPoint(Self.marked), to: nearBottomEdge)
        guard try await check("held at the lower edge the list scrolls", within: 5, wanted: "past 400", { scrollOffset() > 400 }, seen: at) else { return await mouse.abort() }
        try AppKeyCounter.sendEscape(.keyDown, in: list.window)
        let snapshot = try await list.snapshotAfterNextTurn()
        // Its own row is out of sight by then.
        check(
            "Esc while the list scrolls: the next frame shows no picture and no line", snapshot.line == nil && snapshot.marked.isEmpty,
            seen: words(snapshot), wanted: "nothing marked, no line"
        )
        let isStill = try await list.isStill()
        check("Esc while the list scrolls stops it right there", isStill && scrollOffset() == snapshot.scrollOffset, seen: at(), wanted: "at \(snapshot.scrollOffset)")
        try AppKeyCounter.sendEscape(.keyUp, in: list.window)
        // The pointer is still at the edge, and trembles.
        try await mouse.continueDrag(to: CGPoint(x: 44, y: nearBottomEdge.y))
        let isStillThen = try await list.isStill()
        _ = try await mouse.release(at: CGPoint(x: 44, y: nearBottomEdge.y))
        check("the rest of that drag does not scroll", isStillThen && scrollOffset() == snapshot.scrollOffset, seen: at(), wanted: "at \(snapshot.scrollOffset)")

        // Another item, the one under the pointer now.
        let middle = CGPoint(x: 40, y: 330), height = DemoHeights.same.height(of: 0)
        let contentY = middle.y + scrollOffset() - DemoGroup.headingHeight, grabOffsetY = contentY.truncatingRemainder(dividingBy: height)
        list.model.markedItem = order[Int(contentY / height)]
        try await RunApp.wait("the item under the pointer is marked", limit: 2) { list.takeSnapshot()?.marked.count == 1 }
        try await mouse.pressAndDrag(from: middle, to: nearBottomEdge)
        let there = snapshot.scrollOffset
        try await check("the next drag starts at once and scrolls", within: 5, wanted: "past \(there + 50)", { scrollOffset() > there + 50 }, seen: at)
        check(
            "until then the app was told nothing and no Esc", list.model.movesSinceReset.isEmpty && list.model.firstList[0].items.map(\.id) == order && keys.count == count,
            seen: "told \(list.model.movesSinceReset.count) times, \(keys.count - count) keys", wanted: "told 0 times, 0 keys, the order as before"
        )
        let (held, _) = try await list.snapshot(heldAt: nearBottomEdge, grabOffsetY: grabOffsetY)
        check("and shows the item at the pointer", DemoListWindow.isPicture(held, at: nearBottomEdge, grabOffsetY: grabOffsetY), seen: words(held), wanted: "the picture at \(nearBottomEdge.y)")
        _ = try await mouse.release(at: nearBottomEdge)
        try await check("and lands", within: 2, wanted: "told once", { list.model.movesSinceReset.count == 1 }, seen: { "told \(list.model.movesSinceReset.count) times" })
    }

    // MARK: In a sheet that Esc closes

    private func checkInASheet(_ keys: AppKeyCounter) async throws {
        let model = Self.model()
        let (parent, _) = try RunApp.openWindow(Color.clear, size: CGSize(width: DemoListWindow.size.width + 40, height: DemoListWindow.size.height + 40))
        let sheet = NSWindow(contentRect: CGRect(origin: .zero, size: DemoListWindow.size), styleMask: [.titled], backing: .buffered, defer: false)
        sheet.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: CancelContent(model: model, keys: keys) { parent.endSheet(sheet) })
        view.sizingOptions = []
        sheet.contentView = view
        let list = DemoListWindow(model: model, window: sheet, view: view)
        replaceList(with: list)
        defer { parent.orderOut(nil) }
        try await RunApp.takeKeyboard(parent)
        parent.beginSheet(sheet, completionHandler: nil)
        try await RunApp.wait("the sheet has the keyboard", limit: 3) { sheet.isKeyWindow && model.built.inList.now > 0 && list.scrollView != nil }
        let isStill = try await list.isStill()
        guard isStill else { throw RunFailure("the list in the sheet does not stand still") }

        let count = keys.count
        try await checkDragEnding(DragEnding(name: "Esc kept down in a sheet", isAtOnce: true) { try AppKeyCounter.sendEscape(.keyDown, in: sheet) } after: {
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(33))
                try AppKeyCounter.sendEscape(.keyDown, in: sheet, isRepeat: true)
            }
            try AppKeyCounter.sendEscape(.keyUp, in: sheet)
        }, in: list)
        check(
            "Esc kept down for a second leaves the sheet open", parent.attachedSheet === sheet && keys.count == count,
            seen: "\(parent.attachedSheet === sheet ? "open" : "closed"), \(keys.count - count) keys", wanted: "open, 0 keys"
        )
        try AppKeyCounter.sendEscape(.keyDown, in: sheet)
        try AppKeyCounter.sendEscape(.keyUp, in: sheet)
        try await check("a new Esc closes it", within: 2, wanted: "closed", { parent.attachedSheet == nil }, seen: { parent.attachedSheet == nil ? "closed" : "open" })
        if parent.attachedSheet != nil { parent.endSheet(sheet) }
        try await RunApp.wait("the sheet is gone", limit: 3) { !sheet.isVisible }
    }

    // MARK: The app

    /// Hides the demo, so that the system gives the keyboard to the app that had it before, as at the end of every
    /// run. No window of another app is changed.
    private func checkAppLoss(_ list: DemoListWindow) async throws {
        let window = list.window
        try await checkDragEnding(DragEnding(name: "the app loses the keyboard", isAppLoss: true) {
            NSApp.hide(nil)
            try await RunApp.wait("the demo is hidden and not active", limit: 3) { NSApp.isHidden && !NSApp.isActive }
            NSApp.unhideWithoutActivation()
            try await RunApp.wait("the demo is shown again", limit: 3) { !NSApp.isHidden && window.isVisible }
        } after: {
            self.watchKeyboard()
            do { try await RunApp.takeKeyboard(window) } catch let timeout as RunFailure {
                throw Self.keyboardNotReturnedFailure(appsInFront: self.appsInFront, timeout: timeout)
            }
        }, in: list)
    }

    /// Why the step in which the app loses the keyboard fails, or `nil` if the next drag landed.
    /// - Parameters:
    ///   - hadKeyboard: whether the demo was active with its window the key one, from the press to the end of the wait.
    ///   - appsInFront: the other apps that were in front meanwhile. With one of them the demo
    ///     did not have the keyboard either.
    static func failureOfNextDrag(hasLanded: Bool, hadKeyboard: Bool, appsInFront: [String]) -> RunFailure? {
        if hasLanded { return nil }
        return hadKeyboard && appsInFront.isEmpty ? RunFailure("the next drag did not land") : keyboardNotReturnedFailure(appsInFront: appsInFront)
    }

    /// - Parameter timeout: what was waited for in vain, when it was the keyboard itself.
    static func keyboardNotReturnedFailure(appsInFront: [String], timeout: RunFailure? = nil) -> RunFailure {
        let apps = appsInFront.isEmpty ? "" : ". In front was: \(appsInFront.joined(separator: ", "))"
        let wait = timeout.map { ". \($0.message)" } ?? ""
        return RunFailure("macOS did not give the keyboard back, so it is not known whether the next drag lands\(apps)\(wait)")
    }

    // MARK: Words

    private func words(_ snapshot: DemoListWindow.WindowSnapshot) -> String {
        "line \(snapshot.line.map { "\($0)" } ?? "none"), marked \(words(snapshot.marked)), dimmed \(words(snapshot.dimmed))"
    }
    private func words(_ ranges: [PixelRange]) -> String { ranges.isEmpty ? "none" : ranges.map { "\($0.top)-\($0.bottom)" }.joined(separator: " and ") }
    private func words(_ before: Int?) -> String { before.map { "Item \($0)" } ?? "none" }
}

/// Notes a loss of the keyboard, also one that is over before anybody asks.
private final class KeyboardLossWatch {
    private(set) var isLost = false
    private var notices: [any NSObjectProtocol] = []

    init(_ window: NSWindow) {
        notices = [(NSWindow.didResignKeyNotification, window), (NSApplication.didResignActiveNotification, NSApplication.shared)].map { name, sender in
            NotificationCenter.default.addObserver(forName: name, object: sender, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.isLost = true }
            }
        }
    }

    func stop() { notices.forEach(NotificationCenter.default.removeObserver) }
}

/// Counts the keys that get as far as the app: what a drag takes for itself never does.
final class AppKeyCounter {
    /// The first in an app to be asked about a key, before the window and its views.
    private nonisolated final class Menu: NSMenu {
        var count = 0
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            count += 1
            return super.performKeyEquivalent(with: event)
        }
    }
    private let menu = Menu(), before = NSApplication.shared.mainMenu
    /// How often the button that Esc stands for was pressed.
    var closeButtonPresses = 0
    var count: Int { menu.count + closeButtonPresses }

    init() { NSApplication.shared.mainMenu = menu }
    func stop() { NSApplication.shared.mainMenu = before }

    /// Given to the app here and now, the way it handles each key from its queue. During a drag it handles none of
    /// those: a key that is really pressed then is found by asking the keyboard, which no check can press.
    static func sendEscape(_ type: NSEvent.EventType, in window: NSWindow, isRepeat: Bool = false) throws {
        guard let event = NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: isRepeat, keyCode: 53
        ) else { throw RunFailure("no key event could be made") }
        NSApplication.shared.sendEvent(event)
    }
}

/// The list with a text field and a button that Esc stands for, both beside the column that is read and the way
/// of the pointer.
struct CancelContent: View {
    let model: DemoModel
    let keys: AppKeyCounter
    var close: () -> Void = {}
    @State private var text = "text"

    var body: some View {
        DemoListWindow.content(model)
            .overlay(alignment: .bottomLeading) { TextField("", text: $text).frame(width: 60).padding(.leading, 80) }
            .overlay(alignment: .bottomTrailing) { Button("Close") { keys.closeButtonPresses += 1; close() }.keyboardShortcut(.cancelAction) }
    }
}
