import LazyReorder
import Observation

/// What the marks of the columns show while a card is held. It is apart from the board, so that only the marks are
/// evaluated when it changes, and no list.
@Observable final class KanbanDrag {
    private(set) var isCardHeld = false
    private(set) var sourceColumnID: KanbanColumnID?
    /// The columns that take the held card at one place or another. The library asks about the end of a column that the
    /// pointer is not in, and a pinned card is refused there, though the column takes it at the top.
    private(set) var takingColumnIDs: Set<KanbanColumnID> = []
    /// The folded columns that the held card has opened. Each stays open until the drag is over, so there can be several.
    private(set) var openedColumnIDs: Set<KanbanColumnID> = []
    /// Whether the held card hangs over the foot of the board, where a column says why it refuses.
    var isSheetOverFoot = false

    func noteOpening(of columnID: KanbanColumnID, isOpened: Bool) {
        if isOpened { openedColumnIDs.insert(columnID) } else { openedColumnIDs.remove(columnID) }
    }

    func follow(_ drag: LazyReorderDrag<KanbanCard.ID, KanbanColumnID>, on board: KanbanBoard) {
        guard drag.isInProgress else {
            isCardHeld = false
            sourceColumnID = nil
            takingColumnIDs = []
            openedColumnIDs = []
            isSheetOverFoot = false
            board.refusals.forgetReasons()
            return
        }
        guard drag.event == .began, let card = board.card(drag.itemID) else { return }
        isCardHeld = true
        sourceColumnID = drag.source.groupID
        takingColumnIDs = Set(KanbanColumnID.allCases.filter {
            KanbanRules.refusalReason(for: card, from: drag.source.groupID, into: $0, in: board.columns) == nil
        })
    }
}
