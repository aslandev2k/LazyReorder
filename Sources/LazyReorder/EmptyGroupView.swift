import SwiftUI

/// The space of an empty group that is built now. It keeps its frame while it is scrolled away: one that
/// comes back to the same place is not told of it again.
final class EmptyGroupRecord<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    var emptyGroup: EmptyGroupFrame<GroupID>?
    /// As `RowRecord` has it: `emptyGroup` is counted from it.
    var frameInWindow: EmptyGroupFrame<GroupID>?
    /// What the app said of its group, as a row has it.
    var groupRecord: GroupRecord<ItemID>?
    /// It was out of view and was not told of its place since, as `RowRecord` has it.
    var isFrameOutdated = false
    /// As `RowRecord` has it.
    var look: ReorderLook?
}

/// Of its own type, so that it is never the id an app scrolls to.
nonisolated struct EmptyGroupID<GroupID: Hashable & Sendable>: Hashable, Sendable {
    let group: GroupID
}

/// What an empty group shows. It tells the container where it is, as a row does.
struct EmptyGroupView<Content: View, ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: View {
    /// High enough to drop on, when the app has nothing to show.
    static var clearHeight: CGFloat { 32 }

    let group: GroupID
    let groupRecord: GroupRecord<ItemID>
    let state: DragState<ItemID, GroupID>?
    let content: () -> Content
    @State private var record = EmptyGroupRecord<ItemID, GroupID>()
    @Environment(\.reorderLook) private var look
    @Environment(\.reorderListAxis) private var listAxis

    var body: some View {
        // Not observed by any view, so it is safe to write here.
        let _ = record.look = look
        Group(subviews: content()) { views in
            if views.isEmpty { Color.clear.frame(height: Self.clearHeight) } else { views }
        }
        .onDrawnPlaceChange(in: ContainerSpace(), listAxis: listAxis) { place in
            state?.placed(EmptyGroupFrame(group: group, frame: place.frame, viewport: place.viewport), record, isInWindow: place.isInWindow)
        }
        .onAppear {
            record.groupRecord = groupRecord
            state?.appeared(group, record)
        }
        .onDisappear { state?.disappeared(group, record) }
    }
}

/// The background of the empty group, or of the heading, that takes the item.
struct DropHighlight<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: View {
    let state: DragState<ItemID, GroupID>

    var body: some View {
        let look = state.targetLook
        // Always there, as the line is.
        let area = state.highlight ?? .zero
        RoundedRectangle(cornerRadius: look?.targetedGroupBackgroundCornerRadius ?? 6)
            .fill(look?.targetedGroupBackgroundColor.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.tint.opacity(0.15)))
            .frame(width: area.width, height: area.height)
            .offset(x: area.minX, y: area.minY)
            .opacity(state.highlight == nil ? 0 : 1)
            .transaction { $0.animation = nil }
    }
}
