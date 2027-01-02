import SwiftUI

/// The way a list goes. Every rule of the library knows one way, downward: a list that goes another way is turned into
/// that one, its *list space*, as it is told of, and what is drawn is turned back. In list space the start of a list is
/// its upper edge, and a width is a height.
///
/// What is kept of rows, empty groups and headings is in list space, and so is what `EdgeScroller` takes and gives. What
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

    func toListSpace<ItemID, GroupID>(_ row: RowFrame<ItemID, GroupID>) -> RowFrame<ItemID, GroupID> {
        RowFrame(id: row.id, group: row.group, frame: toListSpace(row.frame), viewport: row.viewport.map { toListSpace($0) })
    }

    /// Without what is known of its list, which is set in list space.
    func toListSpace<GroupID>(_ emptyGroup: EmptyGroupFrame<GroupID>) -> EmptyGroupFrame<GroupID> {
        EmptyGroupFrame(group: emptyGroup.group, frame: toListSpace(emptyGroup.frame), viewport: emptyGroup.viewport.map { toListSpace($0) })
    }

    func toListSpace(_ heading: HeadingFrame) -> HeadingFrame {
        HeadingFrame(frame: toListSpace(heading.frame), viewport: heading.viewport.map { toListSpace($0) })
    }
}

extension EnvironmentValues {
    /// The way the lists of the container a view is in go.
    @Entry var reorderListDirection = ListDirection.downward
}
