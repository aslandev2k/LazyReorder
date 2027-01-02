/// One drag as your app is told of it, by `onDragChange:` of `lazyReorderContainer`: that an item is held, which
/// group it is over, and how the drag ended. Each time it says all of that, so your app has nothing to remember.
///
/// It is told when an item is taken, when it comes to another group or to none, when the answer whether it can be
/// dropped there changes, and when the drag ends: never on each pointer move. Each drag that was told to begin is told
/// to end once, however it ends. A move from a menu or a key is no drag, and nothing is told of it.
nonisolated public struct LazyReorderDrag<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Hashable, Sendable {
    /// The item that is held, or was.
    public let itemID: ItemID
    /// Where it was taken from, as your data is now: other items may have come or gone before it since. Of an item that
    /// is gone, as it was told last.
    public let source: LazyReorderPlace<ItemID, GroupID>
    /// What happened now.
    public let event: LazyReorderDragEvent
    /// The group the item is over, also one that does not take it, see ``targetAcceptsHeldItem``. `nil`: it is over no
    /// group, or the drag is over. In a list without groups only `nil` or not says something.
    public let targetedGroupID: GroupID?
    /// What ``targetedGroupID`` was when your app was told before this. `nil` in the first one. With
    /// ``LazyReorderDragEvent/targetChanged`` it can be the same group: then only the answer changed.
    public let targetedGroupIDBeforeChange: GroupID?
    /// Whether the targeted group takes the item where the pointer is. `false` also while there is no targeted group.
    /// With `allowsMove:` on the container it can differ from place to place in one group.
    public let targetAcceptsHeldItem: Bool
    /// The move that `move` was called with, right before this. `nil` but for ``LazyReorderDragEvent/dropped``.
    public let completedMove: LazyReorderMove<ItemID, GroupID>?

    /// Whether the item is still held. `false` once the drag is over, however it ended.
    public var isInProgress: Bool { event == .began || event == .targetChanged }
}

/// What happened in a drag, see ``LazyReorderDrag``. More may come in a later version, so a `switch` over it needs a
/// `default`: to know that a drag is over, ask ``LazyReorderDrag/isInProgress``.
nonisolated public struct LazyReorderDragEvent: Hashable, Sendable {
    private nonisolated enum Kind: Hashable, Sendable {
        case began, targetChanged, dropped, droppedWithoutMove, cancelled
    }

    private let kind: Kind

    /// An item is held from now on. The first one of each drag.
    public static let began = Self(kind: .began)
    /// The item is over another group or over none, or the answer whether it can be dropped there has changed.
    public static let targetChanged = Self(kind: .targetChanged)
    /// The item was dropped in a new place, and `move` was called. Also when your app left its data as they were.
    public static let dropped = Self(kind: .dropped)
    /// The item was let go over a group, and nothing moves: in its own place, or where it is not taken.
    public static let droppedWithoutMove = Self(kind: .droppedWithoutMove)
    /// The drag was cancelled: with Esc, by a drop outside all groups, when the window or the app lost the keyboard, when
    /// the list or the item went away or the item was locked, when dragging was turned off, or when `listAxis` or the text
    /// direction of a horizontal list changed.
    public static let cancelled = Self(kind: .cancelled)
}

/// The group under the pointer while an item is held, and whether it takes the item.
nonisolated struct TargetedGroup<GroupID: Hashable & Sendable>: Equatable, Sendable {
    /// `nil`: the pointer is over no group.
    var groupID: GroupID?
    var acceptsHeldItem = false
}

nonisolated extension LazyReorderDrag {
    /// What there is to tell of a drag that goes on.
    /// - Parameters:
    ///   - lastTold: what was told last. `nil`: nothing yet, so this is the begin.
    ///   - source: where the item is now.
    /// - Returns: `nil` when the group and its answer are those that were told.
    static func dragToTell(
        after lastTold: Self?, itemID: ItemID, source: LazyReorderPlace<ItemID, GroupID>, targeted: TargetedGroup<GroupID>
    ) -> Self? {
        if let lastTold, lastTold.targetedGroupID == targeted.groupID, lastTold.targetAcceptsHeldItem == targeted.acceptsHeldItem { return nil }
        return Self(
            itemID: itemID, source: source, event: lastTold == nil ? .began : .targetChanged, targetedGroupID: targeted.groupID,
            targetedGroupIDBeforeChange: lastTold?.targetedGroupID, targetAcceptsHeldItem: targeted.acceptsHeldItem, completedMove: nil
        )
    }

    /// The last one of this drag, told after this one: it is over no group then.
    func ended(_ event: LazyReorderDragEvent, source: LazyReorderPlace<ItemID, GroupID>, completedMove: LazyReorderMove<ItemID, GroupID>?) -> Self {
        Self(
            itemID: itemID, source: source, event: event, targetedGroupID: nil, targetedGroupIDBeforeChange: targetedGroupID,
            targetAcceptsHeldItem: false, completedMove: completedMove
        )
    }
}
