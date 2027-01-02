import CoreGraphics

/// Where the rows of the first group stand while the list is at its start, and where to drag next.
/// All places are points from the top of the list. For a horizontal list they are counted from its left, and a height
/// is the width of a card.
nonisolated struct DropPlan {
    /// Heights of the rows in their present order. Only the first ones are needed.
    let heights: [CGFloat]
    let heading: CGFloat

    /// The rows a row takes when it has been moved from one place to another.
    func slot(from: Int, to: Int) -> ClosedRange<CGFloat> {
        var order = heights
        let height = order.remove(at: from)
        let top = heading + order[..<to].reduce(0, +)
        return top...(top + height)
    }

    /// Where to let go so that a row goes to a place, when no row makes room: a quarter into the row
    /// that stands there now. That is well inside the half that means this place.
    func releaseY(from: Int, to: Int) -> CGFloat {
        let row = slot(from: to, to: to), quarter = (row.upperBound - row.lowerBound) / 4
        return to < from ? row.lowerBound + quarter : row.upperBound - quarter
    }

    /// The places a row can be dropped at with its whole height inside `area`. Its own place and the
    /// two beside it are left out: too short a way to tell a drop from a drop that did nothing.
    func destinations(from: Int, within area: ClosedRange<CGFloat>) -> [Int] {
        heights.indices.filter { to in
            guard abs(to - from) >= 2 else { return false }
            let slot = slot(from: from, to: to)
            return slot.lowerBound >= area.lowerBound && slot.upperBound <= area.upperBound
        }
    }

    /// The same places in every run: near and far, up and down.
    func destination(drop: Int, from: Int, within area: ClosedRange<CGFloat>) -> Int? {
        let places = destinations(from: from, within: area)
        return places.isEmpty ? nil : places[(drop * 5 + 2) % places.count]
    }

    /// The places where an item of another list can be dropped, with its whole height inside `area`. At least two rows
    /// higher or lower than it stood there: the recorder tells places apart by their height alone.
    func destinationsFromOtherList(_ rowBeforeDrag: ClosedRange<CGFloat>, within area: ClosedRange<CGFloat>) -> [Int] {
        let height = rowBeforeDrag.upperBound - rowBeforeDrag.lowerBound
        return heights.indices.filter { to in
            let top = slot(from: to, to: to).lowerBound
            return top >= area.lowerBound && top + height <= area.upperBound && abs(top - rowBeforeDrag.lowerBound) >= 2 * height
        }
    }

    /// The points of a drag in a straight line, without the first.
    static func path(from: CGPoint, to: CGPoint, step: CGFloat) -> [CGPoint] {
        let count = max(1, Int((hypot(to.x - from.x, to.y - from.y) / step).rounded(.up)))
        return (1...count).map { number in
            let part = CGFloat(number) / CGFloat(count)
            return CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part)
        }
    }
}
