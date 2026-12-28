import LazyReorder

/// What can be undone and redone on a page. It keeps no data of its own: each step is told how to change the page's
/// store, whatever that is, and is handed the store when it runs.
///
/// Record only what did change something, such as the move that `apply` hands back.
struct UndoStack<Store> {
    typealias StepID = Int

    private struct Step {
        let id: StepID
        let undo: (inout Store) -> Void
        let redo: (inout Store) -> Void
    }

    private var stepsToUndo: [Step] = []
    private var stepsToRedo: [Step] = []
    private var lastStepID: StepID = 0

    var canUndo: Bool { !stepsToUndo.isEmpty }
    var canRedo: Bool { !stepsToRedo.isEmpty }

    /// A change that was just made and is no move, such as a deleted block. After it nothing is left to redo.
    @discardableResult mutating func record(undo: @escaping (inout Store) -> Void, redo: @escaping (inout Store) -> Void) -> StepID {
        lastStepID += 1
        stepsToUndo.append(Step(id: lastStepID, undo: undo, redo: redo))
        stepsToRedo = []
        return lastStepID
    }

    /// Moves that were just made, one after the other, undone and redone as one step.
    /// - Parameter apply: moves the item in the store. It gets each move to redo, and its `reversedMove` to undo.
    @discardableResult mutating func record<ItemID, GroupID>(
        _ moves: [LazyReorderMove<ItemID, GroupID>], apply: @escaping (LazyReorderMove<ItemID, GroupID>, inout Store) -> Void
    ) -> StepID? {
        guard !moves.isEmpty else { return nil }
        return record(
            undo: { store in for move in moves.reversed() { apply(move.reversedMove, &store) } },
            redo: { store in for move in moves { apply(move, &store) } }
        )
    }

    /// A move that was just made.
    @discardableResult mutating func record<ItemID, GroupID>(
        _ move: LazyReorderMove<ItemID, GroupID>, apply: @escaping (LazyReorderMove<ItemID, GroupID>, inout Store) -> Void
    ) -> StepID? {
        record([move], apply: apply)
    }

    /// Forgets a step that was taken back another way, such as a move that a failed save undid: neither undo nor redo
    /// comes to it.
    mutating func discardStep(_ stepID: StepID) {
        stepsToUndo.removeAll { $0.id == stepID }
        stepsToRedo.removeAll { $0.id == stepID }
    }

    mutating func undo(in store: inout Store) {
        guard let step = stepsToUndo.popLast() else { return }
        step.undo(&store)
        stepsToRedo.append(step)
    }

    mutating func redo(in store: inout Store) {
        guard let step = stepsToRedo.popLast() else { return }
        step.redo(&store)
        stepsToUndo.append(step)
    }
}
