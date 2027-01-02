import Observation
import SwiftUI

/// Your own heading in a list that can be dragged in, so that it gives no item away that lies under it.
///
/// SwiftUI tells nobody where a heading is. Wrap each one in this, above all one that stays in view
/// (`pinnedViews: .sectionHeaders`):
///
/// ```swift
/// ScrollView {
///     LazyVStack(pinnedViews: .sectionHeaders) {
///         ForEach(groups) { group in
///             Section {
///                 LazyReorderForEach(group.items, in: group.id) { item in Row(item: item) }
///             } header: {
///                 LazyReorderHeading(of: group.id) { Title(group) }
///             }
///         }
///     }
/// }
/// .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in move.apply(to: &groups, items: \.items) }
/// ```
///
/// A press on it starts no drag. An item that is dropped on it while it lies over rows goes to the first place that is
/// seen right below it, and the line is there while the item is over it. Such a heading is at the upper edge of its
/// list: one in the middle of the view is as any space between rows. The library adds nothing to what is seen: the
/// look, the clicks, the buttons and the menu of the heading stay as they are. A click on one at the upper edge of its list
/// reaches no row that lies under it, also where the heading shows nothing, and nothing else that lies behind the rows.
///
/// In a horizontal list a heading is a column, as high as the list offers or as its content, and one that stays in view
/// does so at the left edge: read "left edge" for "upper edge" here, and "right of it" for "right below it". Where text runs from right to left, left and right change places.
///
/// A heading that is not wrapped is not known: a press or a drop on it means what lies under it.
public struct LazyReorderHeading<GroupID: Hashable & Sendable, Content: View>: View {
    private let groupID: GroupID
    private let content: (LazyReorderHeadingState) -> Content
    @State private var record = HeadingRecord<GroupID>()
    @Environment(HeadingRegistry<GroupID>.self) private var registry: HeadingRegistry<GroupID>?
    @Environment(\.headingSettings) private var settings
    @Environment(\.reorderLook) private var look
    @Environment(\.reorderListDirection) private var listDirection

    /// The heading of one group of a list.
    /// - Parameters:
    ///   - groupID: the group it heads, an id of the same type as those given to `lazyReorderContainer(for:in:)`.
    ///   - content: the heading: one view.
    public init(of groupID: GroupID, @ViewBuilder content: @escaping () -> Content) {
        self.groupID = groupID
        self.content = { _ in content() }
    }

    /// The heading of one group of a list, which is told what the drag does with that group.
    /// - Parameters:
    ///   - groupID: the group it heads, an id of the same type as those given to `lazyReorderContainer(for:in:)`.
    ///   - content: the heading: one view. It is evaluated anew when a value it has read changes. Change the paint in it,
    ///     not the size: rows that move under the pointer change the place the item would land.
    public init(of groupID: GroupID, @ViewBuilder content: @escaping (LazyReorderHeadingState) -> Content) {
        self.groupID = groupID
        self.content = content
    }

    /// Your heading, where the library is told of it. SwiftUI asks for it, an app never does.
    public var body: some View {
        #if DEBUG
        let _ = MissingContainerOfHeading.warn(registry == nil)
        #endif
        let headed = registry?.status(of: groupID)
        // Not observed by any view, so it is safe to write here.
        let _ = record.groupID = groupID
        let _ = headed?.settings = settings
        let _ = headed?.look = look
        let _ = headed?.hasHeading = true
        let _ = registry?.updateListDirection(listDirection, of: record)
        let state = LazyReorderHeadingState(status: headed)
        // As one view, also when the app gives two: each would tell of a place of its own.
        VStack(spacing: 0) { content(state) }
            .background { ClickBarrier(upperEdgeState: record.upperEdgeState) }
            .onDrawnPlaceChange(in: ContainerSpace(), listDirection: listDirection) { place in
                registry?.placed(HeadingFrame(frame: place.frame, viewport: place.viewport), record, isInWindow: place.isInWindow, listDirection: listDirection)
            }
            .onAppear { registry?.appeared(record) }
            .onDisappear { registry?.disappeared(record) }
    }
}

extension LazyReorderHeading where GroupID == LazyReorderSingleGroup {
    /// A heading in a list without groups.
    /// - Parameter content: the heading: one view.
    public init(@ViewBuilder content: @escaping () -> Content) {
        self.init(of: LazyReorderSingleGroup(), content: content)
    }
}

/// Keeps clicks from the rows a heading lies over, where the heading itself takes none. It has no gesture of its own, so
/// what the app has around the list is told of such a click as ever. The wheel still reaches the list.
///
/// On at the upper edge of the list, also at its very start: that a row lies under the heading is not known here. Off
/// further down: no row lies under it there, and the app may have something behind it. In list space, see
/// ``ListDirection``: in a horizontal list the upper edge is the left one, the right one where text runs from right to left.
/// A view of its own, so that the app's heading is not evaluated when this changes.
///
/// From right to left SwiftUI tells a short list to be seen further right than it is, see ``EdgeScroller/viewport(told:)``:
/// there it is taken from the place of the heading as the drag has it.
private struct ClickBarrier: View {
    let upperEdgeState: UpperEdgeState
    @State private var isAtUpperEdge = false
    @Environment(\.reorderListDirection) private var listDirection

    var body: some View {
        let direction = listDirection
        Color.clear
            .contentShape(.rect)
            .allowsHitTesting(direction == .leftward ? upperEdgeState.isAtUpperEdge : isAtUpperEdge)
            .onGeometryChange(for: Bool.self) { heading in
                heading.bounds(of: .scrollView).map {
                    HeadingCover.isAtUpperEdge(direction.toListSpace(CGRect(origin: .zero, size: heading.size)), of: direction.toListSpace($0))
                } ?? false
            } action: { isAtUpperEdge = $0 }
    }
}

#if DEBUG
private enum MissingContainerOfHeading {
    private static var hasWarned = false

    static func warn(_ isMissing: Bool) {
        guard isMissing, !hasWarned else { return }
        hasWarned = true
        print("LazyReorder: a LazyReorderHeading has no lazyReorderContainer around it with the same type of group ids, so a press on it can take the row that lies under it.")
    }
}
#endif

/// The place of a heading that is built now. It keeps it while it is scrolled away, as an empty group does.
final class HeadingRecord<GroupID: Hashable & Sendable> {
    /// The group it heads, as it was last evaluated: in sections by their place it may be another one.
    var groupID: GroupID?
    /// In list space.
    var heading: HeadingFrame?
    /// As `RowRecord` has it: `heading` is counted from it.
    var frameInWindow: HeadingFrame?
    let upperEdgeState = UpperEdgeState()

    func updateIsAtUpperEdge() {
        let isAtUpperEdge = heading.flatMap { place in place.viewport.map { HeadingCover.isAtUpperEdge(place.frame, of: $0) } } ?? false
        if upperEdgeState.isAtUpperEdge != isAtUpperEdge { upperEdgeState.isAtUpperEdge = isAtUpperEdge }
    }
}

/// Whether a heading of a list that runs from right to left stands where one that stays in view does.
@Observable final class UpperEdgeState {
    var isAtUpperEdge = false
}

/// Where the headings tell of themselves. A heading knows no type of item, so it can't ask for the drag itself: the
/// container puts this into the environment too, typed by the ids of the groups alone.
@Observable final class HeadingRegistry<GroupID: Hashable & Sendable> {
    @ObservationIgnored private(set) var records: [ObjectIdentifier: HeadingRecord<GroupID>] = [:]
    /// What is told to the heading, the readers and the rows of each group that was asked about.
    @ObservationIgnored private(set) var statusByGroup: [GroupID: GroupDragStatus] = [:]
    /// Whether any view of the app reads of the drag.
    @ObservationIgnored let reading = DragReading()
    /// The `LazyReorderGroupReader`s that are there.
    @ObservationIgnored private var readers: [ObjectIdentifier: (record: Weak<GroupReaderRecord>, group: GroupID)] = [:]
    /// Told when a heading came, went or moved.
    @ObservationIgnored var didChange: ((HeadingRecord<GroupID>) -> Void)?
    /// Told when a heading that was told of goes another way now, see `updateListDirection(_:of:)`.
    @ObservationIgnored var didTurn: ((ListDirection) -> Void)?

    /// Of the headings that are built. Only those in or near the visible area are. Each is kept in the list space of its
    /// list.
    var headingFrames: [HeadingFrame] { records.values.compactMap(\.heading) }

    func status(of id: GroupID) -> GroupDragStatus {
        if let group = statusByGroup[id] { return group }
        let group = GroupDragStatus(reading: reading)
        statusByGroup[id] = group
        return group
    }

    /// What the app has deleted is let go of.
    func keepGroups(where isThere: (GroupID) -> Bool) {
        let built = builtGroups()
        statusByGroup = statusByGroup.filter { isThere($0.key) || built.contains($0.key) }
    }

    /// The groups whose heading or a reader of theirs is built.
    func builtGroups() -> Set<GroupID> {
        var groups = Set(records.values.compactMap(\.groupID))
        for (record, group) in readers.values where record.value?.isGone == false { groups.insert(group) }
        return groups
    }

    /// A reader is evaluated. Safe to call while views are updated.
    func built(_ record: GroupReaderRecord, of group: GroupID) {
        let id = ObjectIdentifier(record)
        if let known = readers[id], known.record.value === record, known.group == group { return }
        readers[id] = (Weak(record), group)
        readers = readers.filter { $0.value.record.value != nil }
        if reading.isRead { reading.noteRead() }
    }

    /// A reader is on screen, also one that comes back: it may have values from before it went.
    func appeared(_ record: GroupReaderRecord) {
        record.isGone = false
        if reading.isRead { reading.noteRead() }
    }

    /// Gives those readers a new identity that have shown in this drag what an animation may still fade out: not one
    /// with a list in it, which that would build anew.
    func renewReadersThatTookBack() {
        for (record, group) in readers.values where statusByGroup[group]?.hasTakenBack == true {
            if let record = record.value, !record.holdsRows { record.identity += 1 }
        }
    }

    private struct Weak<Object: AnyObject> {
        weak var value: Object?
        init(_ value: Object) { self.value = value }
    }

    func appeared(_ record: HeadingRecord<GroupID>) {
        records[ObjectIdentifier(record)] = record
        didChange?(record)
        // It may have values from before it went.
        if reading.isRead { reading.noteRead() }
    }

    /// A heading says which way its list goes: SwiftUI does not tell a place again that has not moved, so what is kept
    /// of one that goes another way now is turned here, as for a row. Safe to call while views are updated.
    func updateListDirection(_ direction: ListDirection, of record: HeadingRecord<GroupID>) {
        guard let heading = record.heading, heading.list.listDirection != direction else { return }
        let frame = direction.toListSpace(heading.list.listDirection.fromListSpace(heading.frame))
        record.heading = HeadingFrame(frame: frame, list: heading.list.turned(to: direction))
        didTurn?(direction)
    }

    /// - Parameters:
    ///   - isInWindow: whether the heading is told in the window, and not in the container.
    ///   - listDirection: the way its list goes.
    func placed(_ place: HeadingFrame, _ record: HeadingRecord<GroupID>, isInWindow: Bool, listDirection: ListDirection = .downward) {
        record.heading = listDirection.toListSpace(place)
        record.frameInWindow = isInWindow ? place : nil
        didChange?(record)
        guard listDirection == .leftward else { return }
        record.updateIsAtUpperEdge()
        // The first place can be told before the list is on screen, and then where the list is seen is not put right.
        guard !record.upperEdgeState.isAtUpperEdge else { return }
        DispatchQueue.main.async { [weak self, weak record] in
            guard let self, let record else { return }
            didChange?(record)
            record.updateIsAtUpperEdge()
        }
    }

    func disappeared(_ record: HeadingRecord<GroupID>) {
        records[ObjectIdentifier(record)] = nil
        didChange?(record)
    }
}
