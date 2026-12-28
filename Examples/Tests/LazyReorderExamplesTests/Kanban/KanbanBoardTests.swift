import LazyReorder
import Testing
@testable import LazyReorderExamples

/// What the menu and the keys call, with the data of the page.
struct KanbanBoardTests {
    private let board = KanbanBoard()

    private func cardIDs(_ columnID: KanbanColumnID) -> [String] {
        board.columns.first { $0.id == columnID }?.cards.map(\.id) ?? []
    }

    @Test func theBoardStartsWithinItsOwnRules() {
        let cards = board.columns.flatMap(\.cards)
        #expect((25...60).contains(cards.count) && Set(cards.map(\.id)).count == cards.count)
        for column in board.columns {
            #expect(column.cards.count <= column.id.cardLimit ?? .max, "\(column.id)")
            #expect(column.pinnedCount == column.cards.count { $0.isPinned }, "the pinned cards of \(column.id) are on top")
        }
        #expect(Set(cards.map(\.personName)) == Set(KanbanData.personNames))
    }

    @Test func theMenuMovesACardBelowThePinnedOnesAndUndoAndRedoFollow() {
        board.moveCard("PAY-168", to: .ready)
        #expect(cardIDs(.ready).prefix(3) == ["PAY-138", "PAY-168", "PAY-142"] && !cardIDs(.backlog).contains("PAY-168"))
        #expect(board.lastAction.text == "Moved “Show the exchange rate before a customer confirms” to Ready.")
        board.moveCard("PAY-168", stepsDown: 1)
        #expect(board.lastAction.text == "Moved “Show the exchange rate before a customer confirms” down in Ready.")
        #expect(cardIDs(.ready).prefix(3) == ["PAY-138", "PAY-142", "PAY-168"])

        board.undo()
        #expect(cardIDs(.ready).prefix(3) == ["PAY-138", "PAY-168", "PAY-142"])
        board.undo()
        #expect(board.columns == KanbanData.columns && !board.canUndo)
        board.redo()
        #expect(cardIDs(.ready).prefix(3) == ["PAY-138", "PAY-168", "PAY-142"])
    }

    @Test func aMoveOfTheMenuThatIsRefusedChangesNothingAndSaysWhy() {
        board.moveCard("PAY-142", to: .review)
        #expect(board.lastAction == KanbanLastAction(text: "Review is full with 3 cards. Move one of them on first.", isRefusal: true))
        board.moveCard("PAY-142", stepsDown: -1)
        #expect(board.lastAction == KanbanLastAction(text: "Pinned cards stay on top. Put it right below them.", isRefusal: true))
        #expect(board.columns == KanbanData.columns && !board.canUndo)
    }

    @Test func aPinnedCardGoesToTheEndOfThePinnedOnesAndBack() {
        board.togglePin(of: "PAY-145")
        #expect(cardIDs(.ready).prefix(3) == ["PAY-138", "PAY-145", "PAY-142"] && board.card("PAY-145")?.isPinned == true)
        board.togglePin(of: "PAY-138")
        #expect(cardIDs(.ready).prefix(3) == ["PAY-145", "PAY-138", "PAY-142"])
        board.undo()
        board.undo()
        #expect(board.columns == KanbanData.columns)
    }

    @Test func aCardIsLockedAndBlockedAndFreedAgain() {
        board.toggleLock(of: "PAY-142")
        board.moveCard("PAY-142", to: .inProgress)
        #expect(board.lastAction.isRefusal && board.columnID(of: "PAY-142") == .ready)
        board.toggleLock(of: "PAY-142")
        board.toggleBlock(of: "PAY-142")
        board.moveCard("PAY-142", to: .inProgress)
        #expect(board.lastAction.isRefusal && board.columnID(of: "PAY-142") == .ready)
        board.moveCard("PAY-142", to: .backlog)
        #expect(board.columnID(of: "PAY-142") == .backlog)
        board.moveCard("PAY-142", to: .ready)
        board.toggleBlock(of: "PAY-142")
        board.moveCard("PAY-142", to: .inProgress)
        #expect(board.columnID(of: "PAY-142") == .inProgress)
    }

    @Test func aLockedCardIsNotPinnedAsThatWouldMoveIt() {
        board.togglePin(of: "PAY-133")
        #expect(board.columns == KanbanData.columns && !board.canUndo)
        #expect(board.lastAction == KanbanLastAction(text: "This card is locked. Right-click it to unlock it first.", isRefusal: true))
    }

    @Test func aKeyMovesNoCardThatIsHidden() {
        board.select("PAY-142")
        board.shownPersonNames = ["Ada Lindqvist"]
        board.moveSelectedCard(columnsForward: 1)
        board.moveSelectedCard(stepsDown: 1)
        #expect(board.columns == KanbanData.columns && board.lastAction.isRefusal)
        board.clearFilter()
        board.toggleFold(of: .ready)
        board.moveSelectedCard(columnsForward: 1)
        #expect(board.columns == KanbanData.columns)
        board.toggleFold(of: .ready)
        board.moveSelectedCard(columnsForward: 1)
        #expect(board.columnID(of: "PAY-142") == .inProgress)
    }

    @Test func theFilterLooksAtTitleKeyPersonAndLabel() {
        func shown() -> Set<String> { Set(board.shownColumns.flatMap(\.cards).map(\.id)) }
        board.search = "refund"
        #expect(shown() == ["PAY-151", "PAY-142", "PAY-104"])
        board.search = "pay-14"
        #expect(shown() == ["PAY-148", "PAY-144", "PAY-142", "PAY-145", "PAY-147"])
        board.shownPersonNames = ["Mira Okafor", "Priya Nair"]
        #expect(shown() == ["PAY-148", "PAY-142", "PAY-145"])
        board.shownLabels = [.fraud]
        #expect(shown() == ["PAY-145"])
        board.clearFilter()
        #expect(board.shownColumns == board.columns && !board.isFiltered)
    }

    @Test func aStepOfTheKeysIsOneAmongTheShownCards() {
        board.shownPersonNames = ["Ada Lindqvist"]
        // Shown in Backlog: PAY-168, PAY-159, PAY-144.
        board.select("PAY-168")
        board.moveSelectedCard(stepsDown: 1)
        #expect(cardIDs(.backlog).suffix(4) == ["PAY-148", "PAY-168", "PAY-144", "PAY-139"], "right before the next one shown")
    }

    @Test func inANarrowWindowTheIdeasForLaterAreFoldedUntilTheyAreAskedFor() {
        #expect(board.foldedColumnIDs == [.done])
        board.isNarrow = true
        #expect(board.foldedColumnIDs == [.backlog, .done])
        board.toggleFold(of: .backlog)
        #expect(board.foldedColumnIDs == [.done])
        board.isNarrow = false
        #expect(board.foldedColumnIDs == [.done], "what was asked for stays in a wider window")
    }

    @Test func aReadOnlyBoardChangesNothing() {
        board.moveCard("PAY-168", to: .ready)
        let columns = board.columns
        board.toggleReadOnly()
        board.moveCard("PAY-166", to: .ready)
        board.togglePin(of: "PAY-166")
        board.undo()
        board.startOver()
        #expect(board.columns == columns && board.lastAction.isRefusal && !board.canUndo)
        board.toggleReadOnly()
        board.undo()
        #expect(board.columns == KanbanData.columns)
    }

    @Test func startingOverIsAStepThatCanBeUndone() {
        board.moveCard("PAY-168", to: .ready)
        let moved = board.columns
        board.startOver()
        #expect(board.columns == KanbanData.columns)
        board.undo()
        #expect(board.columns == moved)
    }
}
