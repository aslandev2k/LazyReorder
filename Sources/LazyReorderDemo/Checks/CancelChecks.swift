import AppKit
import SwiftUI

/// What ends a drag without a move, and that nothing of it is left.
extension CheckRun {
    func checkCancel() async throws {
        let keys = AppKeys()
        defer { keys.stop() }
        try await checkInPlace(try await showCancel(keys), keys)
        try await checkWhileItScrolls(try await showCancel(keys, items: 300), keys)
        try await checkInASheet(keys)
        // The last one: the system may not give the keyboard back without a click.
        try await checkAppLoss(try await showCancel(keys))
    }

    static let marked = 5

    static func model(items: Int = 60) -> DemoModel {
        let lists = DemoLists(long: DemoGroup.sample(items: items, groups: 1, heights: .same), short: [])
        let model = DemoModel(lists: lists, way: .library, markedItem: marked, look: DemoLook(hasSecondList: false, hasPulse: false))
        model.showsScrollers = false
        return model
    }

    private func showCancel(_ keys: AppKeys, items: Int = 60) async throws -> CheckList {
        try await show(Self.model(items: items)) { CancelContent(model: $0, keys: keys) }
    }

    // MARK: One end of a drag

    /// How a drag ends without a move.
    struct End {
        let name: String
        /// Whether it is handled right here, so that the very next frame has to be right. The others wait in the
        /// queue of the app or for the system: then the first frame that is seen with nothing dimmed has to be right.
        var isAtOnce = false
        /// Whether the button is up after it.
        var isRelease = false
        /// Whether the app loses the keyboard. macOS does not always give it back, and then a drag that does not land
        /// says nothing about the library.
        var isAppLoss = false
        let act: () async throws -> Void
        /// What is left to do before the next drag, such as to let the key go.
        var after: () async throws -> Void = {}
    }

    /// Drags the marked item away, ends that, and drags it again right after, this time to land.
    func checkEnd(_ end: End, in list: CheckList) async throws {
        let hand = list.hand, model = list.model
        func order() -> [Int] { model.long[0].items.map(\.id) }
        let before = order(), own = try await row(in: list), start = CGPoint(x: 40, y: CGFloat(own.top) + 20)
        // Four rows further, 10 points off the middle of one.
        let isDown = start.y < 300, away = CGPoint(x: 40, y: start.y + (isDown ? 170 : -170))
        model.calls = []

        try await hand.drag(from: start, to: away)
        let (held, _) = try await list.look(heldAt: away)
        guard check(
            "\(end.name): before it the item is held", CheckList.isPicture(held, at: away) && list.isLineRight(held, pointer: away) && held.dimmed == [own],
            seen: words(held), wanted: "the picture at \(away.y), a line there, \(words([own])) dimmed"
        ) else { return await hand.abort() }

        try await end.act()
        var now = try await list.look(), frames = 1
        let limit = CACurrentMediaTime() + 2
        while !now.dimmed.isEmpty, CACurrentMediaTime() < limit { now = try await list.look(); frames += 1 }
        check(
            "\(end.name): \(end.isAtOnce ? "the next frame shows the list" : "then the list is") as before",
            now.line == nil && now.dimmed.isEmpty && now.marked == [own] && (!end.isAtOnce || frames == 1),
            seen: "\(words(now)) in frame \(frames)", wanted: "\(words([own])) alone, no line, nothing dimmed"
        )
        try await end.after()
        if !end.isRelease {
            // The rest of the same drag, and its release over another row.
            let further = CGPoint(x: 40, y: away.y + (isDown ? 40 : -40))
            try await hand.move(to: further)
            _ = try await hand.letGo(at: further)
        }

        // The events come one after the other: when the next item is held, all of the last drag is over.
        // What came in front before this press is over by now, unless it still is there.
        watchKeyboard()
        let notices = end.isAppLoss ? KeyboardNotices(list.window) : nil
        defer { notices?.stop() }
        let hadKeyboard = hasKeyboard(list.window)
        try await hand.drag(from: start, to: away)
        let (next, _) = try await list.look(heldAt: away)
        check(
            "\(end.name): the app is told nothing and no item moves", model.calls.isEmpty && order() == before,
            seen: "told \(model.calls.count) times, the order \(order() == before ? "as before" : "changed")", wanted: "told 0 times, the order as before"
        )
        let rows = CheckList.rowsAbove(away.y, place: next.place, count: before.count), wanted = rows < before.count ? before[rows] : nil
        _ = try await hand.letGo(at: away)
        do { try await RunApp.wait("the next drag lands", limit: 2) { !model.calls.isEmpty } } catch is RunFailure where end.isAppLoss {}
        if end.isAppLoss {
            let kept = hadKeyboard && notices?.isLost == false && hasKeyboard(list.window)
            if let failure = Self.failure(hasLanded: !model.calls.isEmpty, hadKeyboard: kept, front: front) { throw failure }
        }
        let there = try await row(in: list), top = Int(CheckList.row(isDown ? rows - 1 : rows).y) - 20
        check(
            "\(end.name): the next drag starts at once and lands",
            CheckList.isPicture(next, at: away) && model.calls.count == 1 && model.calls[0].before == wanted && there.top == top && there.height == 40,
            seen: "held: \(CheckList.isPicture(next, at: away)), told \(model.calls.count) times, before \(words(model.calls.first?.before)), seen at \(words([there]))",
            wanted: "held, told once, before \(words(wanted)), seen from \(top)"
        )
    }

    /// The marked item, when nothing is held and all of it is seen.
    private func row(in list: CheckList) async throws -> PixelRange {
        var last: CheckList.Look?
        for _ in 0..<200 {
            let look = try await list.look()
            if look.line == nil, look.dimmed.isEmpty, look.marked.count == 1, look.marked[0].height == 40 { return look.marked[0] }
            last = look
            try await Task.sleep(for: .milliseconds(5))
        }
        throw RunFailure("the item is not seen as a whole: \(last.map(words) ?? "")")
    }

    // MARK: Where the list stands still

    /// Also run by a test, in a window beside every screen. That one never has the keyboard.
    /// - Parameter losses: the ways in which the window loses it.
    func checkInPlace(_ list: CheckList, _ keys: AppKeys, losses: [End]? = nil) async throws {
        let window = list.window
        try await checkFreshEsc("Esc with nothing held reaches the app", in: window, keys)

        var count = keys.count
        try await checkEnd(esc(in: window), in: list)
        check("Esc in a drag does not reach the app", keys.count == count, seen: "\(keys.count - count) keys", wanted: "0")
        try await checkFreshEsc("Esc after that drag reaches the app again", in: window, keys)

        guard let field = Self.field(in: list.view), window.makeFirstResponder(field), let editor = window.firstResponder as? NSTextView
        else { throw RunFailure("the text field does not take the focus") }
        count = keys.count
        try await checkEnd(esc(in: window, name: "Esc with the focus in a text field"), in: list)
        check(
            "Esc in a drag is not for the text field", keys.count == count && window.firstResponder === editor,
            seen: "\(keys.count - count) keys, the focus \(window.firstResponder === editor ? "still there" : "gone")", wanted: "0 keys, the focus still there"
        )
        window.makeFirstResponder(nil)

        for end in losses ?? self.losses(of: window) { try await checkEnd(end, in: list) }
        for (name, way) in [("a drop left of the window", CGSize(width: -100, height: 0)), ("a drop right of the window", CGSize(width: CheckList.size.width + 20, height: 0))] {
            try await checkEnd(End(name: name, isRelease: true) {
                guard let from = list.hand.held else { throw RunFailure("nothing is held") }
                let out = CGPoint(x: from.x + way.width, y: from.y)
                try await list.hand.move(to: out)
                _ = try await list.hand.letGo(at: out)
            }, in: list)
        }
        let own = try await row(in: list)
        try await checkEnd(End(name: "a drop on its own place", isRelease: true) {
            // Not all the way: with the picture right over the row nobody sees that the row is dimmed.
            let isBelow = (list.hand.held?.y ?? 0) > CGFloat(own.top)
            let back = CGPoint(x: 40, y: CGFloat(own.top) + (isBelow ? 30 : 10))
            try await list.hand.move(to: back)
            _ = try await list.hand.letGo(at: back)
        }, in: list)
    }

    private func esc(in window: NSWindow, name: String = "Esc") -> End {
        End(name: name, isAtOnce: true) { try AppKeys.esc(.keyDown, in: window) } after: { try AppKeys.esc(.keyUp, in: window) }
    }

    private func checkFreshEsc(_ name: String, in window: NSWindow, _ keys: AppKeys) async throws {
        let count = keys.count
        try AppKeys.esc(.keyDown, in: window)
        try AppKeys.esc(.keyUp, in: window)
        try await check(name, within: 1, wanted: "a key", { keys.count > count }, seen: { "\(keys.count - count) keys" })
    }

    private static func field(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap(field).first
    }

    private func losses(of window: NSWindow) -> [End] {
        func small() -> NSWindow {
            let other = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
            other.isReleasedWhenClosed = false
            return other
        }
        let other = small(), sheet = small()
        return [
            End(name: "another window takes the keyboard") {
                other.level = window.level
                other.setFrameOrigin(CGPoint(x: window.frame.maxX + 20, y: window.frame.minY))
                other.makeKeyAndOrderFront(nil)
                try await RunApp.wait("the other window has the keyboard", limit: 2) { other.isKeyWindow }
            } after: {
                other.orderOut(nil)
                try await RunApp.takeKeyboard(window)
            },
            End(name: "a sheet opens") {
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

    private func checkWhileItScrolls(_ list: CheckList, _ keys: AppKeys) async throws {
        let low = CGPoint(x: 40, y: CheckList.size.height - 4), hand = list.hand, order = list.model.long[0].items.map(\.id)
        func place() -> CGFloat { list.place ?? -1 }
        func at() -> String { "at \(place())" }
        let count = keys.count
        try await hand.drag(from: CheckList.row(Self.marked), to: low)
        guard try await check("held at the lower edge the list scrolls", within: 5, wanted: "past 400", { place() > 400 }, seen: at) else { return await hand.abort() }
        try AppKeys.esc(.keyDown, in: list.window)
        let look = try await list.look()
        // Its own row is out of sight by then.
        check(
            "Esc while the list scrolls: the next frame shows no picture and no line", look.line == nil && look.marked.isEmpty,
            seen: words(look), wanted: "nothing marked, no line"
        )
        let isStill = try await list.isStill()
        check("Esc while the list scrolls stops it right there", isStill && place() == look.place, seen: at(), wanted: "at \(look.place)")
        try AppKeys.esc(.keyUp, in: list.window)
        // The pointer is still at the edge, and trembles.
        try await hand.move(to: CGPoint(x: 44, y: low.y))
        let isStillThen = try await list.isStill()
        _ = try await hand.letGo(at: CGPoint(x: 44, y: low.y))
        check("the rest of that drag does not scroll", isStillThen && place() == look.place, seen: at(), wanted: "at \(look.place)")

        // Another item, the one under the pointer now.
        let middle = CGPoint(x: 40, y: 330), height = DemoHeights.same.height(of: 0)
        let way = middle.y + place() - DemoGroup.headingHeight, grip = way.truncatingRemainder(dividingBy: height)
        list.model.markedItem = order[Int(way / height)]
        try await RunApp.wait("the item under the pointer is marked", limit: 2) { list.read()?.marked.count == 1 }
        try await hand.drag(from: middle, to: low)
        let there = look.place
        try await check("the next drag starts at once and scrolls", within: 5, wanted: "past \(there + 50)", { place() > there + 50 }, seen: at)
        check(
            "until then the app was told nothing and no Esc", list.model.calls.isEmpty && list.model.long[0].items.map(\.id) == order && keys.count == count,
            seen: "told \(list.model.calls.count) times, \(keys.count - count) keys", wanted: "told 0 times, 0 keys, the order as before"
        )
        let (held, _) = try await list.look(heldAt: low, grip: grip)
        check("and shows the item at the pointer", CheckList.isPicture(held, at: low, grip: grip), seen: words(held), wanted: "the picture at \(low.y)")
        _ = try await hand.letGo(at: low)
        try await check("and lands", within: 2, wanted: "told once", { list.model.calls.count == 1 }, seen: { "told \(list.model.calls.count) times" })
    }

    // MARK: In a sheet that Esc closes

    private func checkInASheet(_ keys: AppKeys) async throws {
        let model = Self.model()
        let (parent, _) = try RunApp.window(Color.clear, size: CGSize(width: CheckList.size.width + 40, height: CheckList.size.height + 40))
        let sheet = NSWindow(contentRect: CGRect(origin: .zero, size: CheckList.size), styleMask: [.titled], backing: .buffered, defer: false)
        sheet.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: CancelContent(model: model, keys: keys) { parent.endSheet(sheet) })
        view.sizingOptions = []
        sheet.contentView = view
        let list = CheckList(model: model, window: sheet, view: view)
        take(list)
        defer { parent.orderOut(nil) }
        try await RunApp.takeKeyboard(parent)
        parent.beginSheet(sheet, completionHandler: nil)
        try await RunApp.wait("the sheet has the keyboard", limit: 3) { sheet.isKeyWindow && model.built.inList.now > 0 && list.scroller != nil }
        let isStill = try await list.isStill()
        guard isStill else { throw RunFailure("the list in the sheet does not stand still") }

        let count = keys.count
        try await checkEnd(End(name: "Esc kept down in a sheet", isAtOnce: true) { try AppKeys.esc(.keyDown, in: sheet) } after: {
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(33))
                try AppKeys.esc(.keyDown, in: sheet, isRepeat: true)
            }
            try AppKeys.esc(.keyUp, in: sheet)
        }, in: list)
        check(
            "Esc kept down for a second leaves the sheet open", parent.attachedSheet === sheet && keys.count == count,
            seen: "\(parent.attachedSheet === sheet ? "open" : "closed"), \(keys.count - count) keys", wanted: "open, 0 keys"
        )
        try AppKeys.esc(.keyDown, in: sheet)
        try AppKeys.esc(.keyUp, in: sheet)
        try await check("a new Esc closes it", within: 2, wanted: "closed", { parent.attachedSheet == nil }, seen: { parent.attachedSheet == nil ? "closed" : "open" })
        if parent.attachedSheet != nil { parent.endSheet(sheet) }
        try await RunApp.wait("the sheet is gone", limit: 3) { !sheet.isVisible }
    }

    // MARK: The app

    /// Hides the demo, so that the system gives the keyboard to the app that had it before, as at the end of every
    /// run. No window of another app is changed.
    private func checkAppLoss(_ list: CheckList) async throws {
        let window = list.window
        try await checkEnd(End(name: "the app loses the keyboard", isAppLoss: true) {
            NSApp.hide(nil)
            try await RunApp.wait("the demo is hidden and not active", limit: 3) { NSApp.isHidden && !NSApp.isActive }
            NSApp.unhideWithoutActivation()
            try await RunApp.wait("the demo is shown again", limit: 3) { !NSApp.isHidden && window.isVisible }
        } after: {
            self.watchKeyboard()
            do { try await RunApp.takeKeyboard(window) } catch let timeout as RunFailure {
                throw Self.noKeyboard(front: self.front, timeout: timeout)
            }
        }, in: list)
    }

    /// Why the step in which the app loses the keyboard fails, or `nil` if the next drag landed.
    /// - Parameters:
    ///   - hadKeyboard: whether the demo was active with its window the key one, from the press to the end of the wait.
    ///   - front: the other apps that were in front meanwhile. With one of them the demo did not have the keyboard either.
    static func failure(hasLanded: Bool, hadKeyboard: Bool, front: [String]) -> RunFailure? {
        if hasLanded { return nil }
        return hadKeyboard && front.isEmpty ? RunFailure("the next drag did not land") : noKeyboard(front: front)
    }

    /// - Parameter timeout: what was waited for in vain, when it was the keyboard itself.
    static func noKeyboard(front: [String], timeout: RunFailure? = nil) -> RunFailure {
        let apps = front.isEmpty ? "" : ". In front was: \(front.joined(separator: ", "))"
        let wait = timeout.map { ". \($0.message)" } ?? ""
        return RunFailure("macOS did not give the keyboard back, so it is not known whether the next drag lands\(apps)\(wait)")
    }

    // MARK: Words

    private func words(_ look: CheckList.Look) -> String {
        "line \(look.line.map { "\($0)" } ?? "none"), marked \(words(look.marked)), dimmed \(words(look.dimmed))"
    }
    private func words(_ ranges: [PixelRange]) -> String { ranges.isEmpty ? "none" : ranges.map { "\($0.top)-\($0.bottom)" }.joined(separator: " and ") }
    private func words(_ before: Int?) -> String { before.map { "Item \($0)" } ?? "none" }
}

/// Notes a loss of the keyboard, also one that is over before anybody asks.
private final class KeyboardNotices {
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
final class AppKeys {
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
    var closes = 0
    var count: Int { menu.count + closes }

    init() { NSApplication.shared.mainMenu = menu }
    func stop() { NSApplication.shared.mainMenu = before }

    /// Given to the app here and now, the way it handles each key from its queue. During a drag it handles none of
    /// those: a key that is really pressed then is found by asking the keyboard, which no check can press.
    static func esc(_ type: NSEvent.EventType, in window: NSWindow, isRepeat: Bool = false) throws {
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
    let keys: AppKeys
    var close: () -> Void = {}
    @State private var text = "text"

    var body: some View {
        CheckList.content(model)
            .overlay(alignment: .bottomLeading) { TextField("", text: $text).frame(width: 60).padding(.leading, 80) }
            .overlay(alignment: .bottomTrailing) { Button("Close") { keys.closes += 1; close() }.keyboardShortcut(.cancelAction) }
    }
}
