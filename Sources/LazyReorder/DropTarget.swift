import CoreGraphics

/// What an empty group shows, built now, in points of the container.
nonisolated struct EmptyGroupFrame<GroupID: Hashable & Sendable>: Equatable, Sendable {
    let group: GroupID
    let frame: CGRect
    /// The list of the space. `frame` is in its list space.
    let list: ListArea
    /// The size of everything the list holds. `nil`: not known.
    var listContentSize: CGSize?
    /// The heights it had until now that the size of the list may still be from: it follows later in the same turn.
    var previousHeights: ClosedRange<CGFloat>?

    /// The part of the container in which the list can be seen. `nil`: the list does not scroll.
    var viewport: CGRect? { list.viewport }

    /// Of a list that runs downward, or as it is told, before it is turned into the list space of its list.
    init(group: GroupID, frame: CGRect, viewport: CGRect?, listContentSize: CGSize? = nil) {
        self.init(group: group, frame: frame, list: ListArea(viewport: viewport), listContentSize: listContentSize)
    }

    init(group: GroupID, frame: CGRect, list: ListArea, listContentSize: CGSize? = nil, previousHeights: ClosedRange<CGFloat>? = nil) {
        self.group = group
        self.frame = frame
        self.list = list
        self.listContentSize = listContentSize
        self.previousHeights = previousHeights
    }

    /// The same place, told after another one that the list may not have followed yet.
    func following(_ last: Self?) -> Self {
        guard let last, last.previousHeights != nil || last.frame.height != frame.height else { return self }
        var emptyGroup = self
        emptyGroup.previousHeights = min(last.previousHeights?.lowerBound ?? .infinity, last.frame.height)...max(last.previousHeights?.upperBound ?? 0, last.frame.height)
        return emptyGroup
    }

    func withListContentSize(_ content: CGSize?) -> Self {
        var emptyGroup = self
        emptyGroup.listContentSize = content
        return emptyGroup
    }

    /// The part of the space that can be seen.
    var visiblePart: CGRect { viewport.map(frame.intersection) ?? frame }

    /// What can't be seen takes no item: enough of it has to be there to be painted, or all of a lower one.
    /// - Parameter visiblePart: what is seen of it.
    func canAcceptDrop(visiblePart: CGRect) -> Bool { !visiblePart.isEmpty && visiblePart.height >= min(frame.height, 8) }

    /// Whether the list holds nothing but this, with no heading and no padding, and does not scroll.
    var isWholeList: Bool {
        guard let viewport, let listContentSize else { return false }
        // Where it starts too: a heading that has just come is not in the size yet.
        let least = min(previousHeights?.lowerBound ?? .infinity, frame.height), most = max(previousHeights?.upperBound ?? 0, frame.height)
        return abs(frame.minY - viewport.minY) < 1 && listContentSize.height > least - 1 && listContentSize.height < most + 1
            && listContentSize.height < viewport.height + 1 && listContentSize.width < viewport.width + 1
    }
}

/// What an answer of the app is kept for: while the pointer means this, the app is not asked again.
nonisolated enum AskedPlace<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable, Sendable {
    case beside(ItemID, isAfter: Bool)
    case emptyGroup(GroupID)
    case heading(GroupID)
    /// All of a group, where only its `acceptsDrop` is asked: that has one answer for every place in it.
    case group(GroupID)
}

/// What the pointer means: a place beside a row, a group that has no rows, or the heading of a group.
nonisolated enum DropTarget<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable, Sendable {
    case beside(DropPlace<ItemID, GroupID>)
    /// - Parameter highlight: what is painted, for there is nothing a line could be beside. Never empty.
    case emptyGroup(GroupID, highlight: CGRect)
    /// A group that shows no rows takes an item by its heading.
    /// - Parameter highlight: what is seen of the heading.
    case heading(GroupID, highlight: CGRect)

    var askedPlace: AskedPlace<ItemID, GroupID> {
        switch self {
        case .beside(let place): .beside(place.rowID, isAfter: place.isAfter)
        case .emptyGroup(let group, _): .emptyGroup(group)
        case .heading(let group, _): .heading(group)
        }
    }

    var group: GroupID {
        switch self {
        case .beside(let place): place.group
        case .emptyGroup(let group, _), .heading(let group, _): group
        }
    }

    var line: CGRect? {
        if case .beside(let place) = self { place.line } else { nil }
    }

    var highlight: CGRect? {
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
    ///   - viewportWithMargins: where the list under the pointer is seen with its margins, if that is known.
    ///   - headings: those of all lists.
    ///   - acceptingHeadings: those of them that take items, each with its group.
    /// - Returns: `nil` when the pointer is not over the part of a list that can be seen.
    static func find(
        at pointer: CGPoint, in container: CGRect?, viewportWithMargins whole: CGRect? = nil,
        rows: some Collection<RowFrame<ItemID, GroupID>>, emptyGroups: some Collection<EmptyGroupFrame<GroupID>>,
        headings: [HeadingFrame] = [], acceptingHeadings: [(group: GroupID, heading: HeadingFrame)] = []
    ) -> Self? {
        guard container?.contains(pointer) ?? true else { return nil }
        if let on = acceptingHeadings.first(where: { $0.heading.visiblePart.contains(pointer) }) { return .heading(on.group, highlight: on.heading.visiblePart) }
        // What no heading lies over, of the list under the pointer: the smallest that holds it, where a list is in another.
        let under = headings.compactMap(\.viewport).filter { $0.contains(pointer) }.min { $0.width * $0.height < $1.width * $1.height }
        let open = under.map { HeadingCover.areaBelowHeadings($0, of: $0, under: headings) }
        var pointer = pointer
        if let open { pointer.y = max(pointer.y, open.minY) }
        func seen(_ emptyGroup: EmptyGroupFrame<GroupID>) -> CGRect { open.map(emptyGroup.visiblePart.intersection) ?? emptyGroup.visiblePart }
        // As near to two, the lower one counts: which it is never depends on the order they come in.
        func isNearer(_ one: CGRect, _ other: CGRect) -> Bool {
            func distance(_ frame: CGRect) -> CGFloat { max(frame.minY - pointer.y, pointer.y - frame.maxY, 0) }
            return (distance(one), -one.minY) < (distance(other), -other.minY)
        }
        let list = rows.filter { $0.viewport?.contains(pointer) ?? true }
        let row = list.min { isNearer($0.frame, $1.frame) }
        let empty = emptyGroups.filter { $0.viewport?.contains(pointer) ?? true && $0.canAcceptDrop(visiblePart: seen($0)) }
        let emptyGroup = empty.min { isNearer($0.frame, $1.frame) }
        if let emptyGroup, let viewport = emptyGroup.viewport, list.isEmpty, empty.count == 1, emptyGroup.isWholeList {
            let area = whole ?? viewport
            return .emptyGroup(emptyGroup.group, highlight: container.map(area.intersection) ?? area)
        }
        let near = acceptingHeadings.filter { $0.heading.viewport?.contains(pointer) ?? true && $0.heading.visiblePart.height >= min($0.heading.frame.height, 8) }
        if let near = near.min(by: { isNearer($0.heading.frame, $1.heading.frame) }),
           row.map({ isNearer(near.heading.frame, $0.frame) }) ?? true, emptyGroup.map({ isNearer(near.heading.frame, $0.frame) }) ?? true {
            return .heading(near.group, highlight: near.heading.visiblePart)
        }
        // At the same place the row counts: the space of a group that just got an item may still be known.
        if let emptyGroup, row.map({ isNearer(emptyGroup.frame, $0.frame) }) ?? true { return .emptyGroup(emptyGroup.group, highlight: seen(emptyGroup)) }
        return row.map { .beside(DropPlace(beside: $0, at: pointer, in: list, below: open?.minY)) }
    }
}
