import Foundation
import LazyReorder
import Observation

/// The data of the page and all that changes it. A drop, the menu and the keys end in the same `make(_:)`.
@Observable final class KanbanBoard {
    private(set) var columns = KanbanData.columns
    /// Whether the window has too little room for all columns. The page says so.
    var isNarrow = false
    /// What a click has folded or unfolded. It holds in a window of any width.
    private var foldChoices: [KanbanColumnID: Bool] = [:]
    private(set) var selectedCardID: KanbanCard.ID?
    /// The card a key has selected or moved, for its column to scroll to.
    private(set) var keySelection: KanbanKeySelection?
    private(set) var lastAction = KanbanLastAction(text: "Drag a card to where its work is now. The columns that can take it light up.")
    private var undoStack = UndoStack<[KanbanColumn]>()

    var search = ""
    var shownPersonNames: Set<String> = []
    var shownLabels: Set<KanbanLabel> = []
    private(set) var isReadOnly = false

    let drag = KanbanDrag()
    let refusals = RefusalReasons<KanbanColumnID>()

    // MARK: What is shown

    var isFiltered: Bool { !search.isEmpty || !shownPersonNames.isEmpty || !shownLabels.isEmpty }

    func isShown(_ card: KanbanCard) -> Bool {
        (shownPersonNames.isEmpty || shownPersonNames.contains(card.personName))
            && (shownLabels.isEmpty || !shownLabels.isDisjoint(with: card.labels))
            && (search.isEmpty || card.title.localizedStandardContains(search) || card.id.localizedStandardContains(search))
    }

    /// The columns with the cards the filter lets through.
    var shownColumns: [KanbanColumn] {
        guard isFiltered else { return columns }
        return columns.map { KanbanColumn(id: $0.id, cards: $0.cards.filter(isShown)) }
    }

    func clearFilter() {
        search = ""
        shownPersonNames = []
        shownLabels = []
    }

    var foldedColumnIDs: Set<KanbanColumnID> { Set(KanbanColumnID.allCases.filter(isFolded)) }

    /// Finished work is folded from the start, and ideas for later are too where the others need the room.
    func isFolded(_ columnID: KanbanColumnID) -> Bool { foldChoices[columnID] ?? (columnID == .done || (columnID == .backlog && isNarrow)) }

    func toggleFold(of columnID: KanbanColumnID) { foldChoices[columnID] = !isFolded(columnID) }

    // MARK: Moves

    /// The answer for `allowsMove:`. The reason is kept for the column to show.
    func allowsMove(_ card: KanbanCard, _ move: KanbanMove) -> Bool {
        refusals.allowsMove(
            intoGroupID: move.destination.groupID, notingRefusalReason: KanbanRules.refusalReason(for: card, making: move, in: columns)
        )
    }

    /// A drop. Its place is one in the list as it is shown.
    func drop(_ move: KanbanMove) { make(move) }

    /// From the menu and the keys: below the pinned cards, a place that is right for a card of either kind.
    func moveCard(_ cardID: KanbanCard.ID, to columnID: KanbanColumnID) {
        let nextCardID = columns.first { $0.id == columnID }?.cards.first { !$0.isPinned && $0.id != cardID }?.id
        makeWithoutDrag(KanbanMove(itemID: cardID, toGroupID: columnID, beforeItemID: nextCardID, in: columns, items: \.cards))
    }

    /// Among the cards that are shown, so that one step is one that is seen.
    func moveCard(_ cardID: KanbanCard.ID, stepsDown: Int) {
        makeWithoutDrag(KanbanMove(itemID: cardID, stepsForwardInGroup: stepsDown, in: shownColumns, items: \.cards))
    }

    private func makeWithoutDrag(_ move: KanbanMove?) {
        guard let move, canChange() else { return }
        make(move)
    }

    private func make(_ move: KanbanMove) {
        guard let card = card(move.itemID) else { return }
        if let reason = KanbanRules.refusalReason(for: card, making: move, in: columns) {
            lastAction = KanbanLastAction(text: reason, isRefusal: true)
            return
        }
        // The data first, so that the first frame after the drop is right.
        guard let made = KanbanRules.moveAmongAllCards(for: card, making: move, in: columns)?.apply(to: &columns, items: \.cards) else { return }
        undoStack.record(made) { move, columns in _ = move.apply(to: &columns, items: \.cards) }
        let direction = made.destination.indexInGroup < made.source.indexInGroup ? "up" : "down"
        lastAction = KanbanLastAction(
            text: made.source.groupID == made.destination.groupID
                ? "Moved \(KanbanWords.title(card)) \(direction) in \(made.source.groupID.title)."
                : "Moved \(KanbanWords.title(card)) to \(made.destination.groupID.title)."
        )
    }

    // MARK: Pin, lock, block

    func togglePin(of cardID: KanbanCard.ID) {
        // It would change its place, and a locked card keeps that.
        if let card = card(cardID), let reason = KanbanRules.lockReason(for: card) {
            if canChange() { lastAction = KanbanLastAction(text: reason, isRefusal: true) }
            return
        }
        change(cardID) { columns, column, index in
            var card = columns[column].cards.remove(at: index)
            card.isPinned.toggle()
            // The last of the pinned ones, or the first of the others.
            columns[column].cards.insert(card, at: columns[column].pinnedCount)
            return card.isPinned ? "Pinned \(KanbanWords.title(card)) to the top of \(columns[column].id.title)." : "\(KanbanWords.title(card)) is no longer pinned."
        }
    }

    func toggleLock(of cardID: KanbanCard.ID) {
        change(cardID) { columns, column, index in
            columns[column].cards[index].isLocked.toggle()
            let card = columns[column].cards[index]
            return card.isLocked ? "Locked \(KanbanWords.title(card)). It stays where it is." : "\(KanbanWords.title(card)) can be moved again."
        }
    }

    func toggleBlock(of cardID: KanbanCard.ID) {
        change(cardID) { columns, column, index in
            let card = columns[column].cards[index]
            columns[column].cards[index].blockedBy = card.isBlocked ? nil : "an answer"
            return card.isBlocked ? "\(KanbanWords.title(card)) can go on again." : "\(KanbanWords.title(card)) waits for an answer now."
        }
    }

    /// - Parameter body: changes the card and says what was done.
    private func change(_ cardID: KanbanCard.ID, _ body: (inout [KanbanColumn], _ columnIndex: Int, _ cardIndex: Int) -> String) {
        guard canChange(), let column = columns.firstIndex(where: { $0.cards.contains { $0.id == cardID } }),
              let index = columns[column].cards.firstIndex(where: { $0.id == cardID })
        else { return }
        let columnsBefore = columns
        lastAction = KanbanLastAction(text: body(&columns, column, index))
        recordStep(from: columnsBefore)
    }

    // MARK: Undo

    var canUndo: Bool { undoStack.canUndo && !isReadOnly }
    var canRedo: Bool { undoStack.canRedo && !isReadOnly }

    func undo() {
        guard canChange() else { return }
        undoStack.undo(in: &columns)
        lastAction = KanbanLastAction(text: "Took back the last step.")
    }

    func redo() {
        guard canChange() else { return }
        undoStack.redo(in: &columns)
        lastAction = KanbanLastAction(text: "Did it again.")
    }

    func toggleReadOnly() {
        isReadOnly.toggle()
        lastAction = KanbanLastAction(text: isReadOnly ? "Read only is on. All cards stay where they are." : "Read only is off. Cards can be moved again.")
    }

    func startOver() {
        guard canChange() else { return }
        clearFilter()
        foldChoices = [:]
        selectedCardID = nil
        guard columns != KanbanData.columns else { return }
        let columnsBefore = columns
        columns = KanbanData.columns
        recordStep(from: columnsBefore)
        lastAction = KanbanLastAction(text: "All cards are back where they started today.")
    }

    private func recordStep(from columnsBefore: [KanbanColumn]) {
        let columnsAfter = columns
        undoStack.record(undo: { $0 = columnsBefore }, redo: { $0 = columnsAfter })
    }

    /// Nothing may change under a card that is held.
    private func canChange() -> Bool {
        if isReadOnly { lastAction = KanbanLastAction(text: "Read only is on. Turn it off to move cards.", isRefusal: true) }
        return !isReadOnly && !drag.isCardHeld
    }

    // MARK: Selection

    func select(_ cardID: KanbanCard.ID?) { selectedCardID = cardID }

    /// The next card up or down in its column.
    func selectCard(stepsDown: Int) {
        let columns = shownColumns.filter { !isFolded($0.id) }
        guard let column = columns.first(where: { $0.cards.contains { $0.id == selectedCardID } }),
              let index = column.cards.firstIndex(where: { $0.id == selectedCardID })
        else {
            if let first = columns.first(where: { !$0.cards.isEmpty })?.cards.first { selectWithKey(first.id) }
            return
        }
        selectWithKey(column.cards[min(max(index + stepsDown, 0), column.cards.count - 1)].id)
    }

    /// The card at the same height in the next open column that shows any.
    func selectCard(columnsForward: Int) {
        let columns = shownColumns.filter { !isFolded($0.id) && !$0.cards.isEmpty }
        guard let columnIndex = columns.firstIndex(where: { $0.cards.contains { $0.id == selectedCardID } }),
              let index = columns[columnIndex].cards.firstIndex(where: { $0.id == selectedCardID })
        else { return selectCard(stepsDown: 0) }
        let target = columns[min(max(columnIndex + columnsForward, 0), columns.count - 1)]
        selectWithKey(target.cards[min(index, target.cards.count - 1)].id)
    }

    private func selectWithKey(_ cardID: KanbanCard.ID) {
        selectedCardID = cardID
        guard let columnID = columnID(of: cardID) else { return }
        keySelection = KanbanKeySelection(cardID: cardID, columnID: columnID, keyPressCount: (keySelection?.keyPressCount ?? 0) + 1)
    }

    func moveSelectedCard(stepsDown: Int) {
        guard let selectedCardID = seenSelectedCardID() else { return }
        moveCard(selectedCardID, stepsDown: stepsDown)
        selectWithKey(selectedCardID)
    }

    func moveSelectedCard(columnsForward: Int) {
        guard let selectedCardID = seenSelectedCardID(), let columnID = columnID(of: selectedCardID),
              let targetID = KanbanColumnID(rawValue: columnID.rawValue + columnsForward)
        else { return }
        moveCard(selectedCardID, to: targetID)
        selectWithKey(selectedCardID)
    }

    /// The selected card, for a key to move. One that a filter or a folded column hides stays where it is.
    private func seenSelectedCardID() -> KanbanCard.ID? {
        guard let selectedCardID else { return nil }
        let isSeen = shownColumns.contains { !isFolded($0.id) && $0.cards.contains { $0.id == selectedCardID } }
        if !isSeen { lastAction = KanbanLastAction(text: "The card you picked is hidden right now. Show it first, then move it.", isRefusal: true) }
        return isSeen ? selectedCardID : nil
    }

    // MARK: Reading

    func card(_ cardID: KanbanCard.ID) -> KanbanCard? { columns.lazy.flatMap(\.cards).first { $0.id == cardID } }
    func columnID(of cardID: KanbanCard.ID) -> KanbanColumnID? { columns.first { $0.cards.contains { $0.id == cardID } }?.id }
    func cardCount(in columnID: KanbanColumnID) -> Int { columns.first { $0.id == columnID }?.cards.count ?? 0 }

    /// The cards a person works on now: those in the columns with a limit.
    func cardCountUnderWay(of personName: String) -> Int {
        columns.filter { $0.id.cardLimit != nil }.flatMap(\.cards).count { $0.personName == personName }
    }
}

struct KanbanLastAction: Equatable {
    var text: String
    var isRefusal = false
}

struct KanbanKeySelection: Equatable {
    let cardID: KanbanCard.ID
    let columnID: KanbanColumnID
    /// So that the same card is scrolled to again.
    let keyPressCount: Int
}
