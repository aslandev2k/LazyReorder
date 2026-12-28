import LazyReorder
import Testing
@testable import LazyReorderExamples

struct UndoStackTests {
    private struct Card: Identifiable, Equatable { let id: Int }

    private func move(_ id: Int, before next: Int?, in cards: inout [Card]) throws -> LazyReorderMove<Int, LazyReorderSingleGroup> {
        try #require(LazyReorderMove(itemID: id, beforeItemID: next, in: cards)?.apply(to: &cards))
    }

    private func record(_ moves: [LazyReorderMove<Int, LazyReorderSingleGroup>], in undoStack: inout UndoStack<[Card]>) {
        undoStack.record(moves) { move, cards in _ = move.apply(to: &cards) }
    }

    @Test func aMoveIsUndoneAndRedone() throws {
        var cards = (1...3).map(Card.init), undoStack = UndoStack<[Card]>()
        let made = try move(3, before: 1, in: &cards)
        undoStack.record(made) { move, cards in _ = move.apply(to: &cards) }
        #expect(undoStack.canUndo && !undoStack.canRedo)
        undoStack.undo(in: &cards)
        #expect(cards.map(\.id) == [1, 2, 3] && !undoStack.canUndo && undoStack.canRedo)
        undoStack.redo(in: &cards)
        #expect(cards.map(\.id) == [3, 1, 2] && undoStack.canUndo && !undoStack.canRedo)
    }

    @Test func severalMovesAreOneStep() throws {
        var cards = (1...4).map(Card.init), undoStack = UndoStack<[Card]>()
        // The second one rests on the first: undone in the other order it would not come back.
        let moves = [try move(4, before: 1, in: &cards), try move(3, before: 4, in: &cards)]
        record(moves, in: &undoStack)
        undoStack.undo(in: &cards)
        #expect(cards.map(\.id) == [1, 2, 3, 4] && !undoStack.canUndo)
        undoStack.redo(in: &cards)
        #expect(cards.map(\.id) == [3, 4, 1, 2])
    }

    @Test func aChangeThatIsNoMoveIsUndoneInItsTurn() throws {
        var cards = (1...3).map(Card.init), undoStack = UndoStack<[Card]>()
        record([try move(1, before: nil, in: &cards)], in: &undoStack)
        cards.removeFirst()
        undoStack.record(undo: { $0.insert(Card(id: 2), at: 0) }, redo: { $0.removeFirst() })
        undoStack.undo(in: &cards)
        #expect(cards.map(\.id) == [2, 3, 1])
        undoStack.undo(in: &cards)
        #expect(cards.map(\.id) == [1, 2, 3])
    }

    @Test func aStepThatWasTakenBackAnotherWayIsForgotten() throws {
        var cards = (1...3).map(Card.init), undoStack = UndoStack<[Card]>()
        let first = try move(3, before: 1, in: &cards)
        let firstStepID = try #require(undoStack.record(first) { move, cards in _ = move.apply(to: &cards) })
        let second = try move(2, before: 3, in: &cards)
        undoStack.record(second) { move, cards in _ = move.apply(to: &cards) }
        // As a save that failed does: the older move is taken back, under the newer one.
        _ = first.reversedMove.apply(to: &cards)
        undoStack.discardStep(firstStepID)
        undoStack.undo(in: &cards)
        #expect(!undoStack.canUndo && undoStack.canRedo)
        undoStack.redo(in: &cards)
        undoStack.undo(in: &cards)
        let stepID = undoStack.record(undo: { _ in }, redo: { _ in })
        undoStack.undo(in: &cards)
        undoStack.discardStep(stepID)
        #expect(!undoStack.canRedo && !undoStack.canUndo)
    }

    @Test func aNewStepLeavesNothingToRedoAndNoMovesAreNoStep() throws {
        var cards = (1...3).map(Card.init), undoStack = UndoStack<[Card]>()
        record([], in: &undoStack)
        #expect(!undoStack.canUndo)
        undoStack.undo(in: &cards)
        undoStack.redo(in: &cards)
        #expect(cards.map(\.id) == [1, 2, 3] && !undoStack.canUndo && !undoStack.canRedo)
        record([try move(1, before: nil, in: &cards)], in: &undoStack)
        undoStack.undo(in: &cards)
        record([try move(2, before: 1, in: &cards)], in: &undoStack)
        #expect(!undoStack.canRedo)
    }
}
