import SwiftUI

/// When a group that the held item has opened closes again, see
/// `lazyReorderHeadingBehavior(opensGroupAfter:closesGroup:acceptsDrop:)`.
///
/// Whatever it is set to, at the end of a drag every group is as your app says.
nonisolated public enum LazyReorderGroupClosing: Hashable, Sendable {
    /// At the end of the drag, dropped or cancelled.
    case whenDragEnds
    /// As soon as the pointer leaves the group. This can move rows under the pointer.
    case whenPointerLeaves
    /// So long after the pointer has left the group. Back before that, the group stays open. This can move rows under
    /// the pointer.
    case afterPointerLeaves(Duration)
}

/// What a ``LazyReorderHeading`` is told of the drag.
nonisolated public struct LazyReorderHeadingState: Hashable, Sendable {
    /// The group is open because the item was held on its heading: its arrow can point as for a group that is open. The
    /// library shows the rows, your app need not do anything.
    public let isOpenedByDrag: Bool
    /// The item is over the heading of this group, which is closed or empty. A drop there goes into the group, except
    /// with `acceptsDrop: false`, or when the item is in this group already: then it moves nothing. `false` over a group
    /// that refuses the item with its `acceptsDrop`, or with the `allowsMove:` of the container.
    public let isTargeted: Bool
}

/// What the headings in a view do with a held item.
nonisolated struct HeadingSettings: Equatable, Sendable {
    var opensGroupAfter: Duration? = .seconds(1)
    var closesGroup = LazyReorderGroupClosing.whenDragEnds
    var acceptsDrop = true
}

extension EnvironmentValues {
    @Entry var headingSettings = HeadingSettings()
}

extension View {
    /// What the ``LazyReorderHeading`` of a closed or empty group does with a held item. Only groups whose
    /// ``LazyReorderForEach`` is given `isOpen:` take an item by their heading.
    ///
    /// Put it around the headings: before or after `lazyReorderContainer`.
    /// - Parameters:
    ///   - opensGroupAfter: how long the item is held on the heading until the group opens for the time of the drag. `nil`:
    ///     it never opens.
    ///   - closesGroup: when a group that was opened closes again.
    ///   - acceptsDrop: whether a drop on the heading puts the item into the group. `false`: such a drop moves nothing,
    ///     and the rows beside the heading don't take the item instead. The heading is still told of the item over it.
    public func lazyReorderHeadingBehavior(opensGroupAfter: Duration? = .seconds(1), closesGroup: LazyReorderGroupClosing = .whenDragEnds, acceptsDrop: Bool = true) -> some View {
        environment(\.headingSettings, HeadingSettings(opensGroupAfter: opensGroupAfter, closesGroup: closesGroup, acceptsDrop: acceptsDrop))
    }
}
