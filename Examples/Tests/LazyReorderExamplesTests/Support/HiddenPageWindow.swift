import AppKit
import SwiftUI
import Testing

/// A page in a window beside every screen, never in front, driven by mouse and key events as the app gets them.
///
/// ```swift
/// let page = try await HiddenPageWindow(KanbanPage())
/// defer { page.close() }
/// try await page.hold("PAY-142", at: try page.point(in: "PAY-139", y: 0.25))
/// try await page.writePicture(named: "kanban-held")
/// try await page.release()
/// ```
///
/// Where an item is it reads from the accessibility tree, so a page needs no mark for the tests: see `frame(of:)`.
///
/// What a hidden window can't do:
/// - A material or a glass does not show in a picture what is under it: a material is a flat fill there, glass a
///   pale shape. So a page paints with colors. Filters on its own views, such as `blur` or `saturation`, are drawn.
/// - A list does not scroll by itself while an item is held near its edge: that takes the frames of a display.
/// - No right click: a context menu would wait for the user. Make the move of the menu in a test of the rule.
/// - A popover would be moved onto a screen by the system: don't open one.
final class HiddenPageWindow {
    let size: CGSize
    let window: NSWindow
    let host: NSView
    /// Where the pointer was last, from the top left corner of the page.
    private var pointer = CGPoint.zero

    /// - Parameters:
    ///   - appearance: how the window is set. The examples are dark; light is for the test that the app stays so.
    ///   - hasTitleBar: a window with a transparent title bar over the page, as the app's window has.
    init(
        _ page: some View, size: CGSize = CGSize(width: 1_100, height: 720), appearance: NSAppearance.Name = .darkAqua,
        hasTitleBar: Bool = false
    ) async throws {
        Self.askForTheAccessibilityTree()
        self.size = size
        window = PageEventWindow(
            contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
            styleMask: hasTitleBar ? [.titled, .fullSizeContentView] : [.borderless], backing: .buffered, defer: false
        )
        // A window with a title bar is made on a screen, whatever place it was given.
        window.setFrameOrigin(CGPoint(x: -20_000, y: -20_000))
        try #require(window.screen == nil, "the window of a test is never on a screen")
        window.titlebarAppearsTransparent = hasTitleBar
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        let view = NSHostingView(rootView: page.frame(maxWidth: .infinity, maxHeight: .infinity)
            // Without it the picture of a page with no background of its own is clear.
            .background { Color(nsColor: .windowBackgroundColor).ignoresSafeArea() })
        view.sizingOptions = []
        host = view
        window.contentView = view
        window.orderFrontRegardless()
        try await waitUntilStill()
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    // MARK: The mouse

    func press(at point: CGPoint) async throws {
        pointer = point
        try await send(.leftMouseDown)
    }

    /// In a few steps from where the pointer is. The last one comes twice: with the second the line is there.
    func drag(to point: CGPoint) async throws {
        let start = pointer
        for fraction in [0.1, 0.5, 0.9, 1, 1] {
            pointer = CGPoint(x: start.x + (point.x - start.x) * fraction, y: start.y + (point.y - start.y) * fraction)
            try await send(.leftMouseDragged)
        }
    }

    func release() async throws { try await send(.leftMouseUp) }

    /// Takes the item at its middle and holds it at `point`.
    func hold(_ name: String, at point: CGPoint) async throws {
        try await press(at: try self.point(in: name))
        try await drag(to: point)
    }

    func dragAndDrop(_ name: String, to point: CGPoint) async throws {
        try await hold(name, at: point)
        try await release()
    }

    func click(_ name: String) async throws {
        try await press(at: try point(in: name))
        try await release()
    }

    private func send(_ type: NSEvent.EventType) async throws {
        let event = try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: pointer.x, y: size.height - pointer.y), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        ))
        window.sendEvent(event)
        try await waitUntilStill()
    }

    // MARK: The keyboard

    /// Cancels a drag. It goes through the app, where the library listens for it.
    func pressEscape() async throws {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            NSApplication.shared.sendEvent(try keyEvent(type, "\u{1b}", code: 53))
        }
        try await waitUntilStill()
    }

    /// A key, to what has the keyboard, or with Command to the shortcuts of the page. It takes the key codes of a US
    /// keyboard.
    func pressKey(_ key: KeyEquivalent, modifiers: EventModifiers = []) async throws {
        let isArrow = [KeyEquivalent.upArrow, .downArrow, .leftArrow, .rightArrow].contains(key)
        let code = try #require(Self.keyCodes[key.character], "no code for the key \(key.character)")
        var flags: NSEvent.ModifierFlags = isArrow ? [.function, .numericPad] : []
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.command) {
            // A shortcut is matched right only for an event as the keyboard makes it.
            let made = try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true))
            made.flags = CGEventFlags(rawValue: UInt64(flags.rawValue))
            window.performKeyEquivalent(with: try #require(NSEvent(cgEvent: made)))
        } else {
            let characters = key == .delete ? "\u{7f}" : String(key.character)
            for type in [NSEvent.EventType.keyDown, .keyUp] { window.sendEvent(try keyEvent(type, characters, code: code, flags: flags)) }
        }
        try await waitUntilStill()
    }

    /// Types into the text field that has the keyboard: click it first.
    func type(_ text: String) async throws {
        for character in text {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                window.sendEvent(try keyEvent(type, String(character), code: Self.keyCodes[character] ?? 0))
            }
        }
        try await waitUntilStill()
    }

    private func keyEvent(
        _ type: NSEvent.EventType, _ characters: String, code: CGKeyCode, flags: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: code
        ))
    }

    private static let keyCodes: [Character: CGKeyCode] = {
        var codes: [Character: CGKeyCode] = [
            KeyEquivalent.return.character: 36, KeyEquivalent.tab.character: 48, KeyEquivalent.space.character: 49,
            KeyEquivalent.delete.character: 51, KeyEquivalent.leftArrow.character: 123,
            KeyEquivalent.rightArrow.character: 124, KeyEquivalent.downArrow.character: 125, KeyEquivalent.upArrow.character: 126,
        ]
        let letters: [CGKeyCode] = [0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6]
        for (letter, code) in zip("abcdefghijklmnopqrstuvwxyz", letters) { codes[letter] = code }
        let digits: [CGKeyCode] = [29, 18, 19, 20, 21, 23, 22, 26, 28, 25]
        for (digit, code) in zip("0123456789", digits) { codes[digit] = code }
        return codes
    }()

    // MARK: Waiting

    /// Waits until something is so. A test that fails here names what was missing.
    func waitUntil(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, _ isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(3)
        while !isSo(), .now < end {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(4))
        }
        let isMet = isSo()
        #expect(isMet, what, sourceLocation: sourceLocation)
    }

    /// Waits until what the page says, and where, has stood still for some turns. An event tells of no end of its
    /// work, and after some nothing is to happen: these turns are also the time in which something could come.
    func waitUntilStill() async throws {
        let end = ContinuousClock.now + .seconds(5)
        var last = shownElements, stillTurns = 0
        while stillTurns < 5 {
            guard ContinuousClock.now < end else {
                Issue.record("the page did not stand still")
                return
            }
            try await Task.sleep(for: .milliseconds(8))
            host.layoutSubtreeIfNeeded()
            let now = shownElements
            stillTurns = now == last ? stillTurns + 1 : 0
            last = now
        }
    }
}

/// It tells the app's current event, which the library looks at, and stays where it is put, with a title bar too.
private final class PageEventWindow: NSWindow {
    private var event: NSEvent?
    override var currentEvent: NSEvent? { event }

    override func sendEvent(_ event: NSEvent) {
        self.event = event
        super.sendEvent(event)
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
