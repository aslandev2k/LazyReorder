import SwiftUI

/// The space of an empty group that is built now. It keeps its frame while it is scrolled away: one that
/// comes back to the same place is not told of it again.
final class SpaceLink<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    var space: SpaceFrame<GroupID>?
    /// As `RowLink` has it: `space` is counted from it.
    var inWindow: SpaceFrame<GroupID>?
    /// What the app said of its group, as a row has it.
    var group: GroupLink<ItemID>?
    /// It was out of view and was not told of its place since, as `RowLink` has it.
    var hasOldPlace = false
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
        .onDrawnPlaceChange(in: ContainerSpace()) { place in
            state?.placed(SpaceFrame(group: group, frame: place.frame, visible: place.visible), link, isInWindow: place.isInWindow)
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
