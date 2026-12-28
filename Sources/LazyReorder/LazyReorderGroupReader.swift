import Observation
import SwiftUI

/// What a ``LazyReorderGroupReader`` is told of the drag. It is read when you ask: a view that reads only one of the
/// values is evaluated when that one changes.
public struct LazyReorderGroupState {
    let status: GroupDragStatus?

    /// The place the pointer means is in this group: a row, the space of the empty group, or its heading while that
    /// takes items. Also in a group that refuses the item.
    public var isTargeted: Bool {
        status?.noteRead(ofAcceptance: false)
        return status?.isGroupTargeted == true
    }

    /// An item is held, and this group takes it. While the pointer is in the group, the answer is for that very place.
    /// While it is not, it is for the end of the group, so `allowsMove:` of the container is asked about a move to
    /// there. It is `true` for the group of the item too, unless `allowsMove` says no. `false` while nothing is held,
    /// for a closed group whose heading takes no drop, and, until its ``LazyReorderForEach`` is built, for a group
    /// whose rows never were, as one far off screen.
    public var acceptsHeldItem: Bool {
        status?.noteRead(ofAcceptance: true)
        return status?.acceptsHeldItemAsGroup == true
    }
}

/// Shows in a view of your own what a drag does with one group: a border around a column that the item is over, and
/// another one where it is refused.
///
/// Put it in the `background` or an `overlay` of the view, inside `lazyReorderContainer`. It reads, it makes no place
/// to drop on. An overlay needs `allowsHitTesting(false)`, or the list under it does not scroll at its edges.
///
/// ```swift
/// ColumnView(column)
///     .background {
///         LazyReorderGroupReader(of: column.id) { group in
///             RoundedRectangle(cornerRadius: 8).fill(group.isTargeted ? Color.blue.opacity(0.15) : .clear)
///         }
///     }
/// ```
///
/// What it shows follows the drag a frame after the line, at most once a frame, and only for the newest place. When the
/// drag ends it is taken back at once, with no animation.
public struct LazyReorderGroupReader<GroupID: Hashable & Sendable, Content: View>: View {
    private let groupID: GroupID
    private let content: (LazyReorderGroupState) -> Content
    @State private var record = GroupReaderRecord()
    @Environment(HeadingRegistry<GroupID>.self) private var registry: HeadingRegistry<GroupID>?
    @Environment(\.groupReader) private var outer

    /// What the drag does with one group of a list.
    /// - Parameters:
    ///   - groupID: the group, an id of the same type as those given to `lazyReorderContainer(for:in:)`.
    ///   - content: what shows it. It is evaluated anew when a value it has read changes. Change the paint in it, not
    ///     the size: rows that move under the pointer change the place the item would land.
    public init(of groupID: GroupID, @ViewBuilder content: @escaping (LazyReorderGroupState) -> Content) {
        self.groupID = groupID
        self.content = content
    }

    /// Your view, told what the drag does. SwiftUI asks for it, an app never does.
    public var body: some View {
        #if DEBUG
        let _ = MissingContainerOfReader.warn(registry == nil)
        #endif
        let status = registry?.status(of: groupID)
        // Not observed by any view, so it is safe to write here.
        let _ = record.outer = outer
        let _ = registry?.built(record, of: groupID)
        // With another identity nothing of an animation is left.
        GroupReaderContent(status: status, content: content)
            .id(record.identity)
            .environment(\.groupReader, record)
            .onAppear { registry?.appeared(record) }
            .onDisappear { record.isGone = true }
    }
}

extension LazyReorderGroupReader where GroupID == LazyReorderSingleGroup {
    /// What the drag does with a list without groups.
    /// - Parameter content: what shows it.
    public init(@ViewBuilder content: @escaping (LazyReorderGroupState) -> Content) {
        self.init(of: LazyReorderSingleGroup(), content: content)
    }
}

/// The only view that reads the values, so only that one is evaluated when they change.
private struct GroupReaderContent<Content: View>: View {
    let status: GroupDragStatus?
    let content: (LazyReorderGroupState) -> Content

    var body: some View { content(LazyReorderGroupState(status: status)) }
}

/// One `LazyReorderGroupReader` that is built.
@Observable final class GroupReaderRecord {
    /// Counts how often its content had to be built anew.
    var identity = 0
    /// Scrolled away. One whose content is empty is never told that it is, and counts as built.
    @ObservationIgnored var isGone = false
    /// A `LazyReorderForEach` is in it: a new identity would build that list anew.
    @ObservationIgnored private(set) var holdsRows = false
    /// The reader this one is in.
    @ObservationIgnored weak var outer: GroupReaderRecord?
    #if DEBUG
    private static var hasWarned = false
    #endif

    /// A `LazyReorderForEach` is in this reader, and so in those around it.
    func noteRows() {
        guard !holdsRows else { return }
        holdsRows = true
        outer?.noteRows()
        #if DEBUG
        guard !Self.hasWarned else { return }
        Self.hasWarned = true
        print("LazyReorder: a LazyReorderForEach is inside a LazyReorderGroupReader. Put the reader in the background or an overlay of the list, so that the list is not evaluated as it is told.")
        #endif
    }
}

extension EnvironmentValues {
    @Entry var groupReader: GroupReaderRecord?
}

#if DEBUG
private enum MissingContainerOfReader {
    private static var hasWarned = false

    static func warn(_ isMissing: Bool) {
        guard isMissing, !hasWarned else { return }
        hasWarned = true
        print("LazyReorder: a LazyReorderGroupReader has no lazyReorderContainer around it with the same type of group ids, so it reads nothing.")
    }
}
#endif
