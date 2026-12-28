/// Where the user dropped an item.
///
/// Give it to ``apply(to:)`` or ``apply(to:items:)``, or read its values and move the item in your
/// own store. Ids say what goes where, never places in an array.
nonisolated public struct LazyReorderMove<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Hashable, Sendable {
    /// The item that was dragged.
    public let itemID: ItemID
    /// The group it was dropped into, as given to ``LazyReorderForEach``.
    public let groupID: GroupID
    /// The item it now stands before. `nil`: it is the last one of the group.
    public let nextItemID: ItemID?
    /// It was dropped on the heading of a group that is closed or empty, see ``LazyReorderHeading``. So no place in the
    /// group was chosen: `nextItemID` is `nil`, as after the last row, and ``apply(to:items:)`` puts the item at the end. An
    /// app that keeps its groups in an order of its own places the item itself.
    public let wasDroppedOnHeading: Bool

    init(itemID: ItemID, groupID: GroupID, nextItemID: ItemID?, wasDroppedOnHeading: Bool = false) {
        self.itemID = itemID
        self.groupID = groupID
        self.nextItemID = nextItemID
        self.wasDroppedOnHeading = wasDroppedOnHeading
    }
}

/// The group of a list that has no groups. You never need to write it.
nonisolated public struct LazyReorderSingleGroup: Hashable, Sendable {
    init() {}
}

nonisolated extension LazyReorderMove {
    /// Moves the item in a list without groups.
    ///
    /// Changes nothing when the item, or the one it goes before, is not there any more.
    public func apply<Items: RangeReplaceableCollection>(to items: inout Items)
    where Items.Element: Identifiable, Items.Element.ID == ItemID, GroupID == LazyReorderSingleGroup {
        guard itemID != nextItemID,
              let from = items.firstIndex(where: { $0.id == itemID }),
              nextItemID == nil || items.contains(where: { $0.id == nextItemID })
        else { return }
        let moved = items.remove(at: from)
        items.insert(moved, at: Self.index(of: nextItemID, in: items))
    }

    /// Moves the item in a list of groups, within its group or to another one.
    ///
    /// Changes nothing when the item, the group, or the item it goes before is not there any more.
    /// - Parameter items: where a group keeps its items, for example `\.items`.
    public func apply<Groups: MutableCollection, Items: RangeReplaceableCollection>(
        to groups: inout Groups, items: WritableKeyPath<Groups.Element, Items>
    ) where Groups.Element: Identifiable, Groups.Element.ID == GroupID, Items.Element: Identifiable, Items.Element.ID == ItemID {
        guard itemID != nextItemID,
              let target = groups.firstIndex(where: { $0.id == groupID }),
              nextItemID == nil || groups[target][keyPath: items].contains(where: { $0.id == nextItemID }),
              let source = groups.firstIndex(where: { $0[keyPath: items].contains { $0.id == itemID } }),
              let from = groups[source][keyPath: items].firstIndex(where: { $0.id == itemID })
        else { return }
        let moved = groups[source][keyPath: items].remove(at: from)
        groups[target][keyPath: items].insert(moved, at: Self.index(of: nextItemID, in: groups[target][keyPath: items]))
    }

    private static func index<Items: Collection>(of next: ItemID?, in items: Items) -> Items.Index
    where Items.Element: Identifiable, Items.Element.ID == ItemID {
        next.flatMap { next in items.firstIndex { $0.id == next } } ?? items.endIndex
    }
}
