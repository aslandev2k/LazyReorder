import CoreGraphics

/// What an empty group shows, built now, in points of the container.
nonisolated struct SpaceFrame<GroupID: Hashable & Sendable>: Equatable, Sendable {
    let group: GroupID
    let frame: CGRect
    /// The part of the container in which the list can be seen. `nil`: the list does not scroll.
    let visible: CGRect?

    /// The part of the space that can be seen.
    var seen: CGRect { visible.map(frame.intersection) ?? frame }

    /// What can't be seen takes no item: enough of it has to be there to be painted, or all of a lower one.
    var canTakeItem: Bool { !seen.isEmpty && seen.height >= min(frame.height, 8) }
}

/// What the pointer means: a place beside a row, or a group that has no rows.
nonisolated enum DropTarget<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable, Sendable {
    case beside(DropPlace<ItemID, GroupID>)
    /// - Parameter area: what is painted, for there is nothing a line could be beside. Never empty.
    case emptyGroup(GroupID, area: CGRect)

    var group: GroupID {
        switch self {
        case .beside(let place): place.group
        case .emptyGroup(let group, _): group
        }
    }

    var line: CGRect? {
        if case .beside(let place) = self { place.line } else { nil }
    }

    var area: CGRect? {
        if case .emptyGroup(_, let area) = self { area } else { nil }
    }

    /// The nearest row or empty group counts, also over a heading: so its upper half means the group
    /// above, its lower half the group below.
    ///
    /// Only looks at what it is given, that on screen: no work here grows with the list.
    /// - Returns: `nil` when the pointer is not over the part of a list that can be seen.
    static func find(
        at pointer: CGPoint, in container: CGRect?, rows: some Collection<RowFrame<ItemID, GroupID>>, spaces: some Collection<SpaceFrame<GroupID>>
    ) -> Self? {
        guard container?.contains(pointer) ?? true else { return nil }
        // As near to two, the lower one counts: which it is never depends on the order they come in.
        func isNearer(_ one: CGRect, _ other: CGRect) -> Bool {
            func distance(_ frame: CGRect) -> CGFloat { max(frame.minY - pointer.y, pointer.y - frame.maxY, 0) }
            return (distance(one), -one.minY) < (distance(other), -other.minY)
        }
        let list = rows.filter { $0.visible?.contains(pointer) ?? true }
        let row = list.min { isNearer($0.frame, $1.frame) }
        let space = spaces.filter { $0.canTakeItem && $0.visible?.contains(pointer) ?? true }.min { isNearer($0.frame, $1.frame) }
        // At the same place the row counts: the space of a group that just got an item may still be known.
        if let space, row.map({ isNearer(space.frame, $0.frame) }) ?? true { return .emptyGroup(space.group, area: space.seen) }
        return row.map { .beside(DropPlace(beside: $0, at: pointer, in: list)) }
    }
}
