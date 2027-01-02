import CoreGraphics

/// A row that is built now, in points of the container, in the list space of its list.
nonisolated struct RowFrame<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: Equatable, Sendable {
    let id: ItemID
    let group: GroupID
    let frame: CGRect
    /// The list of the row. `frame` is in its list space.
    let list: ListArea

    /// The part of the container in which the row's list can be seen. `nil`: the list does not scroll.
    var viewport: CGRect? { list.viewport }

    /// Of a list that runs downward, or as it is told, before it is turned into the list space of its list.
    init(id: ItemID, group: GroupID, frame: CGRect, viewport: CGRect?) {
        self.init(id: id, group: group, frame: frame, list: ListArea(viewport: viewport))
    }

    init(id: ItemID, group: GroupID, frame: CGRect, list: ListArea) {
        self.id = id
        self.group = group
        self.frame = frame
        self.list = list
    }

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
    /// From where to where the list is seen, for a line that is drawn thicker. `nil`: the list does not scroll, or
    /// nothing of it is seen there.
    let visibleYRange: ClosedRange<CGFloat>?

    static var lineHeight: CGFloat { 2 }

    /// The line as it is drawn with the app's thickness: around the same middle, and moved in so that all of it is seen.
    static func drawnLine(_ line: CGRect, thickness: CGFloat, keptWithin visibleYRange: ClosedRange<CGFloat>?) -> CGRect {
        let y = visibleYRange.map { middle(line.midY, ofLine: thickness, keptWithin: $0) } ?? line.midY
        return CGRect(x: line.minX, y: y - thickness / 2, width: line.width, height: thickness)
    }

    /// The upper half of a row is before it, the lower half after it. In a gap, or over something that
    /// is no row, it is given the nearest one: see ``DropTarget``.
    /// - Parameters:
    ///   - list: the rows on screen of the list the row is in.
    ///   - top: the list is seen from here on only: a heading lies over what is above.
    init(beside row: RowFrame<ItemID, GroupID>, at pointer: CGPoint, in list: [RowFrame<ItemID, GroupID>], below top: CGFloat? = nil) {
        let isAfter = pointer.y >= row.frame.midY
        // Never under a heading.
        let visibleYRange = row.viewport.flatMap { viewport in
            let upper = max(viewport.minY, top ?? viewport.minY)
            return viewport.maxY > upper ? upper...viewport.maxY : nil
        }
        self.init(rowID: row.id, group: row.group, isAfter: isAfter, line: Self.line(isAfter: isAfter, of: row, in: list, keptWithin: visibleYRange), visibleYRange: visibleYRange)
    }

    init(rowID: ItemID, group: GroupID, isAfter: Bool, line: CGRect, visibleYRange: ClosedRange<CGFloat>? = nil) {
        self.rowID = rowID
        self.group = group
        self.isAfter = isAfter
        self.line = line
        self.visibleYRange = visibleYRange
    }

    /// In the middle of the gap between two rows of a group, so that "after this one" and "before the
    /// next one" are the same line.
    private static func line(isAfter: Bool, of row: RowFrame<ItemID, GroupID>, in list: [RowFrame<ItemID, GroupID>], keptWithin visibleYRange: ClosedRange<CGFloat>?) -> CGRect {
        let others = list.lazy.filter { $0.group == row.group && $0.id != row.id }.map(\.frame)
        var y: CGFloat
        if isAfter {
            let next = others.map(\.minY).filter { $0 >= row.frame.maxY - 0.5 }.min()
            y = ((next ?? row.frame.maxY) + row.frame.maxY) / 2
        } else {
            let last = others.map(\.maxY).filter { $0 <= row.frame.minY + 0.5 }.max()
            y = ((last ?? row.frame.minY) + row.frame.minY) / 2
        }
        // The whole line can be seen, also at the very start and end of the visible part.
        if let visibleYRange { y = middle(y, ofLine: lineHeight, keptWithin: visibleYRange) }
        // As wide as the row, as far as that is seen.
        let left = max(row.frame.minX, row.viewport?.minX ?? -.infinity), right = min(row.frame.maxX, row.viewport?.maxX ?? .infinity)
        return CGRect(x: left, y: y - lineHeight / 2, width: max(0, right - left), height: lineHeight)
    }

    /// A line that is higher than what is seen stays where it is.
    private static func middle(_ y: CGFloat, ofLine height: CGFloat, keptWithin visible: ClosedRange<CGFloat>) -> CGFloat {
        visible.upperBound - visible.lowerBound > height ? min(max(y, visible.lowerBound + height / 2), visible.upperBound - height / 2) : y
    }

    /// Where an item is put among the items of this group as they are, the held one still in its place.
    /// - Parameter rowIndex: where the row of this place is in the group.
    func insertionOffset(besideRowAt rowIndex: Int) -> Int { isAfter ? rowIndex + 1 : rowIndex }
}
