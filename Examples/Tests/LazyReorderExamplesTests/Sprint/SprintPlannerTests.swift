import LazyReorder
import Testing
@testable import LazyReorderExamples

struct SprintPlannerTests {
    enum Way: CaseIterable {
        case menuToSprint, menuToBacklog, keyToNextSprint, keyToSprintBefore, keyFromBacklog, keyUp
    }

    /// Each way to move an issue without a drag, from the plan at the start.
    @Test(arguments: Way.allCases) func aMoveWithoutADragCanBeUndoneAndRedone(way: Way) {
        let planner = SprintPlanner()
        let (issueID, groupID): (SprintIssue.ID, SprintGroupID)
        switch way {
        case .menuToSprint:
            (issueID, groupID) = ("FT-252", .sprint(26))
            planner.move(issueID, to: groupID, from: .bottom)
        case .menuToBacklog:
            (issueID, groupID) = ("FT-232", .backlog(.timetables))
            planner.moveToBacklog(issueID)
        case .keyToNextSprint:
            (issueID, groupID) = ("FT-232", .sprint(26))
            planner.moveToNextGroup(issueID, isLater: true)
        case .keyToSprintBefore:
            (issueID, groupID) = ("FT-234", .sprint(24))
            planner.moveToNextGroup(issueID, isLater: false)
        case .keyFromBacklog:
            (issueID, groupID) = ("FT-263", .sprint(26))
            planner.moveToNextGroup(issueID, isLater: false)
        case .keyUp:
            (issueID, groupID) = ("FT-227", .sprint(25))
            planner.move(issueID, stepsForwardInGroup: -1)
        }
        let moved = planner.plan.groups.map { $0.issues.map(\.id) }
        #expect(planner.plan.issue(issueID)?.groupID == groupID)
        #expect(moved != SprintPlan.start.groups.map { $0.issues.map(\.id) })
        planner.undo()
        #expect(planner.plan.groups.map { $0.issues.map(\.id) } == SprintPlan.start.groups.map { $0.issues.map(\.id) })
        planner.redo()
        #expect(planner.plan.groups.map { $0.issues.map(\.id) } == moved)
        #expect(planner.revisions.currentLetter == "A" && planner.revisions.all.count == 1)
    }

    @Test func aRefusedMoveChangesNothingAndSaysWhy() {
        let planner = SprintPlanner()
        planner.move("FT-250", to: .sprint(24), from: .bottom)
        #expect(planner.note == SprintNote(text: "Room for 3 pt in Sprint 24, FT-250 has 5", isRefusal: true))
        planner.move("FT-226", stepsForwardInGroup: -2)
        #expect(planner.note == SprintNote(text: "FT-226 waits for FT-224: below it only", isRefusal: true))
        #expect(planner.plan == .start && !planner.canUndo)
    }

    @Test func completingASprintIsOneStepToUndo() {
        let planner = SprintPlanner()
        planner.completeActiveSprint()
        #expect(planner.plan.sprints.map(\.state) == [.completed, .completed, .active, .planned])
        #expect(planner.plan.ids(in: .sprint(24)) == ["FT-212", "FT-214"])
        #expect(planner.plan.ids(in: .sprint(25)).prefix(4) == ["FT-218", "FT-221", "FT-219", "FT-224"])
        let completed = planner.plan
        planner.undo()
        #expect(planner.plan.sprints == SprintPlan.start.sprints && !planner.canUndo)
        #expect(planner.openGroupIDs.contains(.sprint(24)), "the issues that came back are seen")
        #expect(planner.plan.groups.map { $0.issues.map(\.id) } == SprintPlan.start.groups.map { $0.issues.map(\.id) })
        planner.redo()
        #expect(planner.openGroupIDs.contains(.sprint(25)) && !planner.openGroupIDs.contains(.sprint(24)))
        #expect(planner.plan.sprints == completed.sprints && planner.plan.ids(in: .sprint(25)) == completed.ids(in: .sprint(25)))
    }

    @Test func theLastSprintCannotBeCompleted() {
        let planner = SprintPlanner()
        planner.completeActiveSprint()
        planner.completeActiveSprint()
        #expect(planner.sprintToComplete == nil)
        let plan = planner.plan
        planner.completeActiveSprint()
        #expect(planner.plan == plan)
    }

    @Test func pointsAreChangedAndUndoneButNotOfADoneIssue() {
        let planner = SprintPlanner()
        planner.setPoints(5, of: "FT-251")
        #expect(planner.plan.issue("FT-251")?.points == 5)
        planner.undo()
        #expect(planner.plan.issue("FT-251")?.points == nil && planner.plan.issue("FT-251") != nil)
        planner.setPoints(1, of: "FT-212")
        #expect(planner.plan.issue("FT-212")?.points == 8 && !planner.canUndo)
    }

    @Test func aChangeAfterAnUndoTakesTheRevisionsThatWereUndoneAway() {
        let planner = SprintPlanner()
        planner.setPoints(5, of: "FT-251")
        planner.setPoints(8, of: "FT-251")
        planner.undo()
        #expect(planner.revisions.all.count == 2 && planner.revisions.currentLetter == "A")
        planner.setPoints(1, of: "FT-256")
        #expect(planner.revisions.all.map(\.change) == ["FT-251 estimated at 5 pt", "FT-256 estimated at 1 pt"])
        #expect(planner.revisions.currentLetter == "B" && !planner.canRedo)
    }

    @Test func theLettersOfTheRevisionsLeaveOutThoseReadAsOthers() {
        #expect((0..<10).map(SprintRevisions.letter(at:)).joined() == "ABCDEFGHJK")
        #expect(SprintRevisions.letter(at: 19) == "Y" && SprintRevisions.letter(at: 20) == "AA" && SprintRevisions.letter(at: 40) == "BA")
    }

    @Test func theMeasureSaysWhatThePointsWouldBe() {
        var reading = SprintCapacityReading(plannedPoints: 25, capacity: 28)
        #expect(reading.text == "25 / 28 pt" && reading.remainderText == "3 free")
        reading.addedPoints = 3
        #expect(reading.text == "25 + 3 = 28 / 28 pt" && reading.remainderText == "full")
        reading.addedPoints = 8
        #expect(reading.text == "25 + 8 = 33 / 28 pt" && reading.remainderText == "5 over" && reading.overrunPoints == 5)
    }

    @Test func searchFindsByKeyTitleAndPersonAndGoesFromOneToTheNext() {
        let planner = SprintPlanner()
        planner.searchText = "priya"
        #expect(planner.foundIssueIDs == ["FT-207", "FT-229", "FT-234", "FT-263", "FT-255", "FT-261", "FT-262"])
        planner.selectNextFound()
        #expect(planner.selectedIssueID == "FT-207" && planner.openGroupIDs.contains(.sprint(23)), "its closed sprint opens")
        planner.selectNextFound()
        #expect(planner.selectedIssueID == "FT-229")
        planner.searchText = "nothing like it"
        planner.selectNextFound()
        #expect(planner.foundIssueIDs.isEmpty && planner.selectedIssueID == "FT-229")
    }
}
