import LazyReorder
import Testing
@testable import LazyReorderExamples

/// What the menu and the keys call. A drop is in `TripDragTests`.
struct TripPlannerTests {
    private func ids(_ planner: TripPlanner, _ groupID: String) -> [String] {
        planner.groups.first { $0.id == groupID }?.entries.map(\.id) ?? []
    }

    private func expectUndoAndRedo(_ planner: TripPlanner, of move: () -> Void) {
        let before = planner.groups.map(\.entries)
        move()
        let after = planner.groups.map(\.entries)
        #expect(after != before)
        planner.undo()
        #expect(planner.groups.map(\.entries) == before)
        planner.redo()
        #expect(planner.groups.map(\.entries) == after)
    }

    @Test func anEntryIsSentToADayToAnotherDayAndBackToTheGroupItCameFrom() {
        let planner = TripPlanner()
        expectUndoAndRedo(planner) { planner.send("ginjinha", toGroupID: "sunday") }
        #expect(ids(planner, "sunday") == ["ginjinha"] && planner.lastAction == "Done again.")
        expectUndoAndRedo(planner) { planner.send("ginjinha", toGroupID: "saturday") }
        #expect(ids(planner, "sunday").isEmpty && ids(planner, "saturday").contains("ginjinha"))
        expectUndoAndRedo(planner) { planner.sendBackToIdeas("ginjinha") }
        #expect(ids(planner, "food").contains("ginjinha") && !ids(planner, "saturday").contains("ginjinha"))
    }

    @Test func anEntryIsMovedAStepAndPastTheEndOfItsDayIntoTheNextOne() {
        let planner = TripPlanner()
        expectUndoAndRedo(planner) { planner.step("castle", by: 1) }
        #expect(ids(planner, "friday").prefix(4) == ["flight-in", "tarts-chiado", "sardines", "castle"])
        let last = ids(planner, "saturday").last ?? ""
        expectUndoAndRedo(planner) { planner.step(last, by: 1) }
        #expect(ids(planner, "sunday") == [last])
    }

    @Test func aStepUpPastTheStartOfADayGoesToTheEndOfTheOneBefore() {
        let planner = TripPlanner()
        planner.send("ginjinha", toGroupID: "sunday")
        expectUndoAndRedo(planner) { planner.step("ginjinha", by: -1) }
        #expect(ids(planner, "saturday").last == "ginjinha")
    }

    @Test func nothingButTheDropChangesThePlanWhileAnEntryIsHeld() {
        let planner = TripPlanner()
        planner.send("ginjinha", toGroupID: "sunday")
        let before = planner.groups
        planner.isEntryHeld = true
        planner.undo()
        planner.send("castle", toGroupID: "sunday")
        planner.step("castle", by: 1)
        planner.sendBackToIdeas("castle")
        planner.startOver()
        planner.toggle("friday")
        planner.find("ferry")
        #expect(planner.groups == before && planner.search.isEmpty)
        planner.isEntryHeld = false
        planner.undo()
        #expect(planner.groups != before)
    }

    @Test func whatIsNotAllowedMovesNothingAndSaysWhy() {
        let planner = TripPlanner(), before = planner.groups.map(\.entries)
        planner.send("tile-museum", toGroupID: "monday")
        #expect(planner.lastAction == "The tile museum is closed on Mondays. Friday has room for it.")
        planner.send("hotel", toGroupID: "sunday")
        #expect(planner.lastAction == "The hotel is booked, so it stays where it is.")
        planner.step("tarts-chiado", by: -1)
        #expect(planner.lastAction == "Nothing fits before the flight lands. It would fit at 10:35.")
        #expect(planner.groups.map(\.entries) == before && !planner.undoStack.canUndo)
    }

    @Test func aMoveOpensTheDayItWentTo() {
        let planner = TripPlanner()
        planner.toggle("friday")
        planner.send("ginjinha", toGroupID: "friday")
        #expect(planner.groups.first { $0.id == "friday" }?.isOpen == true && planner.reveal?.entryID == "ginjinha")
    }
}
