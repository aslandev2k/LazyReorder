import LazyReorder
import Testing
@testable import LazyReorderExamples

/// The rules on a small board, where each column has just the cards a rule needs.
struct KanbanRulesTests {
    private func card(_ id: String, isPinned: Bool = false, isLocked: Bool = false, blockedBy: String? = nil) -> KanbanCard {
        KanbanCard(id: id, title: id, labels: [.ledger], personName: "Mira Okafor", isPinned: isPinned, isLocked: isLocked, blockedBy: blockedBy)
    }

    private func columns(_ cards: [KanbanColumnID: [KanbanCard]]) -> [KanbanColumn] {
        KanbanColumnID.allCases.map { KanbanColumn(id: $0, cards: cards[$0] ?? []) }
    }

    /// Why a card can't come from one column into another that is empty. `nil`: it can.
    private func reason(_ card: KanbanCard, from source: KanbanColumnID, into target: KanbanColumnID) -> String? {
        let columns = columns([source: [card]])
        let move = KanbanMove(itemID: card.id, toGroupID: target, beforeItemID: nil, in: columns, items: \.cards)
        return move.flatMap { KanbanRules.refusalReason(for: card, making: $0, in: columns) }
    }

    @Test func eachColumnTakesCardsFromTheColumnsItNames() {
        let taken: [KanbanColumnID: Set<KanbanColumnID>] = [
            .backlog: [.ready, .inProgress], .ready: [.backlog, .inProgress, .review, .testing, .done],
            .inProgress: [.backlog, .ready, .review, .testing, .done], .review: [.backlog, .ready, .inProgress, .testing, .done],
            .testing: [.review], .done: [.testing],
        ]
        for target in KanbanColumnID.allCases {
            for source in KanbanColumnID.allCases where source != target {
                #expect((reason(card("A"), from: source, into: target) == nil) == taken[target]?.contains(source), "\(source) to \(target)")
            }
        }
    }

    @Test func aRefusalSaysWhatTheColumnTakes() {
        #expect(reason(card("A"), from: .ready, into: .testing) == "Testing only takes cards from Review. Move it to Review first.")
        #expect(reason(card("A"), from: .review, into: .done) == "Done only takes cards from Testing. Let it be tested first.")
        #expect(reason(card("A"), from: .review, into: .backlog) == "Backlog doesn't take cards from Review. Move it to Ready first.")
    }

    @Test func aRefusalNamesNoWayThatIsClosed() throws {
        let new = card("New")
        let columns = columns([.ready: [new], .review: ["1", "2", "3"].map { card($0) }])
        let move = try #require(KanbanMove(itemID: "New", toGroupID: .testing, beforeItemID: nil, in: columns, items: \.cards))
        #expect(KanbanRules.refusalReason(for: new, making: move, in: columns) == "Testing only takes cards from Review. Review is full, so make room there first.")
        // It could not go on to Review either.
        #expect(reason(card("A", blockedBy: "the bank"), from: .ready, into: .testing) == "It still waits for the bank. Until then it can only go back.")
    }

    @Test func aBlockedCardGoesBackAndNotOn() {
        let blocked = card("A", blockedBy: "the bank")
        #expect(reason(blocked, from: .inProgress, into: .review) == "It still waits for the bank. Until then it can only go back.")
        #expect(reason(blocked, from: .inProgress, into: .ready) == nil)
    }

    @Test func aLockedCardGoesNowhere() {
        let locked = card("A", isLocked: true)
        #expect(reason(locked, from: .backlog, into: .ready) == "This card is locked. Right-click it to unlock it first.")
        let columns = columns([.ready: [locked, card("B")]])
        let down = KanbanMove(itemID: "A", stepsForwardInGroup: 1, in: columns, items: \.cards)
        #expect(down.flatMap { KanbanRules.refusalReason(for: locked, making: $0, in: columns) } == "This card is locked. Right-click it to unlock it first.")
    }

    @Test(arguments: [KanbanColumnID.inProgress, .review, .testing])
    func aFullColumnTakesNoMoreAndLetsItsOwnCardsMove(_ columnID: KanbanColumnID) throws {
        let limit = try #require(columnID.cardLimit)
        let moved = card("New")
        let source: KanbanColumnID = columnID == .testing ? .review : .ready
        func columns(holding count: Int) -> [KanbanColumn] {
            self.columns([source: [moved], columnID: (0..<count).map { card("\($0)") }])
        }
        func reason(holding count: Int) throws -> String? {
            let move = try #require(KanbanMove(itemID: "New", toGroupID: columnID, beforeItemID: nil, in: columns(holding: count), items: \.cards))
            return KanbanRules.refusalReason(for: moved, making: move, in: columns(holding: count))
        }
        #expect(try reason(holding: limit - 1) == nil)
        #expect(try reason(holding: limit) == "\(columnID.title) is full with \(limit) cards. Move one of them on first.")

        let full = columns(holding: limit)
        let within = try #require(KanbanMove(itemID: "0", stepsForwardInGroup: 1, in: full, items: \.cards))
        #expect(KanbanRules.refusalReason(for: card("0"), making: within, in: full) == nil)
    }

    @Test func pinnedCardsStayOnTop() throws {
        let columns = columns([
            .backlog: [card("New"), card("New pinned", isPinned: true)],
            .ready: [card("P1", isPinned: true), card("P2", isPinned: true), card("A"), card("B")],
        ])
        /// Whether a card may stand before another one of Ready, or at the end.
        func reason(_ id: String, before nextID: String?) throws -> String? {
            let move = try #require(KanbanMove(itemID: id, toGroupID: .ready, beforeItemID: nextID, in: columns, items: \.cards))
            return KanbanRules.refusalReason(for: card(id, isPinned: id.contains("pinned") || id.hasPrefix("P")), making: move, in: columns)
        }
        let below = "Pinned cards stay on top. Put it right below them.", above = "This card is pinned, so it stays on top. Put it above the others."
        #expect(try ["P1", "P2", "A", "B", nil].map { try reason("New", before: $0) } == [below, below, nil, nil, nil])
        #expect(try ["P1", "P2", "A", "B", nil].map { try reason("New pinned", before: $0) } == [nil, nil, nil, above, above])
        #expect(try reason("B", before: "P2") == below && reason("P1", before: nil) == above, "within the column too")
    }

    // MARK: Among hidden cards

    /// The order of Ready after a move that is made in the list as a filter shows it.
    private func order(after move: KanbanMove?, of card: KanbanCard, in columns: [KanbanColumn]) throws -> [String]? {
        var columns = columns
        let move = try #require(move)
        guard KanbanRules.moveAmongAllCards(for: card, making: move, in: columns)?.apply(to: &columns, items: \.cards) != nil else { return nil }
        return columns.first { $0.id == .ready }?.cards.map(\.id)
    }

    @Test func aPlaceBetweenShownCardsIsOneBetweenThemAmongTheHiddenOnes() throws {
        let new = card("New"), newPinned = card("Pinned", isPinned: true)
        let all = columns([
            .backlog: [new, newPinned],
            .ready: [card("P1", isPinned: true), card("h1", isPinned: true), card("h2"), card("A"), card("h3"), card("B"), card("h4")],
        ])
        let shown = all.map { KanbanColumn(id: $0.id, cards: $0.cards.filter { !$0.id.hasPrefix("h") }) }
        func move(_ card: KanbanCard, before nextID: String?, in shown: [KanbanColumn]) -> KanbanMove? {
            KanbanMove(itemID: card.id, toGroupID: .ready, beforeItemID: nextID, in: shown, items: \.cards)
        }
        #expect(try order(after: move(new, before: "B", in: shown), of: new, in: all) == ["P1", "h1", "h2", "A", "h3", "New", "B", "h4"])
        #expect(try order(after: move(new, before: nil, in: shown), of: new, in: all) == ["P1", "h1", "h2", "A", "h3", "B", "New", "h4"])
        // Both kinds find their side of the border, though the cards at it are hidden.
        #expect(try order(after: move(new, before: "A", in: shown), of: new, in: all) == ["P1", "h1", "h2", "New", "A", "h3", "B", "h4"])
        #expect(try order(after: move(newPinned, before: "A", in: shown), of: newPinned, in: all) == ["P1", "h1", "Pinned", "h2", "A", "h3", "B", "h4"])

        let onlyPinnedShown = all.map { KanbanColumn(id: $0.id, cards: $0.cards.filter { $0.isPinned && $0.id != "h1" || $0.id == "New" }) }
        #expect(try order(after: move(new, before: nil, in: onlyPinnedShown), of: new, in: all) == ["P1", "h1", "New", "h2", "A", "h3", "B", "h4"])
        let noneShown = all.map { KanbanColumn(id: $0.id, cards: $0.id == .ready ? [] : $0.cards) }
        #expect(try order(after: move(new, before: nil, in: noneShown), of: new, in: all) == ["P1", "h1", "New", "h2", "A", "h3", "B", "h4"])
    }
}
