import SwiftUI

/// The rows of a lazy list that can be dragged to another place.
///
/// Use it in place of `ForEach`, inside a `LazyVStack` in a `ScrollView`, and put
/// `lazyReorderContainer(for:isEnabled:ripple:move:)` around the scroll view:
///
/// ```swift
/// ScrollView {
///     LazyVStack {
///         LazyReorderForEach(items) { item in Row(item: item) }
///     }
/// }
/// .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
/// ```
///
/// Only rows in or near the visible area are built, as with `ForEach`.
public struct LazyReorderForEach<Data: RandomAccessCollection, GroupID: Hashable & Sendable, Row: View>: View
where Data.Element: Identifiable, Data.Element.ID: Sendable {
    private let data: Data
    private let group: GroupID
    private let canDrag: ((Data.Element) -> Bool)?
    private let row: (Data.Element) -> Row
    @Environment(DragState<Data.Element.ID, GroupID>.self) private var state: DragState<Data.Element.ID, GroupID>?

    /// The rows of one group of a list.
    /// - Parameters:
    ///   - data: the items of the group, in their order.
    ///   - group: says which group it is when an item is dropped into it. No two groups in one
    ///     container share one, and no two items share an id.
    ///   - canDrag: whether an item can be dragged. One that can't is locked: its clicks and its menu
    ///     work, and others can still be moved past it. If left out, every item can be dragged. An item
    ///     that is locked while it is held is let go, with no move: at once if the lock is in the items or
    ///     in something `@Observable`, otherwise when the button goes up.
    ///   - row: the row of one item: one view. A drag that starts on a button or a text field belongs to
    ///     that control, so a row that is a `Button` as a whole can't be dragged: use `onTapGesture` for a
    ///     row that is clicked.
    public init(_ data: Data, in group: GroupID, canDrag: ((Data.Element) -> Bool)? = nil, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.data = data
        self.group = group
        self.canDrag = canDrag
        self.row = row
    }

    public var body: some View {
        let data = data
        // Not observed by any view, so it is safe to write here.
        let _ = state?.note(GroupItems.of(data).allowing(canDrag, in: data), for: group)
        #if DEBUG
        let _ = MissingContainer.tell(state == nil)
        #endif
        ForEach(data) { item in
            row(item).modifier(ReorderRow(id: item.id, group: group, canDrag: canDrag?(item) ?? true, state: state))
        }
    }
}

extension LazyReorderForEach where GroupID == LazyReorderSingleGroup {
    /// The rows of a list without groups.
    /// - Parameters:
    ///   - data: the items, in their order.
    ///   - canDrag: whether an item can be dragged. One that can't is locked: its clicks and its menu
    ///     work, and others can still be moved past it. If left out, every item can be dragged. An item
    ///     that is locked while it is held is let go, with no move: at once if the lock is in the items or
    ///     in something `@Observable`, otherwise when the button goes up.
    ///   - row: the row of one item: one view. A drag that starts on a button or a text field belongs to
    ///     that control, so a row that is a `Button` as a whole can't be dragged: use `onTapGesture` for a
    ///     row that is clicked.
    public init(_ data: Data, canDrag: ((Data.Element) -> Bool)? = nil, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.init(data, in: LazyReorderSingleGroup(), canDrag: canDrag, row: row)
    }
}

#if DEBUG
private enum MissingContainer {
    private static var isTold = false

    static func tell(_ isMissing: Bool) {
        guard isMissing, !isTold else { return }
        isTold = true
        print("LazyReorder: a LazyReorderForEach has no lazyReorderContainer around it with the same types of ids, so its rows can't be dragged.")
    }
}
#endif

/// Tells the container where a row is, and dims it while its item is held.
struct ReorderRow<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: ViewModifier {
    private nonisolated struct Place: Equatable, Sendable {
        let frame: CGRect
        let visible: CGRect?
        let size: CGSize
    }

    let id: ItemID
    let group: GroupID
    /// Whether the app lets this item be dragged.
    let canDrag: Bool
    let state: DragState<ItemID, GroupID>?
    @State private var link = RowLink<ItemID, GroupID>()

    func body(content: Content) -> some View {
        // A row that is built while its item is held is dimmed in its first frame.
        let isDimmed = link.isDimmed ?? (state?.isHeld(id, link) == true)
        // Not observed by any view, so it is safe to write here.
        let _ = state?.allow(canDrag, id, link)
        #if DEBUG
        let _ = state?.rowsChecked += 1
        #endif
        content
            .environment(\.rowHandles, link.handles)
            .coordinateSpace(.named(RowSpace()))
            .opacity(isDimmed ? 0.4 : 1)
            .onGeometryChange(for: Place.self) { row in
                let frame = row.frame(in: .named(ContainerSpace()))
                return Place(frame: frame, visible: row.bounds(of: .scrollView)?.offsetBy(dx: frame.minX, dy: frame.minY), size: row.size)
            } action: { place in
                link.size = place.size
                state?.placed(RowFrame(id: id, group: group, frame: place.frame, visible: place.visible), link)
            }
            .onAppear { state?.appeared(id, link) }
            .onDisappear { state?.disappeared(id, link) }
    }
}

/// The name of the container's coordinates.
nonisolated struct ContainerSpace: Hashable, Sendable {}
