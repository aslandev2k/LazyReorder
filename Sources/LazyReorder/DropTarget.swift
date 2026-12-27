import CoreGraphics

/// What an empty group shows, built now, in points of the container.
nonisolated struct SpaceFrame<GroupID: Hashable & Sendable>: Equatable, Sendable {
    let group: GroupID
    let frame: CGRect
    /// The part of the container in which the list can be seen. `nil`: the list does not scroll.
    let visible: CGRect?
    /// The size of everything the list holds. `nil`: not known.
    var content: CGSize?
    /// The heights it had until now that the size of the list may still be from: it follows later in the same turn.
    var old: ClosedRange<CGFloat>?

    /// The same place, told after another one that the list may not have followed yet.
    func following(_ last: Self?) -> Self {
        guard let last, last.old != nil || last.frame.height != frame.height else { return self }
        var space = self
        space.old = min(last.old?.lowerBound ?? .infinity, last.frame.height)...max(last.old?.upperBound ?? 0, last.frame.height)
        return space
    }

    func holding(_ content: CGSize?) -> Self {
        var space = self
        space.content = content
        return space
    }

    /// The part of the space that can be seen.
    var seen: CGRect { visible.map(frame.intersection) ?? frame }

    /// What can't be seen takes no item: enough of it has to be there to be painted, or all of a lower one.
    /// - Parameter seen: what is seen of it.
    func canTakeItem(seen: CGRect) -> Bool { !seen.isEmpty && seen.height >= min(frame.height, 8) }

    /// Whether the list holds nothing but this, with no heading and no padding, and does not scroll.
    var isWholeList: Bool {
        guard let visible, let content else { return false }
        // Where it starts too: a heading that has just come is not in the size yet.
        let least = min(old?.lowerBound ?? .infinity, frame.height), most = max(old?.upperBound ?? 0, frame.height)
        return abs(frame.minY - visible.minY) < 1 && content.height > least - 1 && content.height < most + 1
            && content.height < visible.height + 1 && content.width < visible.width + 1
    }
}

/// What the pointer means: a place beside a row, a group that has no rows, or the heading of a group.
nonisolated enum DropTarget<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable, Sendable {
    case beside(DropPlace<ItemID, GroupID>)
    /// - Parameter area: what is painted, for there is nothing a line could be beside. Never empty.
    case emptyGroup(GroupID, area: CGRect)
    /// A group that shows no rows takes an item by its heading.
    /// - Parameter area: what is seen of the heading.
    case heading(GroupID, area: CGRect)

    var group: GroupID {
        switch self {
        case .beside(let place): place.group
        case .emptyGroup(let group, _), .heading(let group, _): group
        }
    }

    var line: CGRect? {
        if case .beside(let place) = self { place.line } else { nil }
    }

    var area: CGRect? {
        switch self {
        case .beside: nil
        case .emptyGroup(_, let area), .heading(_, let area): area
        }
    }

    /// The nearest row or empty group counts, also over a heading: so its upper half means the group
    /// above, its lower half the group below.
    ///
    /// Each list has its own part of the container, so only the one under the pointer counts. One that holds
    /// nothing but an empty group is painted as far as it is seen, with its margins.
    ///
    /// Over a heading that lies over rows the pointer means what is seen right below it, see ``HeadingCover``. Not so
    /// over one that takes items: all of it means its group. Such a heading also counts as a row does, where it is the
    /// nearest.
    ///
    /// Only looks at what it is given, that on screen: no work here grows with the list.
    /// - Parameters:
    ///   - list: where the list under the pointer is seen with its margins, if that is known.
    ///   - headings: those of all lists.
    ///   - taking: those of them that take items, each with its group.
    /// - Returns: `nil` when the pointer is not over the part of a list that can be seen.
    static func find(
        at pointer: CGPoint, in container: CGRect?, list whole: CGRect? = nil, rows: some Collection<RowFrame<ItemID, GroupID>>, spaces: some Collection<SpaceFrame<GroupID>>,
        headings: [HeadingFrame] = [], taking: [(group: GroupID, heading: HeadingFrame)] = []
    ) -> Self? {
        guard container?.contains(pointer) ?? true else { return nil }
        if let on = taking.first(where: { $0.heading.seen.contains(pointer) }) { return .heading(on.group, area: on.heading.seen) }
        // What no heading lies over, of the list under the pointer: the smallest that holds it, where a list is in another.
        let under = headings.compactMap(\.visible).filter { $0.contains(pointer) }.min { $0.width * $0.height < $1.width * $1.height }
        let open = under.map { HeadingCover.cut($0, of: $0, under: headings) }
        var pointer = pointer
        if let open { pointer.y = max(pointer.y, open.minY) }
        func seen(_ space: SpaceFrame<GroupID>) -> CGRect { open.map(space.seen.intersection) ?? space.seen }
        // As near to two, the lower one counts: which it is never depends on the order they come in.
        func isNearer(_ one: CGRect, _ other: CGRect) -> Bool {
            func distance(_ frame: CGRect) -> CGFloat { max(frame.minY - pointer.y, pointer.y - frame.maxY, 0) }
            return (distance(one), -one.minY) < (distance(other), -other.minY)
        }
        let list = rows.filter { $0.visible?.contains(pointer) ?? true }
        let row = list.min { isNearer($0.frame, $1.frame) }
        let empty = spaces.filter { $0.visible?.contains(pointer) ?? true && $0.canTakeItem(seen: seen($0)) }
        let space = empty.min { isNearer($0.frame, $1.frame) }
        if let space, let visible = space.visible, list.isEmpty, empty.count == 1, space.isWholeList {
            let area = whole ?? visible
            return .emptyGroup(space.group, area: container.map(area.intersection) ?? area)
        }
        let near = taking.filter { $0.heading.visible?.contains(pointer) ?? true && $0.heading.seen.height >= min($0.heading.frame.height, 8) }
        if let near = near.min(by: { isNearer($0.heading.frame, $1.heading.frame) }),
           row.map({ isNearer(near.heading.frame, $0.frame) }) ?? true, space.map({ isNearer(near.heading.frame, $0.frame) }) ?? true {
            return .heading(near.group, area: near.heading.seen)
        }
        // At the same place the row counts: the space of a group that just got an item may still be known.
        if let space, row.map({ isNearer(space.frame, $0.frame) }) ?? true { return .emptyGroup(space.group, area: seen(space)) }
        return row.map { .beside(DropPlace(beside: $0, at: pointer, in: list, below: open?.minY)) }
    }
}
