/// What the user moved: where the item was, and where it is now.
///
/// Give it to ``apply(to:)`` or ``apply(to:items:)``, which move the item in your data and hand back the move as it was
/// made there: save that one. Or read its values and move the item in your own store. The library saves nothing. Ids
/// say what goes where, see ``LazyReorderPlace`` for the index.
nonisolated public struct LazyReorderMove<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Hashable, Sendable {
    /// The item that was dragged.
    public let itemID: ItemID
    /// Where the item was right before the release, as the list knew it. The list may not know yet what your app changed
    /// right before: what ``apply(to:items:)`` hands back is as your data has it.
    public let source: LazyReorderPlace<ItemID, GroupID>
    /// Where the item is after the move. After a drop on a heading, the end of that group.
    public let destination: LazyReorderPlace<ItemID, GroupID>
    /// It was dropped on the heading of a group that is closed or empty, see ``LazyReorderHeading``. So no place in the
    /// group was chosen: `destination.nextItemID` is `nil`, as after the last row, and ``apply(to:items:)`` puts the item
    /// at the end. An app that keeps its groups in an order of its own places the item itself.
    public let wasDroppedOnHeading: Bool

    /// `nil`: nothing would change, or the item would stand beside itself.
    init?(itemID: ItemID, source: LazyReorderPlace<ItemID, GroupID>, destination: LazyReorderPlace<ItemID, GroupID>, wasDroppedOnHeading: Bool = false) {
        guard source != destination, destination.previousItemID != itemID, destination.nextItemID != itemID else { return nil }
        self.itemID = itemID
        self.source = source
        self.destination = destination
        self.wasDroppedOnHeading = wasDroppedOnHeading
    }

    private init(reversing move: Self) {
        itemID = move.itemID
        source = move.destination
        destination = move.source
        wasDroppedOnHeading = false
    }

    /// The move that puts the item back, from ``destination`` to ``source``: for an undo, or for a save that failed. Make
    /// it from the move that `apply` handed back. Its `apply` hands back `nil`, and changes nothing, when the item, its
    /// old group or the item that followed it is gone.
    public var reversedMove: Self { Self(reversing: self) }
}

/// The group of a list that has no groups. You never need to write it.
nonisolated public struct LazyReorderSingleGroup: Hashable, Sendable {
    init() {}
}

nonisolated private extension Collection {
    func index(atOffset offset: Int) -> Index { index(startIndex, offsetBy: offset) }
    func offset(where isWanted: (Element) -> Bool) -> Int? { firstIndex(where: isWanted).map { distance(from: startIndex, to: $0) } }
}

nonisolated extension LazyReorderMove where GroupID == LazyReorderSingleGroup {
    /// The move of an item in an app's data, a list without groups: before `beforeItemID`, or to the end with `nil`.
    /// `nil` when nothing would change, or one of the two items is not there.
    init?<Items: Collection>(itemID: ItemID, beforeItemID: ItemID?, in items: Items)
    where Items.Element: Identifiable, Items.Element.ID == ItemID {
        guard let ownIndex = items.offset(where: { $0.id == itemID }),
              let insertionOffset = beforeItemID == nil ? items.count : items.offset(where: { $0.id == beforeItemID })
        else { return nil }
        func place(before offset: Int) -> LazyReorderPlace<ItemID, GroupID> {
            LazyReorderPlace(
                groupID: LazyReorderSingleGroup(), insertionOffset: offset, ownIndex: ownIndex, itemCount: items.count,
                itemIDAt: { items[items.index(atOffset: $0)].id }
            )
        }
        self.init(itemID: itemID, source: place(before: ownIndex), destination: place(before: insertionOffset))
    }

    /// Moves the item in a list without groups, and hands back the move as it was made in `items`: not an undo, see
    /// ``reversedMove``. `nil` when nothing changed: the item, or the one it goes before, is not there any more, or it is
    /// at its place already. Inside `withAnimation`, when you don't use what comes back, write
    /// `_ = withAnimation { move.apply(to: &items) }`, or the compiler warns that the result is not used.
    @discardableResult public func apply<Items: RangeReplaceableCollection>(to items: inout Items) -> Self?
    where Items.Element: Identifiable, Items.Element.ID == ItemID {
        guard let found = Self(itemID: itemID, beforeItemID: destination.nextItemID, in: items),
              let made = Self(itemID: itemID, source: found.source, destination: found.destination, wasDroppedOnHeading: wasDroppedOnHeading)
        else { return nil }
        let moved = items.remove(at: items.index(atOffset: made.source.indexInGroup))
        items.insert(moved, at: items.index(atOffset: made.destination.indexInGroup))
        return made
    }
}

nonisolated extension LazyReorderMove {
    /// The move of an item in an app's data, a list of groups: into `toGroupID`, before `beforeItemID` there, or to its
    /// end with `nil`. `nil` when nothing would change, or an item or the group is not there.
    init?<Groups: Collection, Items: Collection>(
        itemID: ItemID, toGroupID: GroupID, beforeItemID: ItemID?, in groups: Groups, items: KeyPath<Groups.Element, Items>
    ) where Groups.Element: Identifiable, Groups.Element.ID == GroupID, Items.Element: Identifiable, Items.Element.ID == ItemID {
        guard let newGroup = groups.first(where: { $0.id == toGroupID }),
              let insertionOffset = beforeItemID == nil ? newGroup[keyPath: items].count : newGroup[keyPath: items].offset(where: { $0.id == beforeItemID }),
              let oldGroup = groups.first(where: { $0[keyPath: items].contains { $0.id == itemID } }),
              let ownIndex = oldGroup[keyPath: items].offset(where: { $0.id == itemID })
        else { return nil }
        let oldItems = oldGroup[keyPath: items], newItems = newGroup[keyPath: items]
        self.init(
            itemID: itemID,
            source: LazyReorderPlace(
                groupID: oldGroup.id, insertionOffset: ownIndex, ownIndex: ownIndex, itemCount: oldItems.count,
                itemIDAt: { oldItems[oldItems.index(atOffset: $0)].id }
            ),
            destination: LazyReorderPlace(
                groupID: toGroupID, insertionOffset: insertionOffset, ownIndex: oldGroup.id == toGroupID ? ownIndex : nil, itemCount: newItems.count,
                itemIDAt: { newItems[newItems.index(atOffset: $0)].id }
            )
        )
    }

    /// Moves the item in a list of groups, within its group or to another one, and hands back the move as it was made in
    /// `groups`: not an undo, see ``reversedMove``. `nil` when nothing changed: the item, the group, or the item it goes
    /// before is not there any more, or it is at its place already. Inside `withAnimation`, when you don't use what comes
    /// back, write `_ = withAnimation { move.apply(to: &groups, items: \.items) }`, or the compiler warns that the result
    /// is not used.
    /// - Parameter items: where a group keeps its items, for example `\.items`.
    @discardableResult public func apply<Groups: MutableCollection, Items: RangeReplaceableCollection>(
        to groups: inout Groups, items: WritableKeyPath<Groups.Element, Items>
    ) -> Self? where Groups.Element: Identifiable, Groups.Element.ID == GroupID, Items.Element: Identifiable, Items.Element.ID == ItemID {
        guard let found = Self(itemID: itemID, toGroupID: destination.groupID, beforeItemID: destination.nextItemID, in: groups, items: items),
              let made = Self(itemID: itemID, source: found.source, destination: found.destination, wasDroppedOnHeading: wasDroppedOnHeading),
              let oldGroup = groups.firstIndex(where: { $0.id == made.source.groupID }),
              let newGroup = groups.firstIndex(where: { $0.id == made.destination.groupID })
        else { return nil }
        let moved = groups[oldGroup][keyPath: items].remove(at: groups[oldGroup][keyPath: items].index(atOffset: made.source.indexInGroup))
        groups[newGroup][keyPath: items].insert(moved, at: groups[newGroup][keyPath: items].index(atOffset: made.destination.indexInGroup))
        return made
    }
}
