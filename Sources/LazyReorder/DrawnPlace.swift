import SwiftUI

extension View {
    /// Tells where this view is drawn, also while the app animates it.
    ///
    /// For a view that is upright in the space: one place is told for each step of a scroll, so it is read once.
    ///
    /// - Parameter listDirection: the way its list goes. The place is read at the edge at the end of that way, which is the
    ///   one that moves while the app animates how long the view is. From right to left that is the left one, where
    ///   `.trailing` is in the environment around this view.
    func onDrawnPlaceChange<Space: Hashable & Sendable>(in space: Space, listDirection: ListDirection = .downward, _ onChange: @escaping (DrawnPlace) -> Void) -> some View {
        withEdgeProbes {
            Color.clear.overlay(alignment: listDirection == .downward ? .bottom : .trailing) {
                DrawnEdge(listDirection: listDirection) { DrawnPlace(edge: $0, along: listDirection, in: .named(space), isInWindow: $0.bounds(of: .named(space)) == nil) } onChange: { onChange($0) }
            }
        }
    }

    /// The same in the window, so also when what is around the view moves it.
    func onDrawnWindowPlaceChange(_ onChange: @escaping (DrawnPlace) -> Void) -> some View {
        withEdgeProbes {
            Color.clear.overlay(alignment: .bottom) { DrawnEdge { DrawnPlace(edge: $0, along: .downward, in: .global) } onChange: { onChange($0) } }
        }
    }

    /// Tells the box around this view as it is drawn, also turned or mirrored.
    ///
    /// All four corners are those of its two edges, so the box is the one around both. Each is told alone.
    func onDrawnEdgeChange<Space: Hashable & Sendable>(in space: Space, _ onChange: @escaping (VerticalEdge, CGRect) -> Void) -> some View {
        withEdgeProbes {
            Color.clear
                .overlay(alignment: .top) { DrawnEdge { $0.frame(in: .named(space)) } onChange: { onChange(.top, $0) } }
                .overlay(alignment: .bottom) { DrawnEdge { $0.frame(in: .named(space)) } onChange: { onChange(.bottom, $0) } }
        }
    }

    /// While the app animates a height, SwiftUI tells a view at once where it will stand, and draws it on its way there.
    /// Inside a geometry group it tells where that is drawn. The size it tells is the last one also there, so each edge
    /// is a group of its own.
    ///
    /// A group stands on whole pixels, and its lower edge too: a row could then end a pixel below the start of the next
    /// one. These views show nothing, so they can have pixels that are as good as none: rows that touch are told so.
    private func withEdgeProbes(@ViewBuilder _ edges: () -> some View) -> some View {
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
    let viewport: CGRect?
    /// SwiftUI does not find the space, and `frame` and `viewport` are in the window: so it is for a view in a column of a
    /// split view that the space is around (macOS 27.3).
    var isInWindow = false

    init(frame: CGRect, size: CGSize, viewport: CGRect? = nil) {
        self.frame = frame
        self.size = size
        self.viewport = viewport
    }

    /// - Parameter edge: of the view at its lower edge, or for a horizontal list at the one where its list goes on.
    fileprivate init(edge: GeometryProxy, along listDirection: ListDirection, in space: some CoordinateSpaceProtocol, isInWindow: Bool = false) {
        self.isInWindow = isInWindow
        let own = edge.frame(in: .named(DrawnSpace())), end = edge.frame(in: space)
        // The points of the space in one of its own. The view at the edge always has a height.
        let scale = CGSize(width: own.width > 0 ? end.width / own.width : 1, height: own.height > 0 ? end.height / own.height : 1)
        switch listDirection {
        case .downward:
            size = CGSize(width: own.width, height: own.maxY)
            let height = own.maxY * scale.height
            frame = CGRect(x: end.minX, y: end.maxY - height, width: end.width, height: height)
        case .rightward:
            size = CGSize(width: own.maxX, height: own.height)
            let width = own.maxX * scale.width
            frame = CGRect(x: end.maxX - width, y: end.minY, width: width, height: end.height)
        case .leftward:
            // The view goes on to the right of this edge, up to where its space ends, which is told from here.
            let right = edge.bounds(of: .named(DrawnSpace()))?.maxX ?? own.width
            size = CGSize(width: right, height: own.height)
            frame = CGRect(x: end.minX, y: end.minY, width: right * scale.width, height: end.height)
        }
        // Told in its own points, from its own corner.
        viewport = edge.bounds(of: .scrollView).map {
            CGRect(
                x: end.minX + $0.minX * scale.width, y: end.minY + $0.minY * scale.height,
                width: $0.width * scale.width, height: $0.height * scale.height
            )
        }
    }

    /// A place in the window, counted from this view.
    func convertFromWindow(_ place: CGRect) -> CGRect { place.offsetBy(dx: -frame.minX, dy: -frame.minY) }

    /// The same view at another place, as large as it was.
    func moved(to origin: CGPoint) -> DrawnPlace {
        DrawnPlace(frame: CGRect(origin: origin, size: frame.size), size: size, viewport: viewport)
    }

    /// A point of the view, in its own points, that stays where it is in the space while the view goes to another place.
    /// Both places have to have a size.
    /// - Returns: the point of the view that is there then.
    func point(_ point: CGPoint, stayingAsItGoesTo next: DrawnPlace) -> CGPoint {
        let scale = CGSize(width: frame.width / size.width, height: frame.height / size.height)
        let nextScale = CGSize(width: next.frame.width / next.size.width, height: next.frame.height / next.size.height)
        return CGPoint(
            x: (frame.minX + point.x * scale.width - next.frame.minX) / nextScale.width,
            y: (frame.minY + point.y * scale.height - next.frame.minY) / nextScale.height
        )
    }
}

/// One point at an edge of a view.
private struct DrawnEdge<Value: Equatable & Sendable>: View {
    var listDirection = ListDirection.downward
    let read: @Sendable (GeometryProxy) -> Value
    let onChange: (Value) -> Void

    var body: some View {
        Color.clear
            .frame(width: listDirection == .downward ? nil : 1, height: listDirection == .downward ? 1 : nil)
            .onGeometryChange(for: Value.self, of: read, action: onChange)
            .geometryGroup()
    }
}

private nonisolated struct DrawnSpace: Hashable, Sendable {}
