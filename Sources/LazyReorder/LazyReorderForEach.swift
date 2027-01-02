import SwiftUI

/// The rows of a lazy list that can be dragged to another place.
///
/// Use it in place of `ForEach`, inside a `LazyVStack` in a `ScrollView`, and put
/// `lazyReorderContainer(for:isEnabled:showsDropPulse:move:)` around the scroll view. In a `LazyHStack` in a
/// `ScrollView(.horizontal)` it is the same, with `listAxis: .horizontal` there.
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
///
/// In a list with groups, and in several lists in one container, each group has its own `LazyReorderForEach`,
/// see `lazyReorderContainer(for:in:isEnabled:showsDropPulse:move:)`.
public struct LazyReorderForEach<Data: RandomAccessCollection, GroupID: Hashable & Sendable, Row: View, Empty: View>: View
where Data.Element: Identifiable, Data.Element.ID: Sendable {
    private let data: Data
    private let groupID: GroupID
    /// Whether the app has the group open. `nil`: the group did not opt in.
    private let isOpen: Bool?
    private let canDrag: ((Data.Element) -> Bool)?
    private let acceptsDrop: ((Data.Element) -> Bool)?
    private let row: (Data.Element) -> Row
    private let empty: () -> Empty
    @State private var record = GroupRecord<Data.Element.ID>()
    @Environment(DragState<Data.Element.ID, GroupID>.self) private var state: DragState<Data.Element.ID, GroupID>?
    @Environment(\.groupReader) private var reader
    @Environment(\.reorderListDirection) private var listDirection

    /// The rows of one group of a list.
    /// - Parameters:
    ///   - data: the items of the group, in their order.
    ///   - groupID: says which group it is when an item is dropped into it. No two groups in one
    ///     container share one, and no two items share an id.
    ///   - isOpen: whether your app has the group open. Given, the group takes a held item by its heading too, which
    ///     must be a ``LazyReorderHeading``, and its rows are shown while it is open or the held item has opened it. Give
    ///     all items of the group all the same, also while it is closed. While it has no rows to show it takes an item by
    ///     its heading alone, with no space of its own. See
    ///     `lazyReorderHeadingBehavior(opensGroupAfter:closesGroup:acceptsDrop:)`. Left out: the rows are always shown,
    ///     and the heading takes nothing.
    ///   - canDrag: whether an item can be dragged. One that can't is locked: its clicks and its menu
    ///     work, and others can still be moved past it. If left out, every item can be dragged. An item
    ///     that is locked while it is held is let go, with no move: at once if the lock is in the items or
    ///     in something `@Observable`, otherwise when the button goes up.
    ///   - acceptsDrop: whether an item of another group may be dropped into this one. Asked when the item comes to
    ///     the group, also when it comes back, again when your data have changed and at the release, not on each
    ///     movement. Refused, the group shows no line and takes nothing. It is not asked about an item of its own:
    ///     within its group an item can always be moved, unless the `allowsMove` of `lazyReorderContainer` says no,
    ///     which also says which place in a group an item may take. Left out: every item may. An item of another type
    ///     than those of this group is refused without asking, but taken where this is left out. Where a view reads
    ///     `acceptsHeldItem` of this group or of its heading, it is asked from the start of the drag on.
    ///   - row: the row of one item: one view, of the same type in all groups. A row whose item goes to another
    ///     group of its list is kept, with its focus and its state, and SwiftUI leaves it in what is around the rows
    ///     of its old group. So what differs from group to group, such as `.foregroundStyle` or `.padding`, belongs
    ///     in this closure, not on the `LazyReorderForEach`. In another list SwiftUI builds a new row, without the
    ///     focus: what must stay belongs in your data, not in the `@State` of the row.
    ///     A drag that starts on a button or a text field belongs to that control, so a row that is a `Button`
    ///     as a whole can't be dragged: use `onTapGesture` for a row that is clicked.
    ///   - empty: what the group shows while it has no items: one view. An item can be dropped on it, and
    ///     its background changes then, as large as the view is: in a vertical list give it
    ///     `.frame(maxWidth: .infinity, alignment: .leading)` for the full width. Left out, or with nothing inside: a clear
    ///     space 32 points high, in a horizontal list 32 points wide and as high as the list offers.
    public init(
        _ data: Data, in groupID: GroupID, isOpen: Bool? = nil, canDrag: ((Data.Element) -> Bool)? = nil, acceptsDrop: ((Data.Element) -> Bool)? = nil,
        @ViewBuilder row: @escaping (Data.Element) -> Row, @ViewBuilder empty: @escaping () -> Empty = { EmptyView() }
    ) {
        self.data = data
        self.groupID = groupID
        self.isOpen = isOpen
        self.canDrag = canDrag
        self.acceptsDrop = acceptsDrop
        self.row = row
        self.empty = empty
    }

    /// The rows of the group, or what it shows while it has none. SwiftUI asks for it, an app never does.
    public var body: some View {
        let data = data
        // Not observed by any view, so it is safe to write here.
        let _ = record.listDirection = listDirection
        // Not observed by any view, so it is safe to write here.
        let items = GroupItems.read(from: data).withCanDrag(canDrag, in: data).withAcceptsDrop(acceptsDrop)
        let _ = record.items = items
        let _ = record.showContent = Self.makeShowContent(data, read: items, row)
        let _ = record.updateCount += 1
        let _ = record.isOpen = isOpen
        let _ = state?.updateItems(record, for: groupID)
        let _ = reader?.noteRows()
        // Only a group that opted in asks, and is evaluated when the held item opens or closes it.
        let headed = isOpen == nil ? nil : state?.headings.status(of: groupID)
        let _ = headed?.groupRecord = record
        let isOpened = headed?.isOpenedByDrag == true
        let turn = record.updateCount
        #if DEBUG
        let _ = MissingContainer.warn(state == nil)
        #endif
        // One branch while it is shown for one reason or the other, so an app that opens it in its move keeps the rows.
        if isOpen.map({ $0 || isOpened }) ?? true {
            ForEach(data) { item in
                RowHost(id: item.id, group: groupID, groupRecord: record, canDrag: canDrag?(item) ?? true, state: state, row: row(item))
                    // In this same update, when all groups were evaluated: nothing observed may be written before.
                    .onChange(of: turn) { state?.updateRowsThatChangedGroup() }
            }
        }
        // A group that opted in has no space of its own: its heading takes the item, and once it has opened it, the space.
        if data.isEmpty, isOpen == nil || isOpened {
            // Another group in the same place is another space, though nothing that is seen changes.
            EmptyGroupView(group: groupID, groupRecord: record, state: state, content: empty).id(EmptyGroupID(group: groupID))
        }
    }

    /// Holds the items and the closure only: with the whole view it would hold itself, and a closed list stay in memory.
    /// - Parameter items: the same, as they were read.
    static func makeShowContent(_ data: Data, read items: GroupItems<Data.Element.ID>? = nil, _ row: @escaping (Data.Element) -> Row) -> (AnyObject, Data.Element.ID, Int) -> Bool {
        { content, id, index in
            guard let content = content as? RowContent<Row> else { return false }
            if let items, let binding = items.binding {
                // A list of bindings: the place each stands for may be gone when the row is asked for. A part of a
                // binding makes its elements only then, so not even they are taken from it here.
                let item = items.index(of: id, near: index).flatMap { binding($0).fixed(to: items.item($0)) as? Data.Element }
                content.contentFromNewGroup = { item.map(row) }
                return true
            }
            // Looked up each time: a binding may have fewer items by then, or others.
            content.contentFromNewGroup = {
                GroupItems(data).index(of: id, near: index).map { row(data[data.index(data.startIndex, offsetBy: $0)]) }
            }
            return true
        }
    }
}

extension LazyReorderForEach where GroupID == LazyReorderSingleGroup {
    /// The rows of a list without groups: the only `LazyReorderForEach` in its container. For two of them, such as pinned
    /// items and others, give each a group.
    /// - Parameters:
    ///   - data: the items, in their order.
    ///   - canDrag: whether an item can be dragged. One that can't is locked: its clicks and its menu
    ///     work, and others can still be moved past it. If left out, every item can be dragged. An item
    ///     that is locked while it is held is let go, with no move: at once if the lock is in the items or
    ///     in something `@Observable`, otherwise when the button goes up.
    ///   - row: the row of one item: one view. A drag that starts on a button or a text field belongs to
    ///     that control, so a row that is a `Button` as a whole can't be dragged: use `onTapGesture` for a
    ///     row that is clicked.
    ///   - empty: what the list shows while it has no items: one view. Left out, or with nothing
    ///     inside: a clear space 32 points high, in a horizontal list 32 points wide and as high as the list offers.
    public init(
        _ data: Data, canDrag: ((Data.Element) -> Bool)? = nil,
        @ViewBuilder row: @escaping (Data.Element) -> Row, @ViewBuilder empty: @escaping () -> Empty = { EmptyView() }
    ) {
        self.init(data, in: LazyReorderSingleGroup(), canDrag: canDrag, row: row, empty: empty)
    }
}

#if DEBUG
private enum MissingContainer {
    private static var hasWarned = false

    static func warn(_ isMissing: Bool) {
        guard isMissing, !hasWarned else { return }
        hasWarned = true
        print("LazyReorder: a LazyReorderForEach has no lazyReorderContainer around it with the same types of ids, so its rows can't be dragged.")
    }
}
#endif

/// Tells the container where a row is, and dims it while its item is held.
struct ReorderRow<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: ViewModifier {
    let id: ItemID
    let record: RowRecord<ItemID, GroupID>
    /// Whether the app lets this item be dragged.
    let canDrag: Bool
    let state: DragState<ItemID, GroupID>?
    @Environment(\.reorderLook) private var look
    @Environment(\.reorderListDirection) private var listDirection

    func body(content: Content) -> some View {
        // Not observed by any view, so it is safe to write here.
        let _ = state?.updateListDirection(listDirection, of: record)
        // A row that is built while its item is held is dimmed in its first frame.
        let isDimmed = record.isDimmed ?? (state?.isHeld(id, record) == true)
        // Not observed by any view, so it is safe to write here.
        let _ = state?.updateCanDrag(canDrag, for: id, record)
        let _ = record.look = look
        let _ = record.reading = state?.headings.reading
        #if DEBUG
        let _ = state?.rowEvaluationCount += 1
        #endif
        content
            .environment(\.enclosingRow, record)
            .coordinateSpace(.named(RowSpace()))
            // Only a dimmed row asks, so only that one is evaluated when the app says another opacity.
            .opacity(isDimmed ? look?.heldRowOpacityInList ?? 0.4 : 1)
            .onDrawnPlaceChange(in: ContainerSpace(), listDirection: listDirection) { place in
                guard let group = record.groupID else { return }
                record.size = place.size
                state?.placed(RowFrame(id: id, group: group, frame: place.frame, viewport: place.viewport), record, isInWindow: place.isInWindow, listDirection: listDirection)
            }
            .onAppear { state?.appeared(id, record) }
            .onDisappear { state?.disappeared(id, record) }
    }
}

/// The name of the container's coordinates.
nonisolated struct ContainerSpace: Hashable, Sendable {}
