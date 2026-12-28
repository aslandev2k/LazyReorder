import AppKit
import Testing

/// One thing the page says to VoiceOver, and where it is, from the top left corner of the page.
struct ShownElement: Equatable {
    let identifier: String
    let label: String
    let value: String
    let title: String
    /// What a text field shows while it is empty.
    let placeholder: String
    let frame: CGRect

    var texts: [String] { [identifier, label, value, title, placeholder].filter { !$0.isEmpty } }
}

extension HiddenPageWindow {
    /// SwiftUI builds the accessibility tree only while somebody who reads the screen asks for it. This says that
    /// somebody does, to this process alone. The call that says it is old, so it is named by its selector.
    static func askForTheAccessibilityTree() {
        NSApplication.shared.perform(
            NSSelectorFromString("accessibilitySetValue:forAttribute:"),
            with: NSNumber(value: true), with: "AXEnhancedUserInterface" as NSString
        )
    }

    /// All that is seen on the page and says something, in the order of the tree.
    var shownElements: [ShownElement] {
        var found: [ShownElement] = []
        collect(host, into: &found)
        return found
    }

    private func collect(_ object: NSObject, into found: inout [ShownElement]) {
        func value(_ key: String) -> Any? { object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil }
        if let onScreen = (value("accessibilityFrame") as? NSValue)?.rectValue {
            let inWindow = window.convertFromScreen(onScreen)
            let frame = CGRect(x: inWindow.minX, y: size.height - inWindow.maxY, width: inWindow.width, height: inWindow.height)
            let element = ShownElement(
                identifier: value("accessibilityIdentifier") as? String ?? "", label: value("accessibilityLabel") as? String ?? "",
                value: value("accessibilityValue") as? String ?? "", title: value("accessibilityTitle") as? String ?? "",
                placeholder: value("accessibilityPlaceholderValue") as? String ?? "", frame: frame
            )
            // A lazy list says of rows that are not seen too, somewhere far off.
            if !element.texts.isEmpty, !frame.isEmpty, frame.intersects(CGRect(origin: .zero, size: size)) { found.append(element) }
        }
        var children = value("accessibilityChildren") as? [NSObject] ?? []
        // The rows of a sidebar are told of with nothing in them: their views have it.
        if let view = object as? NSView, children.isEmpty || view is NSTableView { children = view.subviews }
        for child in children { collect(child, into: &found) }
    }

    /// Where an item is. By its accessibility identifier first, all that has it taken together, as a row with several
    /// texts; else the first thing whose label, value, title or placeholder is just `name`.
    ///
    /// So give a row `.accessibilityElement(children: .combine)` and `.accessibilityIdentifier`, as a page that is
    /// read out well has: then its frame is the row's, and a point in its upper or lower half means what it says.
    func frame(of name: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> CGRect {
        let found = shownFrame(of: name)
        let shown = shownElements.flatMap(\.texts)
        return try #require(found, "\(name) is not shown. Shown: \(shown)", sourceLocation: sourceLocation)
    }

    /// The same for an item that may not be there: `nil` then, and no failure of the test.
    func shownFrame(of name: String) -> CGRect? {
        let elements = shownElements
        let named = elements.filter { $0.identifier == name }
        if let first = named.first { return named.reduce(first.frame) { $0.union($1.frame) } }
        return elements.first { $0.texts.contains(name) }?.frame
    }

    /// A point in an item, by its share of the width and the height.
    func point(in name: String, x: CGFloat = 0.5, y: CGFloat = 0.5, sourceLocation: SourceLocation = #_sourceLocation) throws -> CGPoint {
        let frame = try frame(of: name, sourceLocation: sourceLocation)
        return CGPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y)
    }

    /// Whether something the page says has `text` in it.
    func isShown(_ text: String) -> Bool {
        shownElements.contains { element in element.texts.contains { $0.contains(text) } }
    }
}
