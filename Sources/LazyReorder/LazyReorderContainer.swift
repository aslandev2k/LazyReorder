import SwiftUI

extension View {
    /// Lets the user drag the rows of a ``LazyReorderForEach`` in this view, a list without groups.
    ///
    /// Put it on the `ScrollView`. While an item is held no other item moves: a line shows where it
    /// would land.
    ///
    /// To keep the list from scrolling at its edges while an item is held, put `scrollDisabled` after this: directly
    /// on the `ScrollView`, before this, it is not seen, and the list still scrolls.
    /// `disabled`, too, goes after this: directly on the `ScrollView` it does not stop a drag.
    ///
    /// No list, group or row may be turned or mirrored inside this view, with `rotationEffect` or a negative
    /// `scaleEffect`. What is inside a row may be, a handle too.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop. It has the accent color, or the one that
    ///     `lazyReorderStyle(dropPulseColor:)` says. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is
    ///     animated in that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse. When you delete an item while it is held, the drop may come before the view is
    ///     updated. Then the id is not in your data any more, and `apply` changes nothing and hands back `nil`. The
    ///     library saves nothing: after your data is changed, save the new order from the move that `apply` hands back,
    ///     and do not wait for the save.
    ///   - allowsMove: whether a move may be made: the one rule of your app for every place, however it depends on the
    ///     item, on where it comes from and on where it would go. It gets the item and the very value that `move` would
    ///     get. A place it refuses shows no line and no background, and a drop there moves nothing. The item's own place
    ///     is never asked about, the rest of its own group is. An item is dropped only where `canDrag` and `acceptsDrop` of
    ///     ``LazyReorderForEach`` and this one all say yes. It is asked when the pointer means another move, again when
    ///     your lists or what it read have changed, and at the release, never for a movement within one place; data that
    ///     SwiftUI is not told of count from the next of those on. The list scrolls while it is asked, so answer at once,
    ///     change nothing in it and look nothing up over the network. Where a view reads `acceptsHeldItem` of a group or
    ///     of its heading, it is also asked about the end of that group, while the pointer is elsewhere. For a move that
    ///     your app makes itself, as from a menu, ask the same function. `nil`, as here by default: every move may be made.
    ///   - onDragChange: told when an item is taken, when it comes to another group or to none, and how the drag ended:
    ///     never on each pointer move. Each time it says all there is to know, as a ``LazyReorderDrag``. The end is told
    ///     right after `move`, in the same update. `nil`, as here by default: nobody is told. While an item is held, do
    ///     not delete it, turn dragging off or open a window in it: each cancels the drag. A move from a menu or a key
    ///     tells nothing.
    ///   - dropLine: your own view in place of the library's line. It stands where that line would, above the picture, and
    ///     never slides there. It gets a ``LazyReorderDropLineState``: `length`, how far the line goes across its row, and
    ///     `groupID`, the group the item would land in. It is offered the length and the thickness of the library's line and
    ///     stands at its start, halfway up, in a horizontal list at its top, halfway across. So what reaches beyond that, as
    ///     a dot, lies over the rows. It is there
    ///     only while a line shows, and is evaluated when the length or the group changes, not when the line only moves.
    ///     `lazyReorderStyle(dropLineColor:)` does not paint it. An `EmptyView`, as here by default, is the library's line.
    ///
    ///     ```swift
    ///     .lazyReorderContainer(for: Item.self) { move in
    ///         move.apply(to: &items)
    ///     } dropLine: { line in
    ///         Rectangle().frame(width: line.length, height: 2).overlay(alignment: .leading) { Circle().frame(width: 8, height: 8) }
    ///     }
    ///     ```
    ///
    ///     In a horizontal list the line is upright: `.frame(width: 2, height: line.length)`.
    public func lazyReorderContainer<Item: Identifiable, DropLine: View>(
        for itemType: Item.Type, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, LazyReorderSingleGroup>) -> Void)? = nil,
        @ViewBuilder dropLine: @escaping (LazyReorderDropLineState<LazyReorderSingleGroup>) -> DropLine = { _ in EmptyView() }
    ) -> some View where Item.ID: Sendable {
        reorderContainer(dropLine: dropLine) { state, appDrawsLine in
            ReorderContainer<Item, LazyReorderSingleGroup, EmptyView>(
                groupIDs: [LazyReorderSingleGroup()], listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: nil,
                state: state, onDragChange: onDragChange, appDrawsLine: appDrawsLine
            )
        }
    }

    /// Lets the user drag the rows of a ``LazyReorderForEach`` in this view, with a picture of your own.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop. It has the accent color, or the one that
    ///     `lazyReorderStyle(dropPulseColor:)` says. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is
    ///     animated in that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse. When you delete an item while it is held, the drop may come before the view is
    ///     updated. Then the id is not in your data any more, and `apply` changes nothing and hands back `nil`. The
    ///     library saves nothing: after your data is changed, save the new order from the move that `apply` hands back,
    ///     and do not wait for the save.
    ///   - allowsMove: whether a move may be made. It is as in the form without `preview:`.
    ///   - onDragChange: told when an item is held, which group it is over, and how the drag ended. It is as in the form
    ///     without `preview:`.
    ///   - preview: what follows the pointer in place of a picture of the row. It may have any size: it is held at the
    ///     same part of it as the row was, and says nothing about where the item lands. It is offered the size of what is
    ///     seen of the row, so `.frame(maxWidth: .infinity)` makes it as wide. What you set on the rows, such as a font,
    ///     does not reach it: set it here, or around this view. For the row itself with a look of your own around it, such as
    ///     a shadow, take two values: `{ item, rowPicture in }`.
    ///   - dropLine: your own view in place of the library's line. It is as in the form without `preview:` for a list
    ///     without groups.
    public func lazyReorderContainer<Item: Identifiable, Preview: View, DropLine: View>(
        for itemType: Item.Type, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, LazyReorderSingleGroup>) -> Void)? = nil,
        @ViewBuilder preview: @escaping (Item) -> Preview,
        @ViewBuilder dropLine: @escaping (LazyReorderDropLineState<LazyReorderSingleGroup>) -> DropLine = { _ in EmptyView() }
    ) -> some View where Item.ID: Sendable {
        reorderContainer(dropLine: dropLine) { state, appDrawsLine in
            ReorderContainer<Item, LazyReorderSingleGroup, Preview>(
                groupIDs: [LazyReorderSingleGroup()], listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: preview,
                state: state, onDragChange: onDragChange, appDrawsLine: appDrawsLine
            )
        }
    }

    /// Lets the user drag the rows of a ``LazyReorderForEach`` in this view, a list without groups, with a look of your own
    /// around the picture of the row.
    ///
    /// ```swift
    /// .lazyReorderContainer(for: Item.self) { move in
    ///     move.apply(to: &items)
    /// } preview: { _, rowPicture in
    ///     rowPicture.shadow(radius: 8).scaleEffect(1.03).opacity(0.9)
    /// }
    /// ```
    ///
    /// When the compiler says of such a closure that it "expects 1 argument, but 2 were used", the mistake is inside the
    /// closure, not in its two values.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop. It has the accent color, or the one that
    ///     `lazyReorderStyle(dropPulseColor:)` says. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not later. It is as in
    ///     the form without `preview:`.
    ///   - allowsMove: whether a move may be made. It is as in the form without `preview:`.
    ///   - onDragChange: told when an item is held, which group it is over, and how the drag ended. It is as in the form
    ///     without `preview:`.
    ///   - preview: what follows the pointer, made of the item and of a picture of its row, a ``LazyReorderHeldRowPicture``.
    ///     The point where the row was taken stays at the pointer, whatever you put around that picture. A preview without
    ///     the picture is held as one of the item alone is. What the app paints behind a row without a background of its
    ///     own is in the picture too. With nothing there but the color of the window the picture is clear between its
    ///     parts, so that a shadow falls from the letters: give it `.background(...)` first. A scale of
    ///     much more than 1 makes the picture soft, as it has the pixels of the row. Show a shadow or a scale from the
    ///     first frame: a size or a place that you animate is not followed on its way.
    ///   - dropLine: your own view in place of the library's line. It is as in the form without `preview:` for a list
    ///     without groups.
    public func lazyReorderContainer<Item: Identifiable, Preview: View, DropLine: View>(
        for itemType: Item.Type, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, LazyReorderSingleGroup>) -> Void)? = nil,
        @ViewBuilder preview: @escaping (Item, LazyReorderHeldRowPicture) -> Preview,
        @ViewBuilder dropLine: @escaping (LazyReorderDropLineState<LazyReorderSingleGroup>) -> DropLine = { _ in EmptyView() }
    ) -> some View where Item.ID: Sendable {
        reorderContainer(dropLine: dropLine) { state, appDrawsLine in
            ReorderContainer<Item, LazyReorderSingleGroup, Preview>(
                groupIDs: [LazyReorderSingleGroup()], listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: nil,
                previewWithRowPicture: preview, state: state, onDragChange: onDragChange, appDrawsLine: appDrawsLine
            )
        }
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, a list with groups.
    ///
    /// Put it on the `ScrollView`. While an item is held no other item moves: a line shows where it
    /// would land. An empty group shows it by its background: all of the list's, if that holds nothing else.
    /// Padding around the stack counts as something else. For space at the edges use `contentMargins`.
    ///
    /// To move items between lists too, put one container around all of them, such as the `HStack` they are in,
    /// and give it the groups of all. Each list is a `ScrollView` of its own. They must not overlap, as a drawer over a
    /// list would.
    ///
    /// To keep the list from scrolling at its edges while an item is held, put `scrollDisabled` after this: directly
    /// on the `ScrollView`, before this, it is not seen, and the list still scrolls.
    /// `disabled`, too, goes after this: directly on the `ScrollView` it does not stop a drag.
    ///
    /// No list, group or row may be turned or mirrored inside this view, with `rotationEffect` or a negative
    /// `scaleEffect`. What is inside a row may be, a handle too.
    ///
    /// Wrap a heading that stays in view (`pinnedViews: .sectionHeaders`) in ``LazyReorderHeading``: else a press
    /// or a drop on it means the row under it. Footers that stay in view are not known.
    ///
    /// ```swift
    /// ScrollView {
    ///     LazyVStack {
    ///         ForEach(groups) { group in
    ///             Text(group.title)
    ///             LazyReorderForEach(group.items, in: group.id) { item in Row(item: item) } empty: {
    ///                 Text("No items").frame(maxWidth: .infinity, alignment: .leading)
    ///             }
    ///         }
    ///     }
    /// }
    /// .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in move.apply(to: &groups, items: \.items) }
    /// ```
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - groupIDs: the ids of all groups in the order they are shown, empty ones too, as given to
    ///     ``LazyReorderForEach``. A group that is not among them takes no item and gives none away.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop. It has the accent color, or the one that
    ///     `lazyReorderStyle(dropPulseColor:)` says. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is
    ///     animated in that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse. When you delete an item while it is held, the drop may come before the view is
    ///     updated. Then the id is not in your data any more, and `apply` changes nothing and hands back `nil`. The
    ///     library saves nothing: after your data is changed, save the new order from the move that `apply` hands back,
    ///     and do not wait for the save.
    ///   - allowsMove: whether a move may be made: the one rule of your app for every place, however it depends on the
    ///     item, on where it comes from and on where it would go. It gets the item and the very value that `move` would
    ///     get. A place it refuses shows no line and no background, and a drop there moves nothing. The item's own place
    ///     is never asked about, the rest of its own group is. An item is dropped only where `canDrag` and `acceptsDrop` of
    ///     ``LazyReorderForEach`` and this one all say yes. It is asked when the pointer means another move, again when
    ///     your lists or what it read have changed, and at the release, never for a movement within one place; data that
    ///     SwiftUI is not told of count from the next of those on. The list scrolls while it is asked, so answer at once,
    ///     change nothing in it and look nothing up over the network. Where a view reads `acceptsHeldItem` of a group or
    ///     of its heading, it is also asked about the end of that group, while the pointer is elsewhere. For a move that
    ///     your app makes itself, as from a menu, ask the same function. Over the heading of a closed or an empty group it
    ///     is asked about the end of that group, with `wasDroppedOnHeading`. `nil`, as here by default: every move may be
    ///     made.
    ///   - onDragChange: told when an item is taken, when it comes to another group or to none, and how the drag ended:
    ///     never on each pointer move. Each time it says all there is to know, as a ``LazyReorderDrag``. The end is told
    ///     right after `move`, in the same update. `nil`, as here by default: nobody is told. While an item is held, do
    ///     not delete it, turn dragging off or open a window in it: each cancels the drag. A move from a menu or a key
    ///     tells nothing.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable>(
        for itemType: Item.Type, in groupIDs: some RandomAccessCollection<GroupID>, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, GroupID>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)? = nil
    ) -> some View where Item.ID: Sendable {
        modifier(ReorderContainer<Item, GroupID, EmptyView>(
            groupIDs: Array(groupIDs), listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: nil, onDragChange: onDragChange
        ))
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, with a picture of your own.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - groupIDs: the ids of all groups in the order they are shown, empty ones too, as given to
    ///     ``LazyReorderForEach``. A group that is not among them takes no item and gives none away.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop. It has the accent color, or the one that
    ///     `lazyReorderStyle(dropPulseColor:)` says. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is
    ///     animated in that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse. When you delete an item while it is held, the drop may come before the view is
    ///     updated. Then the id is not in your data any more, and `apply` changes nothing and hands back `nil`. The
    ///     library saves nothing: after your data is changed, save the new order from the move that `apply` hands back,
    ///     and do not wait for the save.
    ///   - allowsMove: whether a move may be made. It is as in the form without `preview:`.
    ///   - onDragChange: told when an item is held, which group it is over, and how the drag ended. It is as in the form
    ///     without `preview:`.
    ///   - preview: what follows the pointer in place of a picture of the row. It may have any size: it is held at the
    ///     same part of it as the row was, and says nothing about where the item lands. It is offered the size of what is
    ///     seen of the row, so `.frame(maxWidth: .infinity)` makes it as wide. What you set on the rows, such as a font,
    ///     does not reach it: set it here, or around this view. For the row itself with a look of your own around it, such as
    ///     a shadow, take two values: `{ item, rowPicture in }`.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View>(
        for itemType: Item.Type, in groupIDs: some RandomAccessCollection<GroupID>, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, GroupID>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)? = nil,
        @ViewBuilder preview: @escaping (Item) -> Preview
    ) -> some View where Item.ID: Sendable {
        modifier(ReorderContainer<Item, GroupID, Preview>(
            groupIDs: Array(groupIDs), listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: preview, onDragChange: onDragChange
        ))
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, a list with groups, with a look of your own
    /// around the picture of the row.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - groupIDs: the ids of all groups in the order they are shown, empty ones too, as given to
    ///     ``LazyReorderForEach``. A group that is not among them takes no item and gives none away.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop. It has the accent color, or the one that
    ///     `lazyReorderStyle(dropPulseColor:)` says. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not later. It is as in
    ///     the form without `preview:`.
    ///   - allowsMove: whether a move may be made. It is as in the form without `preview:`.
    ///   - onDragChange: told when an item is held, which group it is over, and how the drag ended. It is as in the form
    ///     without `preview:`.
    ///   - preview: what follows the pointer, made of the item and of a picture of its row, a ``LazyReorderHeldRowPicture``,
    ///     such as `{ _, rowPicture in rowPicture.shadow(radius: 8) }`. It is as in a list without groups.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View>(
        for itemType: Item.Type, in groupIDs: some RandomAccessCollection<GroupID>, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, GroupID>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)? = nil,
        @ViewBuilder preview: @escaping (Item, LazyReorderHeldRowPicture) -> Preview
    ) -> some View where Item.ID: Sendable {
        modifier(ReorderContainer<Item, GroupID, Preview>(
            groupIDs: Array(groupIDs), listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: nil, previewWithRowPicture: preview,
            onDragChange: onDragChange
        ))
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, with a line of your own.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - groupIDs: the ids of all groups in the order they are shown, as in the form without `preview:`.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop.
    ///   - move: called once for each drop that changes the order. It is as in the form without `dropLine:`.
    ///   - allowsMove: whether a move may be made. It is as in the form without `dropLine:`.
    ///   - onDragChange: told when an item is held, which group it is over, and how the drag ended. It is as in the form
    ///     without `dropLine:`.
    ///   - dropLine: your own view in place of the library's line. It is as in a list without groups, and
    ///     `line.groupID` has the type of your ids.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, DropLine: View>(
        for itemType: Item.Type, in groupIDs: some RandomAccessCollection<GroupID>, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, GroupID>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)? = nil,
        @ViewBuilder dropLine: @escaping (LazyReorderDropLineState<GroupID>) -> DropLine
    ) -> some View where Item.ID: Sendable {
        reorderContainer(dropLine: dropLine) { state, appDrawsLine in
            ReorderContainer<Item, GroupID, EmptyView>(
                groupIDs: Array(groupIDs), listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: nil,
                state: state, onDragChange: onDragChange, appDrawsLine: appDrawsLine
            )
        }
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, with a picture and a line of your own.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - groupIDs: the ids of all groups in the order they are shown, as in the form without `preview:`.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop.
    ///   - move: called once for each drop that changes the order. It is as in the form without `dropLine:`.
    ///   - allowsMove: whether a move may be made. It is as in the form without `dropLine:`.
    ///   - onDragChange: told when an item is held, which group it is over, and how the drag ended. It is as in the form
    ///     without `dropLine:`.
    ///   - preview: what follows the pointer. It is as in the form without `dropLine:`.
    ///   - dropLine: your own view in place of the library's line. It is as in a list without groups, and
    ///     `line.groupID` has the type of your ids.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View, DropLine: View>(
        for itemType: Item.Type, in groupIDs: some RandomAccessCollection<GroupID>, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, GroupID>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)? = nil,
        @ViewBuilder preview: @escaping (Item) -> Preview,
        @ViewBuilder dropLine: @escaping (LazyReorderDropLineState<GroupID>) -> DropLine
    ) -> some View where Item.ID: Sendable {
        reorderContainer(dropLine: dropLine) { state, appDrawsLine in
            ReorderContainer<Item, GroupID, Preview>(
                groupIDs: Array(groupIDs), listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: preview,
                state: state, onDragChange: onDragChange, appDrawsLine: appDrawsLine
            )
        }
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, with a look of your own around the
    /// picture of the row and a line of your own.
    /// - Parameters:
    ///   - itemType: the type of the items.
    ///   - groupIDs: the ids of all groups in the order they are shown, as in the form without `preview:`.
    ///   - listAxis: the way the items go, in every list that says nothing else with `lazyReorderListAxis`. `.vertical`,
    ///     as here by default: a `LazyVStack` in a `ScrollView`. `.horizontal`: a `LazyHStack` in a `ScrollView(.horizontal)`. What is said here of the top, the bottom and the
    ///     height of a row holds there for its left side, its right side and its width, and the other way round where text runs from right to left.
    ///   - isEnabled: whether items can be dragged now.
    ///   - showsDropPulse: whether a band pulses once around the item on a drop.
    ///   - move: called once for each drop that changes the order. It is as in the form without `dropLine:`.
    ///   - allowsMove: whether a move may be made. It is as in the form without `dropLine:`.
    ///   - onDragChange: told when an item is held, which group it is over, and how the drag ended. It is as in the form
    ///     without `dropLine:`.
    ///   - preview: what follows the pointer. It is as in the form without `dropLine:`.
    ///   - dropLine: your own view in place of the library's line. It is as in a list without groups, and
    ///     `line.groupID` has the type of your ids.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View, DropLine: View>(
        for itemType: Item.Type, in groupIDs: some RandomAccessCollection<GroupID>, listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, GroupID>) -> Bool)? = nil,
        onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)? = nil,
        @ViewBuilder preview: @escaping (Item, LazyReorderHeldRowPicture) -> Preview,
        @ViewBuilder dropLine: @escaping (LazyReorderDropLineState<GroupID>) -> DropLine
    ) -> some View where Item.ID: Sendable {
        reorderContainer(dropLine: dropLine) { state, appDrawsLine in
            ReorderContainer<Item, GroupID, Preview>(
                groupIDs: Array(groupIDs), listAxis: listAxis, isEnabled: isEnabled, showsDropPulse: showsDropPulse, move: move, allowsMove: allowsMove, preview: nil, previewWithRowPicture: preview,
                state: state, onDragChange: onDragChange, appDrawsLine: appDrawsLine
            )
        }
    }

    /// An `EmptyView` for the line is the library's line, as it is for `empty:`.
    @ViewBuilder private func reorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View, DropLine: View>(
        dropLine: @escaping (LazyReorderDropLineState<GroupID>) -> DropLine,
        container: @escaping (DragState<Item.ID, GroupID>, _ appDrawsLine: Bool) -> ReorderContainer<Item, GroupID, Preview>
    ) -> some View where Item.ID: Sendable {
        if DropLine.self == EmptyView.self {
            modifier(container(.init(), false))
        } else {
            modifier(ReorderContainerWithDropLine(dropLine: dropLine) { container($0, true) })
        }
    }
}

/// Holds the drag, and draws the picture, the line and the pulse above the list.
struct ReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View>: ViewModifier where Item.ID: Sendable {
    let groupIDs: [GroupID]
    let listAxis: Axis
    let isEnabled: Bool
    let showsDropPulse: Bool
    let move: (LazyReorderMove<Item.ID, GroupID>) -> Void
    /// The app's rule for every place, for an item of any group. `nil`: every move may be made.
    let allowsMove: ((Any, LazyReorderMove<Item.ID, GroupID>) -> Bool)?
    /// What the app is told of each drag. `nil`: nothing.
    let onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)?
    /// What the app draws to follow the pointer, of either form.
    let preview: ((Item, LazyReorderHeldRowPicture) -> Preview)?
    /// The app draws the line itself, above what is drawn here.
    private let appDrawsLine: Bool
    /// Whether a picture of the row is taken at the press: to show it as it is, or to give it to the app's preview.
    private let takesPicture: Bool
    @State private var state: DragState<Item.ID, GroupID>
    /// Lets go of the item however the drag ends, also when no release is ever told. No view reads it, so
    /// the end of a drag evaluates none.
    @GestureState(initialValue: ActivePress(), reset: { activePress, _ in MainActor.assumeIsolated { activePress.end() } }) private var activePress
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.isScrollEnabled) private var isScrollEnabled
    @Environment(\.layoutDirection) private var layoutDirection

    /// A shaky click is less than this, in points.
    private static var minimumDragDistance: CGFloat { 4 }

    /// - Parameter state: a test looks into it. An app never sees it.
    init(
        groupIDs: [GroupID], listAxis: Axis = .vertical, isEnabled: Bool = true, showsDropPulse: Bool, move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        allowsMove: ((Item, LazyReorderMove<Item.ID, GroupID>) -> Bool)? = nil,
        preview: ((Item) -> Preview)?, previewWithRowPicture: ((Item, LazyReorderHeldRowPicture) -> Preview)? = nil,
        state: DragState<Item.ID, GroupID> = .init(), onDragChange: ((LazyReorderDrag<Item.ID, GroupID>) -> Void)? = nil,
        appDrawsLine: Bool = false
    ) {
        self.appDrawsLine = appDrawsLine
        self.onDragChange = onDragChange
        self.groupIDs = groupIDs
        self.listAxis = listAxis
        self.isEnabled = isEnabled
        self.showsDropPulse = showsDropPulse
        self.move = move
        self.allowsMove = allowsMove.map { appAllowsMove in
            { held, move in
                if let item = held as? Item { return appAllowsMove(item, move) }
                #if DEBUG
                ItemTypeMismatch.warnOfItemInAllowsMove(held, Item.self)
                #endif
                return false
            }
        }
        self.preview = preview.map { previewOfItem in { item, _ in previewOfItem(item) } } ?? previewWithRowPicture
        takesPicture = preview == nil
        _state = State(initialValue: state)
    }

    func body(content: Content) -> some View {
        // Not observed by any view, so it is safe to write here. Before the rows ask.
        let _ = state.updateGroupOrder(groupIDs)
        let listDirection = ListDirection(listAxis, in: layoutDirection)
        let _ = state.updateListDirection(listDirection)
        let _ = state.onDragChange = onDragChange
        // Only kept here: a body never asks it, or SwiftUI would watch what it reads.
        let _ = state.updateAllowsMove(allowsMove)
        let _ = state.appDrawsLine = appDrawsLine
        content
            .environment(state)
            .environment(state.headings)
            .environment(\.reorderListDirection, listDirection)
            // An animation of the app's own must not make a dropped item slide.
            .transaction {
                guard state.areAnimationsDisabled else { return }
                $0.animation = nil
                $0.disablesAnimations = true
            }
            .gesture(drag, isEnabled: isEnabled)
            .coordinateSpace(.named(ContainerSpace()))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { state.containerBounds = CGRect(origin: .zero, size: $0) }
            // The app may move the container under a pointer that stands still.
            .onDrawnWindowPlaceChange { state.containerDrawn(at: $0) }
            // The line and what is with it are not animated. In a group they still go along when the app animates what is
            // above the container.
            .overlay { ReorderLayer(state: state, preview: preview, appDrawsLine: appDrawsLine).geometryGroup() }
            .onChange(of: showsDropPulse && !isMotionReduced, initial: true) { state.showsPulse = $1 }
            .onChange(of: isEnabled) { if !$1 { state.cancel() } }
            // What is held was taken from a list that went the other way.
            .onChange(of: listDirection) { state.cancel() }
            .onChange(of: isScrollEnabled, initial: true) { state.isScrollEnabled = $1 }
    }

    private struct ActivePress {
        var state: DragState<Item.ID, GroupID>?

        /// After the release itself, which may be told later.
        func end() {
            guard let state else { return }
            let pressNumber = state.pressNumber
            Task { state.dragEnded(pressNumber: pressNumber) }
        }
    }

    /// Whether the event that is handled now is the release of the button.
    private var isMouseUpEvent: Bool { state.overlay?.window?.currentEvent?.type == .leftMouseUp }
    /// Whether the pointer was already more than 12 points from the press before the list is told of it.
    private var pressWentTooFar: Bool { state.overlay?.pressWatch.path?.wentTooFar == true }
    /// Whether another button came up during this press.
    private var otherButtonWasReleased: Bool { state.overlay?.pressWatch.path?.otherButtonWasReleased == true }

    private var drag: some Gesture {
        DragGesture(minimumDistance: Self.minimumDragDistance, coordinateSpace: .named(ContainerSpace()))
            .updating($activePress) { _, activePress, _ in if activePress.state == nil { activePress.state = state } }
            .onChanged {
                // A press on a button is the button's. It is told here after all when it is let go beside it: then no
                // item is moved, as nobody saw one held. Or when the button is taken away or disabled under it: then
                // it is refused only if the pointer was already more than 12 points away, and nearer the item is held
                // as in any drag. A row's own gesture that gives the press up later than that is refused as well.
                guard state.isDragActive || !isMouseUpEvent && !pressWentTooFar && !otherButtonWasReleased else { return }
                state.drag(from: $0.startLocation, to: $0.location, takesPicture: takesPicture, appDrawsPreview: preview != nil)
            }
            .onEnded { state.drop(at: $0.location, move: move) }
    }
}

/// What is drawn above the list. Nothing in it takes a click.
private struct ReorderLayer<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View>: View where Item.ID: Sendable {
    let state: DragState<Item.ID, GroupID>
    let preview: ((Item, LazyReorderHeldRowPicture) -> Preview)?
    let appDrawsLine: Bool
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        // Overlays: whatever their size, they never change where the others stand.
        DragOverlay { state.overlay = $0 }
            // Under the picture: it is the background of a group.
            .background(alignment: .topLeading) { DropHighlight(state: state) }
            .overlay(alignment: .topLeading) { if let preview { HeldItemPreview(state: state, direction: direction, preview: preview) } }
            // Above the picture, which never hides it.
            .overlay(alignment: .topLeading) { if !appDrawsLine { LibraryDropLine(state: state) } }
            .background { PassCountReader(state: state, count: \.firstPassCount) }
            .background { PassCountReader(state: state, count: \.secondPassCount) }
        // Places are counted from the left, also where text runs from right to left. What the app draws itself runs as
        // the app does.
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// `DragState.applyWaitingChanges` needs one of these for each pass. Not an `EmptyView`: SwiftUI never evaluates one, and it
/// would read nothing.
private struct PassCountReader<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: View {
    let state: DragState<ItemID, GroupID>
    let count: KeyPath<DragState<ItemID, GroupID>, Int>

    var body: some View {
        let _ = state[keyPath: count]
        Color.clear
    }
}

/// The preview an app draws itself. It reads nothing that a pointer move changes, so no move evaluates it.
private struct HeldItemPreview<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View>: View where Item.ID: Sendable {
    let state: DragState<Item.ID, GroupID>
    /// The app's own.
    let direction: LayoutDirection
    let preview: (Item, LazyReorderHeldRowPicture) -> Preview

    var body: some View {
        if let held = state.heldPicture, let item = held.item as? Item {
            let rowPicture = LazyReorderHeldRowPicture(held) { state.rowPicture($0, drawsGrabPointAt: $1) } disappeared: { state.rowPictureDisappeared($0) }
            // The area of the row.
            Color.clear
                .frame(width: held.size.width, height: held.size.height)
                .overlay(alignment: .topLeading) {
                    preview(item, rowPicture).environment(\.layoutDirection, direction).modifier(HoldAtSamePart(state: state, held: held))
                }
                .coordinateSpace(.named(HeldPreviewSpace()))
                .modifier(FollowPointer(state: state, held: held))
                // A new one for each press, so that its row picture tells anew where it is drawn.
                .id(held.pressNumber)
        }
    }
}

/// A preview without a row picture in it may have any size: it is held at the same part of it as the row was.
private struct HoldAtSamePart<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: ViewModifier {
    let state: DragState<ItemID, GroupID>
    let held: HeldPicture

    func body(content: Content) -> some View {
        let isHeldBySize = state.grabPointInPreview == nil
        let grabPoint = held.grabPoint, size = held.size
        content.visualEffect { content, own in
            content.offset(
                x: isHeldBySize ? grabPoint.x - own.size.width * grabPoint.x / max(size.width, 1) : 0,
                y: isHeldBySize ? grabPoint.y - own.size.height * grabPoint.y / max(size.height, 1) : 0
            )
        }
    }
}

/// Moves a preview with the pointer. Only this reads the pointer: what it moves is not evaluated for it.
private struct FollowPointer<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: ViewModifier {
    let state: DragState<ItemID, GroupID>
    let held: HeldPicture

    func body(content: Content) -> some View {
        let origin = state.previewOrigin(of: held)
        content.offset(x: origin.x, y: origin.y)
    }
}

private struct LibraryDropLine<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: View {
    let state: DragState<ItemID, GroupID>

    var body: some View {
        let look = state.targetLook
        // Always there: to show it is less work than to build it.
        let line = state.drawnLine ?? .zero
        Capsule()
            // One shape whatever the color is, so that it is the same view.
            .fill(look?.dropLineColor.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint))
            .frame(width: line.width, height: line.height)
            .offset(x: line.minX, y: line.minY)
            .opacity(state.line == nil ? 0 : 1)
            // It is where the item would land, never on its way there.
            .transaction { $0.animation = nil }
    }
}
