import LazyReorder

typealias KanbanMove = LazyReorderMove<KanbanCard.ID, KanbanColumnID>

/// What a card may do on the board. The drag, the menu and the keys all ask here. Each rule gives back `nil`, or the
/// reason in two sentences for the person who holds the card: why not, and what would work.
enum KanbanRules {
    /// The whole rule: whether this card may make this move.
    /// - Parameters:
    ///   - move: as the list shows it. With a filter on, its neighbours are the shown cards.
    ///   - columns: all cards, the hidden ones too.
    static func refusalReason(for card: KanbanCard, making move: KanbanMove, in columns: [KanbanColumn]) -> String? {
        if let reason = refusalReason(for: card, from: move.source.groupID, into: move.destination.groupID, in: columns) { return reason }
        guard index(for: card, making: move, in: columns) == nil else { return nil }
        return card.isPinned ? "This card is pinned, so it stays on top. Put it above the others." : "Pinned cards stay on top. Put it right below them."
    }

    /// Whether the column takes the card at all, at one place or another.
    static func refusalReason(
        for card: KanbanCard, from sourceID: KanbanColumnID, into columnID: KanbanColumnID, in columns: [KanbanColumn]
    ) -> String? {
        func isFull(_ id: KanbanColumnID) -> Bool {
            guard let limit = id.cardLimit, let column = columns.first(where: { $0.id == id }) else { return false }
            return column.cards.count >= limit
        }
        if let reason = refusalReason(for: card, from: sourceID, into: columnID) {
            // The way there is to work, not only to be right.
            let isWayFull = columnID == .testing && lockReason(for: card) == nil && !card.isBlocked && isFull(.review)
            return isWayFull ? "Testing only takes cards from Review. Review is full, so make room there first." : reason
        }
        guard columnID != sourceID, let limit = columnID.cardLimit, isFull(columnID) else { return nil }
        return "\(columnID.title) is full with \(limit) cards. Move one of them on first."
    }

    /// What can be said without a look at the other cards, so that the menu of a card can be built from the card alone.
    static func refusalReason(for card: KanbanCard, from sourceID: KanbanColumnID, into columnID: KanbanColumnID) -> String? {
        if let reason = lockReason(for: card) { return reason }
        guard columnID != sourceID else { return nil }
        if let blockedBy = card.blockedBy, columnID > sourceID { return "It still waits for \(blockedBy). Until then it can only go back." }
        guard columnID.sourceColumnIDs.contains(sourceID) else {
            return switch columnID {
            case .testing: "Testing only takes cards from Review. Move it to Review first."
            case .done: "Done only takes cards from Testing. Let it be tested first."
            default: "Backlog doesn't take cards from \(sourceID.title). Move it to Ready first."
            }
        }
        return nil
    }

    static func lockReason(for card: KanbanCard) -> String? { card.isLocked ? "This card is locked. Right-click it to unlock it first." : nil }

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
