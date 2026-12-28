@testable import LazyReorder

/// Where a move ends, as most tests name it: the item, its group, and the item it now stands before.
struct MoveEnd<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable {
    let itemID: ItemID
    let groupID: GroupID
    let nextItemID: ItemID?
    let wasDroppedOnHeading: Bool

    init(itemID: ItemID, groupID: GroupID, nextItemID: ItemID?, wasDroppedOnHeading: Bool = false) {
        self.itemID = itemID
        self.groupID = groupID
        self.nextItemID = nextItemID
        self.wasDroppedOnHeading = wasDroppedOnHeading
    }

    init(_ move: LazyReorderMove<ItemID, GroupID>) {
        self.init(itemID: move.itemID, groupID: move.destination.groupID, nextItemID: move.destination.nextItemID, wasDroppedOnHeading: move.wasDroppedOnHeading)
    }

    /// The move to here from where the item is in these groups. `nil`: there is none.
    func move<Groups: Collection, Items: Collection>(in groups: Groups, items: KeyPath<Groups.Element, Items>) -> LazyReorderMove<ItemID, GroupID>?
    where Groups.Element: Identifiable, Groups.Element.ID == GroupID, Items.Element: Identifiable, Items.Element.ID == ItemID {
        LazyReorderMove(itemID: itemID, toGroupID: groupID, beforeItemID: nextItemID, in: groups, items: items)
    }

    /// Moves the item there, as `LazyReorderMove.apply` does.
    func apply<Groups: MutableCollection, Items: RangeReplaceableCollection>(to groups: inout Groups, items: WritableKeyPath<Groups.Element, Items>)
    where Groups.Element: Identifiable, Groups.Element.ID == GroupID, Items.Element: Identifiable, Items.Element.ID == ItemID {
        move(in: groups, items: items)?.apply(to: &groups, items: items)
    }
}

func == <ItemID, GroupID>(move: LazyReorderMove<ItemID, GroupID>?, end: MoveEnd<ItemID, GroupID>) -> Bool { move.map(MoveEnd.init) == end }

func == <ItemID, GroupID>(moves: [LazyReorderMove<ItemID, GroupID>], ends: [MoveEnd<ItemID, GroupID>]) -> Bool { moves.map(MoveEnd.init) == ends }

extension MoveEnd where GroupID == LazyReorderSingleGroup {
    func apply<Items: RangeReplaceableCollection>(to items: inout Items) where Items.Element: Identifiable, Items.Element.ID == ItemID {
        LazyReorderMove(itemID: itemID, beforeItemID: nextItemID, in: items)?.apply(to: &items)
    }
}
