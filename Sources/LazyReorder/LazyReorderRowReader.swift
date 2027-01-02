import SwiftUI

/// What a ``LazyReorderRowReader`` is told of the drag, for the row it is in. It is read when you ask: a view that reads
/// only one of the values is evaluated when that one changes.
public struct LazyReorderRowState {
    let row: (any EnclosingRow)?

    /// The place the pointer means is beside this row: the pointer is in its upper or lower half, in a horizontal list its
    /// left or right one, or nearer to it than to any other row of its list. Also where the item is refused, and there is
    /// no line then. `false` while nothing is held.
    public var isNearestToPointer: Bool {
        row?.noteRead()
        return row?.isNearestToPointer == true
    }

    /// The edge of this row that has the line where the item would land: `.top` for before the row, `.bottom` for after
    /// it. `nil` while the line is not at this row, also where the item is refused, and in a horizontal list.
    public var dropLineEdge: VerticalEdge? {
        row?.noteRead()
        return row?.dropLineEdge
    }
}

/// Shows in a view of your own what a drag does with the row it is in: a row that lights up where the item would land
/// beside it.
///
/// Put it in the `background` or an `overlay` of a row of a ``LazyReorderForEach``, not around the row. An overlay needs
/// `allowsHitTesting(false)`, or the row takes no click. A background is not seen behind a row that has a fill of its own.
///
/// ```swift
/// Row(item: item).overlay {
///     LazyReorderRowReader { row in Color.blue.opacity(row.dropLineEdge != nil ? 0.1 : 0) }.allowsHitTesting(false)
/// }
/// ```
///
/// Only the row whose half the pointer is in is told. What it shows follows the drag a frame after the line, at most once
/// a frame, and only for the newest place. When the drag ends it is taken back at once, with no animation. So that
/// nothing of an animation is left, a reader in a row that had lost a value is built anew then: one the pointer had left,
/// or one whose line went from one of its edges to the other. Its `@State` is lost, and so is the keyboard focus of a
/// field in it.
public struct LazyReorderRowReader<Content: View>: View {
    private let content: (LazyReorderRowState) -> Content
    @Environment(\.enclosingRow) private var row

    /// What the drag does with the row this view is in.
    /// - Parameter content: what shows it. It is evaluated anew when a value it has read changes. Change the paint in it,
    ///   not the size: rows that move under the pointer change the place the item would land.
    public init(@ViewBuilder content: @escaping (LazyReorderRowState) -> Content) {
        self.content = content
    }

    /// Your view, told what the drag does. SwiftUI asks for it, an app never does.
    public var body: some View {
        #if DEBUG
        let _ = ReaderOutsideRows.warn(row == nil)
        #endif
        // With another identity nothing of an animation is left.
        RowReaderContent(row: row, content: content).id(row?.readerIdentity ?? 0)
    }
}

/// The only view that reads the values, so only that one is evaluated when they change.
private struct RowReaderContent<Content: View>: View {
    let row: (any EnclosingRow)?
    let content: (LazyReorderRowState) -> Content

    var body: some View { content(LazyReorderRowState(row: row)) }
}

/// What a view inside a row finds of that row, whatever the types of the ids.
protocol EnclosingRow: AnyObject {
    var handles: RowHandles { get }
    var isNearestToPointer: Bool { get }
    var dropLineEdge: VerticalEdge? { get }
    /// Counts how often the readers in the row had to be built anew.
    var readerIdentity: Int { get }
    /// A view of the app reads one of the values. Safe to call while views are updated.
    func noteRead()
}

extension EnvironmentValues {
    /// The row a view is in.
    @Entry var enclosingRow: (any EnclosingRow)?
}

#if DEBUG
private enum ReaderOutsideRows {
    private static var hasWarned = false

    static func warn(_ isOutside: Bool) {
        guard isOutside, !hasWarned else { return }
        hasWarned = true
        print("LazyReorder: a LazyReorderRowReader outside of the rows of a LazyReorderForEach reads nothing, as in a preview: that shows your row.")
    }
}
#endif
