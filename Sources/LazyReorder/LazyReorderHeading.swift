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
/// look, the clicks, the buttons and the menu of the heading stay as they are.
///
/// A heading that is not wrapped is not known: a press or a drop on it means what lies under it.
public struct LazyReorderHeading<GroupID: Hashable & Sendable, Content: View>: View {
    private let groupID: GroupID
    private let content: (LazyReorderHeadingState) -> Content
    @State private var record = HeadingRecord<GroupID>()
    @Environment(HeadingRegistry<GroupID>.self) private var registry: HeadingRegistry<GroupID>?
    @Environment(\.headingSettings) private var settings
    @Environment(\.reorderLook) private var look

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
    ///   - content: the heading: one view. It is evaluated anew when what it is told changes.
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
        let state = LazyReorderHeadingState(isOpenedByDrag: headed?.isOpenedByDrag == true, isTargeted: headed?.isTargeted == true)
        // As one view, also when the app gives two: each would tell of a place of its own.
        VStack(spacing: 0) { content(state) }
            .onDrawnPlaceChange(in: ContainerSpace()) { place in
                registry?.placed(HeadingFrame(frame: place.frame, viewport: place.viewport), record, isInWindow: place.isInWindow)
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
    var heading: HeadingFrame?
    /// As `RowRecord` has it: `heading` is counted from it.
    var frameInWindow: HeadingFrame?
}

/// Where the headings tell of themselves. A heading knows no type of item, so it can't ask for the drag itself: the
/// container puts this into the environment too, typed by the ids of the groups alone.
@Observable final class HeadingRegistry<GroupID: Hashable & Sendable> {
    @ObservationIgnored private(set) var records: [ObjectIdentifier: HeadingRecord<GroupID>] = [:]
    /// What is told to the heading and the rows of each group that was asked about.
    @ObservationIgnored private(set) var statusByGroup: [GroupID: GroupDragStatus] = [:]
    /// Told when a heading came, went or moved.
    @ObservationIgnored var didChange: ((HeadingRecord<GroupID>) -> Void)?

    /// Of the headings that are built. Only those in or near the visible area are.
    var headingFrames: [HeadingFrame] { records.values.compactMap(\.heading) }

    func status(of id: GroupID) -> GroupDragStatus {
        if let group = statusByGroup[id] { return group }
        let group = GroupDragStatus()
        statusByGroup[id] = group
        return group
    }

    /// What the app has deleted is let go of.
    func keepGroups(where isThere: (GroupID) -> Bool) {
        let built = Set(records.values.compactMap(\.groupID))
        statusByGroup = statusByGroup.filter { isThere($0.key) || built.contains($0.key) }
    }

    func appeared(_ record: HeadingRecord<GroupID>) {
        records[ObjectIdentifier(record)] = record
        didChange?(record)
    }

    /// - Parameter isInWindow: whether the heading is told in the window, and not in the container.
    func placed(_ place: HeadingFrame, _ record: HeadingRecord<GroupID>, isInWindow: Bool) {
        record.heading = place
        record.frameInWindow = isInWindow ? place : nil
        didChange?(record)
    }

    func disappeared(_ record: HeadingRecord<GroupID>) {
        records[ObjectIdentifier(record)] = nil
        didChange?(record)
    }
}
