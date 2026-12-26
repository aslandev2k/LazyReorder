import SwiftUI

/// The rows of a lazy list that can be dragged to another place.
///
/// Use it in place of `ForEach`, inside a `LazyVStack` in a `ScrollView`, and put
/// `lazyReorderContainer(for:ripple:move:)` around the scroll view:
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
    private let row: (Data.Element) -> Row
    @Environment(DragState<Data.Element.ID, GroupID>.self) private var state: DragState<Data.Element.ID, GroupID>?

    /// The rows of one group of a list.
    /// - Parameters:
    ///   - data: the items of the group, in their order.
    ///   - group: says which group it is when an item is dropped into it. No two groups in one
    ///     container share one, and no two items share an id.
    ///   - row: the row of one item: one view.
    public init(_ data: Data, in group: GroupID, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.data = data
        self.group = group
        self.row = row
    }

    public var body: some View {
        let data = data
        // Not observed by any view, so it is safe to write here.
        let _ = state?.note(GroupItems.of(data), for: group)
        #if DEBUG
        let _ = MissingContainer.tell(state == nil)
        #endif
        ForEach(data) { item in
            row(item).modifier(ReorderRow(id: item.id, group: group, state: state))
        }
    }
}

extension LazyReorderForEach where GroupID == LazyReorderSingleGroup {
    /// The rows of a list without groups.
    /// - Parameters:
    ///   - data: the items, in their order.
    ///   - row: the row of one item: one view.
    public init(_ data: Data, @ViewBuilder row: @escaping (Data.Element) -> Row) {
        self.init(data, in: LazyReorderSingleGroup(), row: row)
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
    }

    let id: ItemID
    let group: GroupID
    let state: DragState<ItemID, GroupID>?
    @State private var link = RowLink<ItemID, GroupID>()

    func body(content: Content) -> some View {
        // A row that is built while its item is held is dimmed in its first frame.
        let isDimmed = link.isDimmed ?? (state?.isHeld(id, link) == true)
        #if DEBUG
        let _ = state?.rowsChecked += 1
        #endif
        content
            .opacity(isDimmed ? 0.4 : 1)
            .onGeometryChange(for: Place.self) { row in
                let frame = row.frame(in: .named(ContainerSpace()))
                return Place(frame: frame, visible: row.bounds(of: .scrollView)?.offsetBy(dx: frame.minX, dy: frame.minY))
            } action: { place in
                state?.placed(RowFrame(id: id, group: group, frame: place.frame, visible: place.visible), link)
            }
            .onAppear { state?.appeared(id, link) }
            .onDisappear { state?.disappeared(id, link) }
    }
}

/// The name of the container's coordinates.
nonisolated struct ContainerSpace: Hashable, Sendable {}
