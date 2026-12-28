import LazyReorder
import Testing
@testable import LazyReorderExamples

struct SprintRuleTests {
    private let plan = SprintSample.plan

    private func reason(_ issueID: SprintIssue.ID, to groupID: SprintGroupID, before nextIssueID: SprintIssue.ID? = nil) throws -> String? {
        SprintRule.refusalReason(for: try plan.move(issueID, to: groupID, before: nextIssueID), in: plan)
    }

    @Test func aCompletedSprintGivesAndTakesNothing() throws {
        #expect(try reason("C", to: .sprint(1)) == "Sprint 1 is complete and takes nothing more")
        #expect(try reason("Old", to: .sprint(3)) == "Sprint 1 is complete, Old stays in it")
        #expect(try reason("Old", to: .backlog(.offline)) != nil)
    }

    @Test func aDoneIssueStaysInItsSprintAndOthersMovePastIt() throws {
        #expect(try reason("Done", to: .sprint(3)) == "Done is done and stays in Sprint 2")
        #expect(try reason("Open", to: .sprint(2), before: "Done") == nil, "nobody waits for a done issue")
    }

    @Test func theActiveSprintTakesNothingOverItsCapacity() throws {
        #expect(try reason("Large", to: .sprint(2)) == "Room for 3 pt in Sprint 2, Large has 8")
        #expect(try reason("A", to: .sprint(2)) == nil, "3 points into room for 3")
        #expect(try reason("Open", to: .sprint(2), before: "Done") == nil, "its own issues move in it, full or not")
    }

    @Test func aPlannedSprintTakesMoreThanItsCapacity() throws {
        #expect(try reason("Large", to: .sprint(3)) == nil)
    }

    @Test func anIssueWithoutPointsGoesIntoNoSprint() throws {
        for sprintID in [2, 3, 4] { #expect(try reason("Unknown", to: .sprint(sprintID)) == "Estimate Unknown first") }
        #expect(try reason("Unknown", to: .backlog(.offline), before: "C") == nil, "within the backlog it moves")
    }

    @Test func anIssueNeverStandsBeforeOneItWaitsFor() throws {
        // In one sprint, from both sides.
        #expect(try reason("B", to: .sprint(3), before: "A") == "B waits for A: below it only")
        #expect(try reason("A", to: .sprint(3)) == "B waits for A: above it only")
        #expect(try reason("B", to: .sprint(3), before: "Between") == nil)
        #expect(try reason("A", to: .sprint(3), before: "B") == nil)
        // From sprint to sprint.
        #expect(try reason("B", to: .sprint(2)) == "B waits for A in Sprint 3")
        #expect(try reason("A", to: .sprint(4)) == "B in Sprint 3 waits for A")
        #expect(try reason("B", to: .sprint(4)) == nil)
        #expect(try reason("A", to: .sprint(2)) == nil)
        // The backlog comes after all sprints.
        #expect(try reason("D", to: .sprint(3)) == "D waits for C in the backlog")
        #expect(try reason("A", to: .backlog(.offline)) == "B in Sprint 3 waits for A")
        #expect(try reason("C", to: .sprint(4)) == nil)
        #expect(try reason("B", to: .backlog(.offline)) == nil)
        #expect(try reason("D", to: .backlog(.offline), before: "C") == "D waits for C: below it only")
    }

    @Test func inTheBacklogAnIssueStaysInItsEpic() throws {
        #expect(try reason("Refund", to: .backlog(.offline)) == "Refund belongs to Refunds")
        #expect(try reason("Refund", to: .sprint(3)) == nil)
        #expect(try reason("Open", to: .backlog(.offline)) == nil, "back from the active sprint")
    }

    // MARK: The nearest place, for the menu and the keys

    @Test func aMenuFindsTheNearestPlaceThatIsAllowed() throws {
        // A goes to the end of sprint 3 after a while in sprint 4, but B waits there: the place above B.
        var plan = plan
        try plan.apply(plan.move("A", to: .sprint(2), before: nil))
        let move = try SprintRule.moveToNearestAllowedPlace(of: "A", to: .sprint(3), from: .bottom, in: plan).get()
        #expect(move.destination.nextItemID == "B")
        // From the top of the backlog down, D comes after C.
        try plan.apply(plan.move("C", to: .sprint(4), before: nil))
        try plan.apply(plan.move("D", to: .sprint(4), before: nil))
        try plan.apply(plan.move("D", to: .backlog(.offline), before: nil))
        try plan.apply(plan.move("C", to: .backlog(.offline), before: "Large"))
        #expect(try SprintRule.moveToNearestAllowedPlace(of: "D", to: .backlog(.offline), from: .top, in: plan).get().destination.previousItemID == "C")
    }

    @Test func aMenuSaysWhyThereIsNoPlace() {
        let result = SprintRule.moveToNearestAllowedPlace(of: "Large", to: .sprint(2), from: .bottom, in: plan)
        #expect(result == .failure(SprintRefusal(reason: "Room for 3 pt in Sprint 2, Large has 8")))
    }

    @Test func aMenuLeavesAnIssueThatIsAtTheNearestPlaceAlready() {
        let atTheTop = SprintRule.moveToNearestAllowedPlace(of: "C", to: .backlog(.offline), from: .top, in: plan)
        #expect(atTheTop == .failure(SprintRefusal(reason: "C is there already")), "it does not go down")
        let belowItsFirst = SprintRule.moveToNearestAllowedPlace(of: "D", to: .backlog(.offline), from: .top, in: plan)
        #expect(belowItsFirst == .failure(SprintRefusal(reason: "D waits for C: below it only")))
    }

    @Test func completingASprintMovesItsOpenIssuesToTheTopOfTheNextOne() throws {
        var plan = plan
        try plan.apply(plan.move("Between", to: .sprint(2), before: "Open"))
        let moves = SprintRule.movesCompletingSprint(2, nextSprintID: 3, in: plan)
        for move in moves { plan.apply(move) }
        #expect(plan.ids(in: .sprint(2)) == ["Done"])
        #expect(plan.ids(in: .sprint(3)) == ["Between", "Open", "A", "B"], "in their order, before what was planned")
    }
}
