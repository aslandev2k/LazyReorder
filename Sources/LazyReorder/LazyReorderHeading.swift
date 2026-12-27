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
    private let content: () -> Content
    @State private var link = HeadingLink()
    @Environment(HeadingDesk<GroupID>.self) private var desk: HeadingDesk<GroupID>?

    /// The heading of one group of a list.
    /// - Parameters:
    ///   - group: the group it heads, an id of the same type as those given to `lazyReorderContainer(for:in:)`.
    ///   - content: the heading: one view.
    public init(of group: GroupID, @ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    /// Your heading, where the library is told of it. SwiftUI asks for it, an app never does.
    public var body: some View {
        #if DEBUG
        let _ = MissingDesk.tell(desk == nil)
        #endif
        // As one view, also when the app gives two: each would tell of a place of its own.
        VStack(spacing: 0, content: content)
            .onDrawnPlaceChange(in: ContainerSpace()) { place in
                desk?.placed(HeadingFrame(frame: place.frame, visible: place.visible), link, isInWindow: place.isInWindow)
            }
            .onAppear { desk?.appeared(link) }
            .onDisappear { desk?.disappeared(link) }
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
private enum MissingDesk {
    private static var isTold = false

    static func tell(_ isMissing: Bool) {
        guard isMissing, !isTold else { return }
        isTold = true
        print("LazyReorder: a LazyReorderHeading has no lazyReorderContainer around it with the same type of group ids, so a press on it can take the row that lies under it.")
    }
}
#endif

/// The place of a heading that is built now. It keeps it while it is scrolled away, as an empty group does.
final class HeadingLink {
    var place: HeadingFrame?
    /// As `RowLink` has it: `place` is counted from it.
    var inWindow: HeadingFrame?
}

/// Where the headings tell of themselves. A heading knows no type of item, so it can't ask for the drag itself: the
/// container puts this into the environment too, typed by the ids of the groups alone.
@Observable final class HeadingDesk<GroupID: Hashable & Sendable> {
    @ObservationIgnored private(set) var links: [ObjectIdentifier: HeadingLink] = [:]
    /// Told when a heading came, went or moved.
    @ObservationIgnored var changed: ((HeadingLink) -> Void)?

    /// Of the headings that are built. Only those in or near the visible area are.
    var places: [HeadingFrame] { links.values.compactMap(\.place) }

    func appeared(_ link: HeadingLink) {
        links[ObjectIdentifier(link)] = link
        changed?(link)
    }

    /// - Parameter isInWindow: whether the heading is told in the window, and not in the container.
    func placed(_ place: HeadingFrame, _ link: HeadingLink, isInWindow: Bool) {
        link.place = place
        link.inWindow = isInWindow ? place : nil
        changed?(link)
    }

    func disappeared(_ link: HeadingLink) {
        links[ObjectIdentifier(link)] = nil
        changed?(link)
    }
}
