import CoreGraphics

/// How far a list scrolls after a drop, so that the item that was dropped is seen.
///
/// Beside a row that is cut off at an edge the place can be out of sight, or SwiftUI keeps the item still and the list
/// jumps by many rows. A plain rule: it is told where things stand, in points of the container, and knows no list.
nonisolated enum LandingScroll {
    /// So much of an item, or all of a lower one, is enough: it is seen. As much as an empty group needs to take one.
    static let minimumVisibleHeight: CGFloat = 8

    /// Whether a row that says its list is seen here is one of the list that is seen there.
    static func isSameList(_ one: CGRect?, _ other: CGRect?) -> Bool {
        guard let one, let other else { return one == nil && other == nil }
        return abs(one.minX - other.minX) <= 1 && abs(one.minY - other.minY) <= 1 && abs(one.width - other.width) <= 1 && abs(one.height - other.height) <= 1
    }

    /// Whether the list jumped as the item landed. Three things hold then, and a list that stands misses one of them: the
    /// place was at an edge, the list changed its offset itself, and no row that was seen is where such a list has it.
    /// The first is not asked for when the drop is all that has moved the rows. In mid view no row may then have gone as the
    /// offset did either: such rows were scrolled, by the app as it may be. The second still is, also in mid view: with
    /// the offset as it was, rows that all went elsewhere can have done so for something the app put above them in its
    /// move, such as a bar to undo with. Counts of items do not tell of that, and a scroll would take it out of view.
    /// - Parameters:
    ///   - line: of the place, before the drop: the edge of its row, or where its empty space starts.
    ///   - viewport: where the list is seen, without its margins.
    ///   - rowSpacing: between two rows.
    ///   - offsetChange: how far the offset has changed by itself since right before the release.
    ///   - rowShifts: how far down each of those rows went that is still built.
    ///   - rows: how many were seen. All of them gone is a jump too.
    ///   - removedHeight: the height of the item and a space, before the drop.
    ///   - insertedHeight: the same after it: the app may show the item taller or lower.
    ///   - isDropTheOnlyChange: whether the app changed no more than the drop, and the place is beside a row. Asked only
    ///     in mid view, when no row stands and none went as the offset did.
    static func hasJumped(
        line: CGFloat, viewport: CGRect, rowSpacing: CGFloat, offsetChange: CGFloat, rowShifts: some Sequence<CGFloat>, visibleRowCount rows: Int,
        removedHeight: CGFloat, insertedHeight: CGFloat, isDropTheOnlyChange: @autoclosure () -> Bool = false
    ) -> Bool {
        // In mid list SwiftUI keeps no offset for the item.
        let isAtEdge = line <= viewport.minY + rowSpacing + 0.5 || line >= viewport.maxY - rowSpacing - 0.5
        // Among uneven rows the offset can change by thousands while the rows stand, so the rows have the last word.
        guard abs(offsetChange) > 0.5, rows > 0 else { return false }
        // Nothing, up by what left, down by what came, or both.
        let still = [0, -removedHeight, insertedHeight, insertedHeight - removedHeight]
        func isStill(_ shift: CGFloat) -> Bool { still.contains { abs(shift - $0) <= 1 } }
        return !rowShifts.contains(where: isStill) && (isAtEdge || !rowShifts.contains { isStill($0 + offsetChange) } && isDropTheOnlyChange())
    }

    /// Whether an item comes to its place from above it, in the list it was taken from.
    /// - Parameters:
    ///   - item: which group of the list it is in, and where in that.
    ///   - place: the same of the row beside which it goes. In an empty group only the group counts.
    static func isFromAbove(item: (group: Int, index: Int), place: (group: Int, index: Int)) -> Bool { item < place }

    /// Where the item starts in a list that stands as it did: the rows above its place made room, or those below.
    /// - Parameters:
    ///   - line: as above.
    ///   - height: the item's.
    ///   - isAfter: whether it goes after the row of its place. Not in an empty group.
    ///   - isFromAbove: whether it comes from above the view.
    static func itemTopWithoutJump(line: CGFloat, height: CGFloat, rowSpacing: CGFloat, isAfter: Bool, isFromAbove: Bool) -> CGFloat {
        isFromAbove ? line - height - (isAfter ? 0 : rowSpacing) : line + (isAfter ? rowSpacing : 0)
    }

    /// The list is put where it stood, if it jumped. Out of sight there, it goes on by the least that shows all of the
    /// item, or its start when that is higher than the list.
    /// - Parameters:
    ///   - item: where it stands now.
    ///   - viewport: the part of the container in which the list is seen, without its margins.
    ///   - viewportWithMargins: the same with them: an item in a margin is seen there.
    ///   - expectedTop: where the item would start if the list had not jumped. `nil`: it did not.
    /// - Returns: how far to scroll, below 0 up.
    static func scrollDistance(item: CGRect, viewport: CGRect, viewportWithMargins: CGRect, expectedTop: CGFloat?) -> CGFloat {
        var top = expectedTop ?? item.minY
        if min(top + item.height, viewportWithMargins.maxY) - max(top, viewportWithMargins.minY) < min(item.height, minimumVisibleHeight) {
            top = max(viewport.minY, min(top, viewport.maxY - item.height))
        }
        return item.minY - top
    }
}

/// The least and the most height a row has had. Two numbers: nothing is kept of the rows themselves.
nonisolated struct RowHeights {
    private var least = CGFloat.infinity, most = -CGFloat.infinity

    mutating func add(_ height: CGFloat) { (least, most) = (min(least, height), max(most, height)) }

    /// Whether they differed by more than rounding gives.
    var isUneven: Bool { most - least > 1 }
}
