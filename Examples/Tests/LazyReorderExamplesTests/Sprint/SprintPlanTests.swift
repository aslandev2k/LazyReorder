import LazyReorder
import Testing
@testable import LazyReorderExamples

/// A small plan for the rules: sprint 1 is complete, 2 active with room for 3 points, 3 and 4 planned.
///
/// B waits for A, both in sprint 3. D waits for C, both in the backlog. Done waits for nobody, and Open waits for it.
enum SprintSample {
    static func issue(
        _ id: String, in groupID: SprintGroupID, points: Int? = 2, epic: SprintEpic = .offline, isDone: Bool = false, waitsFor: [String] = []
    ) -> SprintIssue {
        SprintIssue(
            id: id, title: id, kind: .feature, epic: epic, priority: 1, person: "Ines Moreau", points: points, isDone: isDone,
            waitsForIssueIDs: waitsFor, groupID: groupID, rank: 0
        )
    }

    static let noRoomForLarge = "Sprint 2 has room for 3 points, and this one has 8. Move something out first, or choose a later sprint."

    static let plan: SprintPlan = {
        let issues = [
            issue("Old", in: .sprint(1), isDone: true),
            issue("Done", in: .sprint(2), points: 5, isDone: true),
            issue("Open", in: .sprint(2), points: 2, waitsFor: ["Done"]),
            issue("A", in: .sprint(3), points: 3), issue("Between", in: .sprint(3), points: 1), issue("B", in: .sprint(3), waitsFor: ["A"]),
            issue("C", in: .backlog(.offline)), issue("D", in: .backlog(.offline), waitsFor: ["C"]),
            issue("Large", in: .backlog(.offline), points: 8), issue("Unknown", in: .backlog(.offline), points: nil),
            issue("Refund", in: .backlog(.refunds), epic: .refunds),
        ]
        return SprintPlan(
            sprints: [
                Sprint(id: 1, firstDay: .today, lastDay: .today, capacity: 10, state: .completed), Sprint(id: 2, firstDay: .today, lastDay: .today, capacity: 10, state: .active),
                Sprint(id: 3, firstDay: .today, lastDay: .today, capacity: 8, state: .planned), Sprint(id: 4, firstDay: .today, lastDay: .today, capacity: 8, state: .planned),
            ],
            issues: issues.enumerated().map { index, issue in
                var issue = issue
                issue.rank = Double(index)
                return issue
            }
        )
    }()
}

extension SprintPlan {
    func ids(in groupID: SprintGroupID) -> [SprintIssue.ID] { group(groupID)?.issues.map(\.id) ?? [] }

    /// A move as a drop would tell of it.
    func move(_ issueID: SprintIssue.ID, to groupID: SprintGroupID, before nextIssueID: SprintIssue.ID?) throws -> SprintMove {
        try #require(SprintMove(itemID: issueID, toGroupID: groupID, beforeItemID: nextIssueID, in: groups, items: \.issues))
    }
}

struct SprintPlanTests {
    @Test func aMoveWritesOnlyTheRankAndTheGroupOfTheMovedIssue() throws {
        var plan = SprintSample.plan
        try plan.apply(plan.move("Large", to: .sprint(3), before: "Between"))
        #expect(plan.ids(in: .sprint(3)) == ["A", "Large", "Between", "B"])
        #expect(plan.ids(in: .backlog(.offline)) == ["C", "D", "Unknown"])
        let changed = SprintSample.plan.groups.flatMap(\.issues).filter { plan.issue($0.id) != $0 }
        #expect(changed.map(\.id) == ["Large"])
        let ranks = ["A", "Large", "Between"].compactMap { plan.issue($0)?.rank }
        #expect(ranks.count == 3 && ranks == ranks.sorted() && Set(ranks).count == 3)
    }

    @Test func theReversedMovePutsTheIssueBack() throws {
        var plan = SprintSample.plan
        let applied = try plan.apply(plan.move("A", to: .sprint(4), before: nil))
        let made = try #require(applied)
        #expect(plan.ids(in: .sprint(4)) == ["A"])
        let madeAgain = plan.apply(made)
        #expect(madeAgain == nil, "it is there already: nothing to do, and nothing to undo")
        plan.apply(made.reversedMove)
        #expect(plan.ids(in: .sprint(3)) == ["A", "Between", "B"])
        #expect(plan.ids(in: .sprint(4)) == [])
    }

    /// Two issues that swap in one gap halve it each time, so its ranks run out more than once.
    @Test func theOrderIsRightAfterManyMovesIntoOneGap() throws {
        var plan = SprintSample.plan
        var gapsWithNoRoom = 0
        for index in 0..<200 {
            let (moved, other) = index.isMultiple(of: 2) ? ("Large", "Refund") : ("Refund", "Large")
            let next = index == 0 ? "Between" : other
            let previousRank = plan.issue("A").map(\.rank)
            if SprintPlan.rank(between: previousRank, and: plan.issue(next)?.rank) == nil { gapsWithNoRoom += 1 }
            try plan.apply(plan.move(moved, to: .sprint(3), before: next))
            let expected = index == 0 ? ["A", "Large", "Between", "B"] : ["A", moved, other, "Between", "B"]
            #expect(plan.ids(in: .sprint(3)) == expected, "after move \(index)")
        }
        #expect(gapsWithNoRoom > 0, "the ranks did run out, so the group was numbered anew")
    }

    @Test func thereIsARankBetweenTwoOthersUntilADoubleHasNone() {
        #expect(SprintPlan.rank(between: nil, and: nil) == 0)
        #expect(SprintPlan.rank(between: 4, and: nil) == 5)
        #expect(SprintPlan.rank(between: nil, and: 4) == 3)
        #expect(SprintPlan.rank(between: 1, and: 2) == 1.5)
        #expect(SprintPlan.rank(between: 1, and: 1.0.nextUp) == nil)
    }

    @Test func aCardSaysWithTheTitleWhatItWaitsForWhereverThatIs() throws {
        var plan = SprintSample.plan
        #expect(SprintWords.waitingText(for: "B", in: plan) == "Waits for “A”")
        #expect(SprintWords.waitingText(for: "A", in: plan) == nil && SprintWords.waitingText(for: "Between", in: plan) == nil)
        #expect(SprintWords.waitingText(for: "Open", in: plan) == nil, "what it waited for is done")
        try plan.apply(plan.move("B", to: .sprint(4), before: nil))
        #expect(SprintWords.waitingText(for: "B", in: plan) == "Waits for “A”", "in two sprints too")
    }

    @Test func aCardThatWaitsForSeveralNamesThemAll() {
        let issues = [
            SprintSample.issue("1", in: .sprint(1)), SprintSample.issue("2", in: .sprint(1)), SprintSample.issue("3", in: .sprint(1), isDone: true),
            SprintSample.issue("4", in: .sprint(1), waitsFor: ["1", "2", "3"]),
        ]
        let plan = SprintPlan(sprints: [Sprint(id: 1, firstDay: .today, lastDay: .today, capacity: 8, state: .planned)], issues: issues)
        #expect(SprintWords.waitingText(for: "4", in: plan) == "Waits for “1” and “2”")
    }

    @Test func theLoadOfAPersonIsWhatIsOpenInTheSprints() {
        let loads = SprintPlan.start.loads(of: SprintPlan.team)
        #expect(loads.map(\.firstName) == ["Ines", "Sam", "Tomasz", "Priya", "Aiko", "Jonas"])
        #expect(loads.map(\.points) == [13, 10, 8, 7, 5, 2], "not what is done, and not the backlog")
        let people = Set(SprintPlan.start.groups.flatMap(\.issues).map(\.person))
        #expect(people == Set(SprintPlan.team), "nobody is missing")
    }

    @Test func thePlanAtTheStartKeepsItsOwnRules() {
        let plan = SprintPlan.start
        let issues = plan.groups.flatMap(\.issues)
        #expect(issues.count == 42 && Set(issues.map(\.id)).count == 42)
        let known = Set(issues.map(\.id))
        #expect(issues.allSatisfy { $0.waitsForIssueIDs.allSatisfy(known.contains) })
        for group in plan.groups {
            guard !group.id.isBacklog else { continue }
            #expect(group.issues.allSatisfy { $0.points != nil }, "each issue in a sprint has points")
        }
        for pair in plan.waitingPairs {
            let order = issues.map(\.id)
            let first = order.firstIndex(of: pair.firstIssueID) ?? 0, waiting = order.firstIndex(of: pair.waitingIssueID) ?? 0
            #expect(first < waiting, "\(pair.waitingIssueID) stands after \(pair.firstIssueID)")
        }
        let active = plan.group(.sprint(24))?.points ?? 0
        #expect(active == 25)
    }
}
