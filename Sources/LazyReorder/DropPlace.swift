import CoreGraphics

/// A row that is built now, in points of the container.
nonisolated struct RowFrame<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable, Sendable {
    let id: ItemID
    let group: GroupID
    let frame: CGRect
    /// The part of the container in which the row's list can be seen. `nil`: the list does not scroll.
    let viewport: CGRect?

    /// The part of the row that can be seen.
    var visiblePart: CGRect { viewport.map(frame.intersection) ?? frame }

    func isUnder(_ point: CGPoint) -> Bool { visiblePart.contains(point) }
}

/// Where an item would land: right before or right after a row that is on screen.
///
/// It depends on the pointer and the rows alone, never on the size of the held item.
nonisolated struct DropPlace<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable, Sendable {
    let rowID: ItemID
    let group: GroupID
    let isAfter: Bool
    /// Where the line is drawn.
    let line: CGRect

    static var lineHeight: CGFloat { 2 }

    /// The upper half of a row is before it, the lower half after it. In a gap, or over something that
    /// is no row, it is given the nearest one: see ``DropTarget``.
    /// - Parameters:
    ///   - list: the rows on screen of the list the row is in.
    ///   - top: the list is seen from here on only: a heading lies over what is above.
    init(beside row: RowFrame<ItemID, GroupID>, at pointer: CGPoint, in list: [RowFrame<ItemID, GroupID>], below top: CGFloat? = nil) {
        let isAfter = pointer.y >= row.frame.midY
        self.init(rowID: row.id, group: row.group, isAfter: isAfter, line: Self.line(isAfter: isAfter, of: row, in: list, below: top))
    }

    init(rowID: ItemID, group: GroupID, isAfter: Bool, line: CGRect) {
        self.rowID = rowID
        self.group = group
        self.isAfter = isAfter
        self.line = line
    }

    /// In the middle of the gap between two rows of a group, so that "after this one" and "before the
    /// next one" are the same line.
    private static func line(isAfter: Bool, of row: RowFrame<ItemID, GroupID>, in list: [RowFrame<ItemID, GroupID>], below top: CGFloat?) -> CGRect {
        let others = list.lazy.filter { $0.group == row.group && $0.id != row.id }.map(\.frame)
        var y: CGFloat
        if isAfter {
            let next = others.map(\.minY).filter { $0 >= row.frame.maxY - 0.5 }.min()
            y = ((next ?? row.frame.maxY) + row.frame.maxY) / 2
        } else {
            let last = others.map(\.maxY).filter { $0 <= row.frame.minY + 0.5 }.max()
            y = ((last ?? row.frame.minY) + row.frame.minY) / 2
        }
        // The whole line can be seen, also at the very start and end of the visible part, and never under a heading.
        if let viewport = row.viewport {
            let upper = max(viewport.minY, top ?? viewport.minY)
            if viewport.maxY - upper > lineHeight { y = min(max(y, upper + lineHeight / 2), viewport.maxY - lineHeight / 2) }
        }
        // As wide as the row, as far as that is seen.
        let left = max(row.frame.minX, row.viewport?.minX ?? -.infinity), right = min(row.frame.maxX, row.viewport?.maxX ?? .infinity)
        return CGRect(x: left, y: y - lineHeight / 2, width: max(0, right - left), height: lineHeight)
    }

    /// Where an item is put among the items of this group as they are, the held one still in its place.
    /// - Parameter rowIndex: where the row of this place is in the group.
    func insertionOffset(besideRowAt rowIndex: Int) -> Int { isAfter ? rowIndex + 1 : rowIndex }
}
