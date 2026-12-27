/// Where the user dropped an item.
///
/// Give it to ``apply(to:)`` or ``apply(to:items:)``, or read the three values and move the item
/// in your own store. Ids say what goes where, never places in an array.
nonisolated public struct LazyReorderMove<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Hashable, Sendable {
    /// The item that was dragged.
    public let item: ItemID
    /// The group it was dropped into, as given to ``LazyReorderForEach``.
    public let group: GroupID
    /// The item it now stands before. `nil`: it is the last one of the group.
    public let before: ItemID?
    /// It was dropped on the heading of a group that is closed or empty, see ``LazyReorderHeading``. So no place in the
    /// group was chosen: `before` is `nil`, as after the last row, and ``apply(to:items:)`` puts the item at the end. An
    /// app that keeps its groups in an order of its own places the item itself.
    public let isOnHeading: Bool

    init(item: ItemID, group: GroupID, before: ItemID?, isOnHeading: Bool = false) {
        self.item = item
        self.group = group
        self.before = before
        self.isOnHeading = isOnHeading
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
        guard item != before,
              let from = items.firstIndex(where: { $0.id == item }),
              before == nil || items.contains(where: { $0.id == before })
        else { return }
        let moved = items.remove(at: from)
        items.insert(moved, at: Self.place(of: before, in: items))
    }

    /// Moves the item in a list of groups, within its group or to another one.
    ///
    /// Changes nothing when the item, the group, or the item it goes before is not there any more.
    /// - Parameter items: where a group keeps its items, for example `\.items`.
    public func apply<Groups: MutableCollection, Items: RangeReplaceableCollection>(
        to groups: inout Groups, items: WritableKeyPath<Groups.Element, Items>
    ) where Groups.Element: Identifiable, Groups.Element.ID == GroupID, Items.Element: Identifiable, Items.Element.ID == ItemID {
        guard item != before,
              let target = groups.firstIndex(where: { $0.id == group }),
              before == nil || groups[target][keyPath: items].contains(where: { $0.id == before }),
              let source = groups.firstIndex(where: { $0[keyPath: items].contains { $0.id == item } }),
              let from = groups[source][keyPath: items].firstIndex(where: { $0.id == item })
        else { return }
        let moved = groups[source][keyPath: items].remove(at: from)
        groups[target][keyPath: items].insert(moved, at: Self.place(of: before, in: groups[target][keyPath: items]))
    }

    private static func place<Items: Collection>(of next: ItemID?, in items: Items) -> Items.Index
    where Items.Element: Identifiable, Items.Element.ID == ItemID {
        next.flatMap { next in items.firstIndex { $0.id == next } } ?? items.endIndex
    }
}
