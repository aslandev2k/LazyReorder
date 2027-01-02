import SwiftUI

/// The way a list goes. Every rule of the library knows one way, downward: a list that goes another way is turned into
/// that one, its *list space*, as it is told of, and what is drawn is turned back. In list space the start of a list is
/// its upper edge, and a width is a height. The lists of one container may go different ways, each with a list space of
/// its own: a place that is kept says which one it is in, see ``ListArea``.
///
/// What is kept of rows, empty groups and headings is in list space, and so is nearly all that `EdgeScroller` gives. What
/// SwiftUI and AppKit tell and what is drawn is not: `toListSpace` and `fromListSpace` stand at each such border.
/// Both are in points of the container. Downward, both give back what they get.
nonisolated enum ListDirection: Equatable, Sendable, CaseIterable {
    case downward
    /// From left to right: x and y change places.
    case rightward
    /// From right to left: turned so that the list goes on toward greater values, also below 0.
    case leftward

    /// - Parameter layoutDirection: of the text around the container. A vertical list goes downward either way.
    init(_ listAxis: Axis, in layoutDirection: LayoutDirection = .leftToRight) {
        self = listAxis == .vertical ? .downward : layoutDirection == .rightToLeft ? .leftward : .rightward
    }

    func toListSpace(_ point: CGPoint) -> CGPoint {
        switch self {
        case .downward: point
        case .rightward: CGPoint(x: point.y, y: point.x)
        case .leftward: CGPoint(x: point.y, y: -point.x)
        }
    }

    func fromListSpace(_ point: CGPoint) -> CGPoint {
        switch self {
        case .downward: point
        case .rightward: CGPoint(x: point.y, y: point.x)
        case .leftward: CGPoint(x: -point.y, y: point.x)
        }
    }

    /// A size has no sign, so it is turned the same way there and back.
    func toListSpace(_ size: CGSize) -> CGSize { self == .downward ? size : CGSize(width: size.height, height: size.width) }

    func toListSpace(_ area: CGRect) -> CGRect {
        switch self {
        case .downward: area
        case .rightward: CGRect(x: area.minY, y: area.minX, width: area.height, height: area.width)
        case .leftward: CGRect(x: area.minY, y: -area.maxX, width: area.height, height: area.width)
        }
    }

    func fromListSpace(_ area: CGRect) -> CGRect {
        switch self {
        case .downward: area
        case .rightward: CGRect(x: area.minY, y: area.minX, width: area.height, height: area.width)
        case .leftward: CGRect(x: -area.maxY, y: area.minX, width: area.height, height: area.width)
        }
    }

    /// A place as it is told is turned into the list space of this way, which it is said to be of from then on.
    func toListSpace<ItemID, GroupID>(_ row: RowFrame<ItemID, GroupID>) -> RowFrame<ItemID, GroupID> {
        RowFrame(id: row.id, group: row.group, frame: toListSpace(row.frame), list: ListArea(viewport: row.viewport.map { toListSpace($0) }, listDirection: self))
    }

    /// Without what is known of its list, which is set in list space.
    func toListSpace<GroupID>(_ emptyGroup: EmptyGroupFrame<GroupID>) -> EmptyGroupFrame<GroupID> {
        EmptyGroupFrame(group: emptyGroup.group, frame: toListSpace(emptyGroup.frame), list: ListArea(viewport: emptyGroup.viewport.map { toListSpace($0) }, listDirection: self))
    }

    func toListSpace(_ heading: HeadingFrame) -> HeadingFrame {
        HeadingFrame(frame: toListSpace(heading.frame), list: ListArea(viewport: heading.viewport.map { toListSpace($0) }, listDirection: self))
    }
}

/// One list, as a place that is told says which it is of: where it is seen, and the way it goes.
///
/// Lists of one container may go different ways, and what is in the list space of one can't be compared with what is in
/// that of another: two lists that are each other's mirror at the diagonal are seen in the same rectangle, each in its own.
nonisolated struct ListArea: Equatable, Sendable {
    /// In the list space of `listDirection`. `nil`: the list does not scroll.
    var viewport: CGRect?
    var listDirection = ListDirection.downward

    /// The same list, also when it was told to be seen a little elsewhere.
    func isSameList(as other: ListArea) -> Bool {
        listDirection == other.listDirection && LandingScroll.isSameList(viewport, other.viewport)
    }

    /// The same in the list space of another way.
    func turned(to newDirection: ListDirection) -> ListArea {
        ListArea(viewport: viewport.map { newDirection.toListSpace(listDirection.fromListSpace($0)) }, listDirection: newDirection)
    }
}

extension EnvironmentValues {
    /// The way the list of the view goes.
    @Entry var reorderListDirection = ListDirection.downward
}

extension View {
    /// Says which way the items of one list go, where the lists of a container go different ways: a tray of cards from
    /// left to right over a list of rows.
    ///
    /// Put it on the `ScrollView` of that list, never on one group of it, inside the container. The `listAxis:` of
    /// `lazyReorderContainer` counts for every list that says nothing of its own. Outside of a container this does
    /// nothing.
    ///
    /// ```swift
    /// VStack {
    ///     ScrollView(.horizontal) {
    ///         LazyHStack { LazyReorderForEach(tray.items, in: tray.id) { item in Card(item: item) } }
    ///     }
    ///     .lazyReorderListAxis(.horizontal)
    ///     ScrollView {
    ///         LazyVStack { LazyReorderForEach(list.items, in: list.id) { item in Row(item: item) } }
    ///     }
    /// }
    /// .lazyReorderContainer(for: Item.self, in: [tray.id, list.id]) { move in move.apply(to: &groups, items: \.items) }
    /// ```
    ///
    /// All that a drag does over a list goes by its axis: the line, its halves, the scrolling at its edges, the groups and
    /// where the item lands. Where text runs from right to left, as it is said where this stands, a horizontal list goes
    /// that way too. A list whose axis changes while an item is held lets go of it, with no move.
    /// - Parameter listAxis: the way the items of this list go, as for `lazyReorderContainer`.
    public func lazyReorderListAxis(_ listAxis: Axis) -> some View { modifier(ListAxisOfOneList(listAxis: listAxis)) }
}

/// A view of its own: the direction of the text is read where the modifier stands.
private struct ListAxisOfOneList: ViewModifier {
    let listAxis: Axis
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View { content.environment(\.reorderListDirection, ListDirection(listAxis, in: layoutDirection)) }
}
