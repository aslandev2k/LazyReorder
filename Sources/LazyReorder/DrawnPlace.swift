import SwiftUI

extension View {
    /// Tells where this view is drawn, also while the app animates it.
    ///
    /// For a view that is upright in the space: one place is told for each step of a scroll, so it is read once.
    func onDrawnPlaceChange<Space: Hashable & Sendable>(in space: Space, _ told: @escaping (DrawnPlace) -> Void) -> some View {
        overDrawn {
            Color.clear.overlay(alignment: .bottom) { DrawnEdge { DrawnPlace(edge: $0, in: space) } told: { told($0) } }
        }
    }

    /// Tells the box around this view as it is drawn, also turned or mirrored.
    ///
    /// All four corners are those of its two edges, so the box is the one around both. Each is told alone.
    func onDrawnEdgeChange<Space: Hashable & Sendable>(in space: Space, _ told: @escaping (VerticalEdge, CGRect) -> Void) -> some View {
        overDrawn {
            Color.clear
                .overlay(alignment: .top) { DrawnEdge { $0.frame(in: .named(space)) } told: { told(.top, $0) } }
                .overlay(alignment: .bottom) { DrawnEdge { $0.frame(in: .named(space)) } told: { told(.bottom, $0) } }
        }
    }

    /// While the app animates a height, SwiftUI tells a view at once where it will stand, and draws it on its way there.
    /// Inside a geometry group it tells where that is drawn. The size it tells is the last one also there, so each edge
    /// is a group of its own.
    ///
    /// A group stands on whole pixels, and its lower edge too: a row could then end a pixel below the start of the next
    /// one. These views show nothing, so they can have pixels that are as good as none: rows that touch are told so.
    private func overDrawn(@ViewBuilder _ edges: () -> some View) -> some View {
        // Nobody needs the size, but SwiftUI (macOS 27.3) needs something to be told of the view itself where an `if` or a
        // `switch` is around what it shows. Without that a text field in a row is another one, with no focus, once its
        // item goes to another group (`theFocusStaysInARowThatGoesToAnotherGroup`), and a second empty group is not
        // built (`theAppsOwnViewIsShownAndTakesTheItem`).
        onGeometryChange(for: CGSize.self) { $0.size } action: { _ in }
            .overlay {
                edges()
                    .coordinateSpace(.named(DrawnSpace()))
                    .geometryGroup()
                    .environment(\.displayScale, 65_536)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

/// Where a view is drawn that is upright in the space.
nonisolated struct DrawnPlace: Equatable, Sendable {
    let frame: CGRect
    /// In its own points: others than those of the frame when the list is scaled.
    let size: CGSize
    /// The part of the space in which its list can be seen. `nil`: the list does not scroll.
    let visible: CGRect?

    /// - Parameter edge: of the view at the lower edge.
    fileprivate init(edge: GeometryProxy, in space: some Hashable & Sendable) {
        let own = edge.frame(in: .named(DrawnSpace())), end = edge.frame(in: .named(space))
        // The points of the space in one of its own. The view at the edge always has a height.
        let scale = CGSize(width: own.width > 0 ? end.width / own.width : 1, height: own.height > 0 ? end.height / own.height : 1)
        size = CGSize(width: own.width, height: own.maxY)
        let height = own.maxY * scale.height
        frame = CGRect(x: end.minX, y: end.maxY - height, width: end.width, height: height)
        // Told in its own points, from its own corner.
        visible = edge.bounds(of: .scrollView).map {
            CGRect(
                x: end.minX + $0.minX * scale.width, y: end.minY + $0.minY * scale.height,
                width: $0.width * scale.width, height: $0.height * scale.height
            )
        }
    }
}

/// One point at an edge of a view.
private struct DrawnEdge<Value: Equatable & Sendable>: View {
    let read: @Sendable (GeometryProxy) -> Value
    let told: (Value) -> Void

    var body: some View {
        Color.clear
            .frame(height: 1)
            .onGeometryChange(for: Value.self, of: read, action: told)
            .geometryGroup()
    }
}

private nonisolated struct DrawnSpace: Hashable, Sendable {}
