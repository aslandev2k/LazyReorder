/// Where an item stands in its group: one end of a ``LazyReorderMove``, where the item was or where it is now.
///
/// The ids say the place also in a list that shows a part of your data. The index counts the items given to
/// ``LazyReorderForEach``, or to the `init` of a move you make yourself: in such a list it is not the place in your data.
nonisolated public struct LazyReorderPlace<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Hashable, Sendable {
    /// The group, as given to ``LazyReorderForEach``. In a list without groups it says nothing.
    public let groupID: GroupID
    /// From 0, among the items of the group, counted with the moved item itself taken out. So at the destination it is
    /// where the item stands in the new order, also when it moved toward the end of its own group. It is not an offset for
    /// `move(fromOffsets:toOffset:)` of SwiftUI, which counts with the item still in its old place.
    public let indexInGroup: Int
    /// The item before it, `nil` for the first of the group. Never the moved item itself.
    public let previousItemID: ItemID?
    /// The item after it, `nil` for the last of the group. Never the moved item itself.
    public let nextItemID: ItemID?

    /// The one rule: where an item stands once it is put before what is at `insertionOffset` now.
    /// - Parameters:
    ///   - insertionOffset: among the items as they are, the moved one still in its place. `itemCount`: at the end.
    ///   - ownIndex: where the moved item is now, if it is in this group. With the same offset this is the place it has.
    ///   - itemCount: how many items the group has now.
    ///   - itemIDAt: the id at an index of the group. Two are read at most, however long the group is.
    init(groupID: GroupID, insertionOffset: Int, ownIndex: Int?, itemCount: Int, itemIDAt: (Int) -> ItemID) {
        let previous = insertionOffset - 1 == ownIndex ? insertionOffset - 2 : insertionOffset - 1
        let next = insertionOffset == ownIndex ? insertionOffset + 1 : insertionOffset
        self.groupID = groupID
        indexInGroup = ownIndex.map { $0 < insertionOffset } == true ? insertionOffset - 1 : insertionOffset
        previousItemID = previous >= 0 ? itemIDAt(previous) : nil
        nextItemID = next < itemCount ? itemIDAt(next) : nil
    }
}
