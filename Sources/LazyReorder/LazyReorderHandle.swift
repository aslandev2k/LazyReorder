import SwiftUI

extension View {
    /// Makes this view the part of a row that starts a drag: the rest of the row no longer does.
    ///
    /// Use it on a view inside a row of a ``LazyReorderForEach``. Anywhere else it does nothing.
    ///
    /// ```swift
    /// LazyReorderForEach(items) { item in
    ///     HStack {
    ///         Text(item.title)
    ///         Spacer()
    ///         Image(systemName: "line.3.horizontal")
    ///             .frame(width: 24, height: 24)
    ///             .lazyReorderHandle()
    ///     }
    /// }
    /// ```
    ///
    /// The whole frame of the view counts, so make it at least 24 by 24 points: a smaller one is hard
    /// to hit. Of one that is drawn turned, the box around it counts. A `Button` can't be a handle: a drag
    /// that starts on one is the button's own.
    ///
    /// A row may have more than one handle. A row whose handle is taken away can be dragged from anywhere
    /// again, and an item that is locked with `canDrag` stays locked.
    public func lazyReorderHandle() -> some View { modifier(ReorderHandle()) }
}

/// The handles of one row that are shown now. No view observes them: they are read once, at the press.
final class RowHandles {
    /// One handle. It keeps its place while it is not shown: SwiftUI does not tell it again.
    final class Handle {
        /// The boxes around its two edges as they are drawn, from the top left corner of the row as that is drawn: so a
        /// row that moves has nothing to tell.
        fileprivate(set) var top: CGRect?, bottom: CGRect?
        /// The box around all of it, also when it is drawn turned.
        var frame: CGRect? { top.flatMap { top in bottom.map(top.union) } }
    }

    private(set) var shown: [Handle] = []

    #if DEBUG
    /// How often an edge of a handle was told: a test counts it.
    var edgeUpdateCount = 0
    #endif

    func appeared(_ handle: Handle) {
        if !shown.contains(where: { $0 === handle }) { shown.append(handle) }
    }

    func disappeared(_ handle: Handle) { shown.removeAll { $0 === handle } }

    /// - Parameter point: from the top left corner of the row.
    /// - Returns: `true` for any point when the row has no handle.
    func canStartDrag(at point: CGPoint) -> Bool {
        shown.isEmpty || shown.contains { $0.frame?.contains(point) == true }
    }
}

extension EnvironmentValues {
    /// Those of the row a view is in.
    @Entry var rowHandles: RowHandles?
}

/// The name of a row's coordinates.
nonisolated struct RowSpace: Hashable, Sendable {}

private struct ReorderHandle: ViewModifier {
    @Environment(\.rowHandles) private var handles
    @State private var handle = RowHandles.Handle()

    func body(content: Content) -> some View {
        content
            .onDrawnEdgeChange(in: RowSpace()) { edge, frame in
                if edge == .top { handle.top = frame } else { handle.bottom = frame }
                #if DEBUG
                handles?.edgeUpdateCount += 1
                #endif
            }
            .onAppear { handles?.appeared(handle) }
            .onDisappear { handles?.disappeared(handle) }
    }
}
