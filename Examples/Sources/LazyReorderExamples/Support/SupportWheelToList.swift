import AppKit
import SwiftUI

/// Refers to the scroll view of one person's list, as a view inside the list tells it. Not one that is looked for in the window:
/// the app keeps the pages that were opened before in there, with their lists, under the shown one.
final class SupportListScrollViewReference {
    fileprivate weak var viewInList: NSView?
    var scrollView: NSScrollView? { viewInList?.enclosingScrollView }
}

/// Lies behind the rows of a list, and is how its scroll view is found.
struct SupportListScrollViewFinder: NSViewRepresentable {
    let listScrollViewReference: SupportListScrollViewReference

    func makeNSView(context: Context) -> NSView {
        let view = UnhitView()
        listScrollViewReference.viewInList = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class UnhitView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// For what covers a person's list and keeps clicks from it: the wheel still turns the list. SwiftUI can't pass on the
/// one and keep the other, so a view of AppKit lies on top, and is there for the wheel alone.
struct SupportWheelToList: ViewModifier {
    let listScrollViewReference: SupportListScrollViewReference

    func body(content: Content) -> some View {
        content.overlay { WheelOnlyOverlay(listScrollViewReference: listScrollViewReference).accessibilityHidden(true) }
    }

    private struct WheelOnlyOverlay: NSViewRepresentable {
        let listScrollViewReference: SupportListScrollViewReference

        func makeNSView(context: Context) -> WheelOnlyView { WheelOnlyView() }
        func updateNSView(_ view: WheelOnlyView, context: Context) { view.listScrollViewReference = listScrollViewReference }
    }

    private final class WheelOnlyView: NSView {
        var listScrollViewReference: SupportListScrollViewReference?

        /// For the wheel, what is here is the list below. For all else there is nothing here.
        override func hitTest(_ point: NSPoint) -> NSView? {
            guard window?.currentEvent?.type == .scrollWheel, frame.contains(point) else { return nil }
            return listScrollViewReference?.scrollView
        }
    }
}
