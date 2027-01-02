import CoreGraphics

/// Where a heading that is built now stands, in points of the container.
nonisolated struct HeadingFrame: Equatable, Sendable {
    let frame: CGRect
    /// The list of the heading. `frame` is in its list space.
    let list: ListArea

    /// The part of the container in which its list can be seen. `nil`: the list does not scroll.
    var viewport: CGRect? { list.viewport }

    /// Of a list that runs downward, or as it is told, before it is turned into the list space of its list.
    init(frame: CGRect, viewport: CGRect?) {
        self.init(frame: frame, list: ListArea(viewport: viewport))
    }

    init(frame: CGRect, list: ListArea) {
        self.frame = frame
        self.list = list
    }

    /// The part of the heading that can be seen.
    var visiblePart: CGRect { viewport.map(frame.intersection) ?? frame }
}

/// What the headings of a list lie over. Nothing says that one stays in view, so it is told by where it stands: one that
/// starts at the upper edge of what is seen of its list, or above it, lies over the rows down to its own lower edge.
/// While the next one pushes it out, the lowest such edge counts.
///
/// A plain rule: it is told where things stand and knows no list. Where the list is seen says which one is meant, and
/// that is never changed for a heading: a row and a heading are in one list when they say the same. It is given the
/// headings of one list direction only: in another list space the same rectangle is another place.
nonisolated enum HeadingCover {
    /// Whether a heading stands where one that stays in view does: at the upper edge of what is seen of its list, or above it.
    static func isAtUpperEdge(_ heading: CGRect, of viewport: CGRect) -> Bool { heading.minY <= viewport.minY + 1 }

    /// An area of a list without what such headings lie over, and without what is above that: a margin at the top. As
    /// much of the list is left as an item needs to be seen.
    /// - Parameters:
    ///   - area: of the list, with its margins or without.
    ///   - viewport: where the list is seen, without them.
    ///   - headings: those of all lists.
    /// - Returns: the area as it was when no heading lies over the list.
    static func areaBelowHeadings(_ area: CGRect, of viewport: CGRect, under headings: [HeadingFrame]) -> CGRect {
        var edge = viewport.minY
        for heading in headings where isAtUpperEdge(heading.frame, of: viewport) && LandingScroll.isSameList(heading.viewport, viewport) {
            edge = max(edge, heading.frame.maxY)
        }
        edge = min(edge, viewport.maxY - LandingScroll.minimumVisibleHeight)
        guard edge > viewport.minY else { return area }
        let top = min(max(area.minY, edge), area.maxY)
        return CGRect(x: area.minX, y: top, width: area.width, height: area.maxY - top)
    }

    /// The part of an area of a list around one height of it that no heading of that list lies over, wherever it stands:
    /// one that is pushed out is still seen in a margin, above the rows of another.
    /// - Parameter y: a height of the area that is on no heading.
    static func areaBetweenHeadings(_ area: CGRect, around y: CGFloat, of viewport: CGRect, without headings: [HeadingFrame]) -> CGRect {
        var top = area.minY, bottom = area.maxY
        for heading in headings where LandingScroll.isSameList(heading.viewport, viewport) {
            if heading.frame.maxY <= y { top = max(top, heading.frame.maxY) }
            if heading.frame.minY > y { bottom = min(bottom, heading.frame.minY) }
        }
        return CGRect(x: area.minX, y: top, width: area.width, height: bottom - top)
    }
}
