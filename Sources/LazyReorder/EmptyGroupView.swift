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
    let group: GroupID
    let groupRecord: GroupRecord<ItemID>
    let state: DragState<ItemID, GroupID>?
    let content: () -> Content
    @State private var record = EmptyGroupRecord<ItemID, GroupID>()
    @Environment(\.reorderLook) private var look
    @Environment(\.reorderListDirection) private var listDirection

    var body: some View {
        // Not observed by any view, so it is safe to write here.
        let _ = record.look = look
        let _ = state?.updateListDirection(listDirection, of: record)
        Group(subviews: content()) { views in
            if views.isEmpty { ClearSpace(listDirection: listDirection, rowHeight: groupRecord.seenRowHeight) } else { views }
        }
        .onDrawnPlaceChange(in: ContainerSpace(), listDirection: listDirection) { place in
            state?.placed(EmptyGroupFrame(group: group, frame: place.frame, viewport: place.viewport), record, isInWindow: place.isInWindow, listDirection: listDirection)
        }
        .onAppear {
            record.groupRecord = groupRecord
            state?.appeared(group, record)
        }
        .onDisappear { state?.disappeared(group, record) }
    }
}

/// Across the list it is as large as the list offers. A `LazyHStack` that takes its height from what it holds offers
/// none, and takes that height from its first view: as the first one this is as high as a row of the list was seen, and
/// as high as it is wide in a list that has had none. Rows that take what they are offered are seen no higher than this
/// space offered them.
private struct ClearSpace: View {
    let listDirection: ListDirection
    let rowHeight: SeenRowHeight

    /// How far it goes along the list: enough to drop on.
    private let sizeAlongList: CGFloat = 32

    var body: some View {
        if listDirection == .downward {
            Color.clear.frame(height: sizeAlongList)
        } else {
            Color.clear.frame(width: sizeAlongList).frame(idealHeight: rowHeight.height ?? sizeAlongList)
        }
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
