import SwiftUI

/// The space of an empty group that is built now. It keeps its frame while it is scrolled away: one that
/// comes back to the same place is not told of it again.
final class SpaceLink<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    var space: SpaceFrame<GroupID>?
    /// What the app said of its group, as a row has it.
    var group: GroupLink<ItemID>?
    /// It was out of view and was not told of its place since, as `RowLink` has it.
    var hasOldPlace = false
}

private nonisolated struct SpacePlace: Equatable, Sendable {
    let frame: CGRect
    let visible: CGRect?
}

/// Of its own type, so that it is never the id an app scrolls to.
nonisolated struct SpaceID<GroupID: Hashable & Sendable>: Hashable, Sendable {
    let group: GroupID
}

/// What an empty group shows. It tells the container where it is, as a row does.
struct EmptySpace<Content: View, ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: View {
    /// High enough to drop on, when the app has nothing to show.
    static var clearHeight: CGFloat { 32 }

    let group: GroupID
    let items: GroupLink<ItemID>
    let state: DragState<ItemID, GroupID>?
    let content: () -> Content
    @State private var link = SpaceLink<ItemID, GroupID>()

    var body: some View {
        Group(subviews: content()) { views in
            if views.isEmpty { Color.clear.frame(height: Self.clearHeight) } else { views }
        }
        .onGeometryChange(for: SpacePlace.self) { space in
            let frame = space.frame(in: .named(ContainerSpace()))
            return SpacePlace(frame: frame, visible: space.bounds(of: .scrollView)?.offsetBy(dx: frame.minX, dy: frame.minY))
        } action: { place in
            state?.placed(SpaceFrame(group: group, frame: place.frame, visible: place.visible), link)
        }
        .onAppear {
            link.group = items
            state?.appeared(group, link)
        }
        .onDisappear { state?.disappeared(group, link) }
    }
}

/// The background of the empty group under the pointer.
struct DropArea<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: View {
    let state: DragState<ItemID, GroupID>

    var body: some View {
        // Always there, as the line is.
        let area = state.area ?? .zero
        RoundedRectangle(cornerRadius: 6)
            .fill(.tint.opacity(0.15))
            .frame(width: area.width, height: area.height)
            .offset(x: area.minX, y: area.minY)
            .opacity(state.area == nil ? 0 : 1)
            .transaction { $0.animation = nil }
    }
}
