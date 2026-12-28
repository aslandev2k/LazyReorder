import LazyReorder

typealias KanbanMove = LazyReorderMove<KanbanCard.ID, KanbanColumnID>

/// What a card may do on the board. The drag, the menu and the keys all ask here. Each rule gives back `nil`, or the
/// reason in words that stand in the column.
enum KanbanRules {
    /// The whole rule: whether this card may make this move.
    /// - Parameters:
    ///   - move: as the list shows it. With a filter on, its neighbours are the shown cards.
    ///   - columns: all cards, the hidden ones too.
    static func refusalReason(for card: KanbanCard, making move: KanbanMove, in columns: [KanbanColumn]) -> String? {
        if let reason = refusalReason(for: card, from: move.source.groupID, into: move.destination.groupID, in: columns) { return reason }
        guard index(for: card, making: move, in: columns) == nil else { return nil }
        return card.isPinned ? "Pinned cards stay on top. Drop it above the others." : "Pinned cards stay on top. Drop it below them."
    }

    /// Whether the column takes the card at all, at one place or another.
    static func refusalReason(
        for card: KanbanCard, from sourceID: KanbanColumnID, into columnID: KanbanColumnID, in columns: [KanbanColumn]
    ) -> String? {
        if let reason = refusalReason(for: card, from: sourceID, into: columnID) { return reason }
        guard columnID != sourceID, let limit = columnID.cardLimit, let column = columns.first(where: { $0.id == columnID }),
              column.cards.count >= limit
        else { return nil }
        return "\(columnID.title) is full. Its limit is \(limit) cards."
    }

    /// What can be said without a look at the other cards, so that the menu of a card can be built from the card alone.
    static func refusalReason(for card: KanbanCard, from sourceID: KanbanColumnID, into columnID: KanbanColumnID) -> String? {
        if let reason = lockReason(for: card) { return reason }
        guard columnID != sourceID else { return nil }
        guard columnID.sourceColumnIDs.contains(sourceID) else {
            return switch columnID {
            case .testing: "Testing takes cards from Review only."
            case .done: "Done takes cards from Testing only."
            default: "\(sourceID.title) cards go back to Ready first."
            }
        }
        if card.isBlocked, columnID > sourceID { return "\(card.id) is blocked. It can go back, not on." }
        return nil
    }

    static func lockReason(for card: KanbanCard) -> String? { card.isLocked ? "\(card.id) is locked. Unlock it first." : nil }

    /// The same move among all cards of the column, for `apply`. `nil`: there is no place for the card there, or it is
    /// at that place already.
    static func moveAmongAllCards(for card: KanbanCard, making move: KanbanMove, in columns: [KanbanColumn]) -> KanbanMove? {
        guard let index = index(for: card, making: move, in: columns),
              let others = columns.first(where: { $0.id == move.destination.groupID })?.cards.filter({ $0.id != card.id })
        else { return nil }
        let nextCardID = index < others.count ? others[index].id : nil
        return KanbanMove(itemID: card.id, toGroupID: move.destination.groupID, beforeItemID: nextCardID, in: columns, items: \.cards)
    }

    /// Where the card goes among all others of the column. Between two shown cards there may be hidden ones, so a place
    /// in the list is a stretch of places here, and one of them has to keep the pinned cards on top.
    private static func index(for card: KanbanCard, making move: KanbanMove, in columns: [KanbanColumn]) -> Int? {
        guard let column = columns.first(where: { $0.id == move.destination.groupID }) else { return nil }
        let others = column.cards.filter { $0.id != card.id }
        let pinnedCount = others.prefix { $0.isPinned }.count
        // No place was chosen on a folded column, nor in one that shows no card.
        let previousID = move.wasDroppedOnHeading ? nil : move.destination.previousItemID
        let nextID = move.wasDroppedOnHeading ? nil : move.destination.nextItemID
        if previousID == nil, nextID == nil { return pinnedCount }

        let first = others.firstIndex { $0.id == previousID }.map { $0 + 1 } ?? 0
        let last = others.firstIndex { $0.id == nextID } ?? others.count
        let allowed = card.isPinned ? 0...pinnedCount : pinnedCount...others.count
        let nearestAllowed = min(max(nextID == nil ? first : last, allowed.lowerBound), allowed.upperBound)
        return first <= nearestAllowed && nearestAllowed <= last ? nearestAllowed : nil
    }
}
