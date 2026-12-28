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
        #expect(planner.changeLog.standingCount == 1 && planner.changeLog.all.count == 1)
    }

    @Test func aRefusedMoveChangesNothingAndSaysWhy() {
        let planner = SprintPlanner()
        planner.move("FT-250", to: .sprint(24), from: .bottom)
        #expect(planner.note == SprintNote(
            text: "Nothing moved. Sprint 24 has room for 3 points, and this one has 5. Move something out first, or choose a later sprint.",
            kind: .refusal
        ))
        planner.move("FT-226", stepsForwardInGroup: -2)
        #expect(planner.note == SprintNote(
            text: "Nothing moved. This one waits for “Sign tickets, so that a copy is noticed”. Drop it below that one.", kind: .refusal
        ))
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

    @Test func aChangeAfterAnUndoTakesTheChangesThatWereUndoneAway() {
        let planner = SprintPlanner()
        planner.setPoints(5, of: "FT-251")
        planner.setPoints(8, of: "FT-251")
        planner.undo()
        #expect(planner.changeLog.all.count == 2 && planner.changeLog.standingCount == 1)
        planner.setPoints(1, of: "FT-256")
        #expect(planner.changeLog.all.map(\.doneText) == [
            "Estimated “Sales report for the harbour office” at 5 points.", "Estimated “Let a spare scanner take over” at 1 point.",
        ])
        #expect(planner.changeLog.standingCount == 2 && !planner.canRedo)
    }

    @Test func eachChangeIsSaidInASentenceAndSoIsItsUndo() {
        let planner = SprintPlanner()
        #expect(planner.note.kind == .hint)
        planner.move("FT-232", to: .sprint(26), from: .bottom)
        #expect(planner.note == SprintNote(text: "Moved “Timetable in four languages” to Sprint 26.", kind: .done))
        planner.undo()
        #expect(planner.note.text == "“Timetable in four languages” is back in Sprint 25.")
        planner.redo()
        #expect(planner.note.text == "Moved “Timetable in four languages” to Sprint 26.")
        planner.moveToBacklog("FT-232")
        #expect(planner.note.text == "Moved “Timetable in four languages” to Timetables in the backlog.")
        planner.move("FT-227", stepsForwardInGroup: -1)
        #expect(planner.note.text == "Moved “Show delays on the pier displays” within Sprint 25.")
        planner.move("FT-252", to: .sprint(25), from: .bottom)
        #expect(planner.note.text == "Moved “Crash at start when the disk is full” to Sprint 25. It now has 1 point too many.")
        planner.setPoints(nil, of: "FT-246")
        planner.undo()
        #expect(planner.note.text == "“Delete tickets after 90 days” has 3 points again.")
        planner.completeActiveSprint()
        #expect(planner.note.text == "Sprint 24 is finished. 3 issues went on to Sprint 25.")
        planner.undo()
        #expect(planner.note.text == "Sprint 24 is open again, as it was.")
    }

    @Test func anIssueClickedInTheBarOfAClosedSprintIsShownInIt() {
        let planner = SprintPlanner()
        #expect(!planner.openGroupIDs.contains(.sprint(24)))
        planner.showIssue("FT-221")
        #expect(planner.openGroupIDs.contains(.sprint(24)) && planner.selectedIssueID == "FT-221" && planner.rowToShow?.issueID == "FT-221")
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
