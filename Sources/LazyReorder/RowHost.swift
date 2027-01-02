import SwiftUI

/// One row, with all that must outlive a move to another group.
///
/// A lazy stack keeps the row of an item that goes to another `ForEach`, with its focus and its state, but
/// evaluates nothing of it there: it would show for good what the item was in its old group (macOS 27.3). So such
/// a row gets its content from the container, which knows the new group.
///
/// The row comes ready made: built in here, SwiftUI would evaluate every row in view once more at the first change.
struct RowHost<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable, Row: View>: View {
    let id: ItemID
    let group: GroupID
    let groupRecord: GroupRecord<ItemID>
    /// Whether the app lets this item be dragged.
    let canDrag: Bool
    let state: DragState<ItemID, GroupID>?
    let row: Row
    @State private var record = RowRecord<ItemID, GroupID>()
    @State private var content = RowContent<Row>()

    var body: some View {
        // Not observed by any view, so it is safe to write here.
        let _ = record.content = content
        let _ = record.groupRecordOfItsView = groupRecord
        let _ = record.hasChangedGroup ? () : record.moveToGroup(group, groupRecord)
        (content.row() ?? row).modifier(ReorderRow(id: id, record: record, canDrag: record.canDragInNewGroup?() ?? canDrag, state: state))
    }
}

/// What a row shows since its item went to another group. `nil`: it never did, and its `ForEach` tells it.
@Observable final class RowContent<Row> {
    /// Asks the closure of the group it is in. `nil` from it: the item is not there any more.
    var contentFromNewGroup: (() -> Row?)?
    @ObservationIgnored private var lastContent: Row?

    /// Called while the row is evaluated, so that a change of what the app's closure reads is seen here too.
    func row() -> Row? {
        if let new = contentFromNewGroup?() { lastContent = new }
        return lastContent
    }
}

/// The items of a group as its view knows them. SwiftUI keeps that view when the group is deleted, and
/// shows it again when the group comes back, with nothing evaluated.
final class GroupRecord<ItemID: Hashable> {
    var items: GroupItems<ItemID>?
    /// Which group it was last. In sections by their place it may be another one after each update.
    var groupID: AnyHashable?
    /// Whether the app has the group open. `nil`: it did not opt in.
    var isOpen: Bool?
    /// The way the list of the group goes, as its view was last evaluated. `nil`: it has none.
    var listDirection: ListDirection?
    /// Gives a row that came from another group its content: a `RowContent`, the item, and its place in this group.
    /// - Returns: `false` when the rows of this group are of another type.
    var showContent: ((AnyObject, ItemID, Int) -> Bool)?

    /// Where an item of the group was last found: the next one that is looked for is mostly beside it.
    var lastFoundIndex = 0

    /// Counts the updates of the group.
    var updateCount = 0

    /// In a horizontal list: how high the clear space of the group is where the list takes its height from it.
    let seenRowHeight = SeenRowHeight()

    init(_ items: GroupItems<ItemID>? = nil) { self.items = items }
}

/// The height of a row as it was last seen. `nil`: none was. Only the clear space of an empty group reads it.
@Observable final class SeenRowHeight {
    private(set) var height: CGFloat?

    func see(_ height: CGFloat) {
        if self.height != height { self.height = height }
    }
}
