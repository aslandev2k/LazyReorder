import Testing
@testable import LazyReorderExamples

struct SprintWordsTests {
    @Test func daysNearByAreSaidByTheirNameAndTheOthersByTheirDate() {
        let tuesday = SprintDay(day: 10, month: 3)
        #expect(tuesday.longText == "Tuesday 10 March")
        #expect([9, 10, 11, 13, 16, 17].map { SprintDay(day: $0, month: 3).spokenText(on: tuesday) }
            == ["yesterday", "today", "tomorrow", "Friday", "Monday", "17 March"])
        #expect(SprintDay(day: 27, month: 2).spokenText(on: tuesday) == "27 February")
    }

    @Test func aSprintSaysWhenItIs() {
        var plan = SprintPlan.start
        func times() -> [String] { plan.sprints.map { SprintWords.time(of: $0, in: plan) } }
        #expect(times() == ["Finished 27 February", "This sprint, ends Friday", "Next, starts Monday", "Starts 30 March"])
        plan.setState(.completed, of: 24)
        plan.setState(.active, of: 25)
        #expect(times() == ["Finished 27 February", "Finished today", "This sprint, ends 27 March", "Next, starts 30 March"])
    }

    @Test func whatNeedsALookIsSaidAndGoesAwayWithItsCause() throws {
        var plan = SprintPlan.start
        #expect(SprintWords.overfullText(in: plan) == "Sprint 25 has 3 points too many")
        #expect(SprintWords.unestimatedText(in: plan) == "3 issues still need an estimate")
        plan.setPoints(13, of: "FT-221")
        #expect(SprintWords.overfullText(in: plan) == "Sprint 24 has 5 points too many and Sprint 25 has 3 points too many")
        plan.setPoints(5, of: "FT-221")
        try plan.apply(plan.move("FT-232", to: .sprint(26), before: nil))
        #expect(SprintWords.overfullText(in: plan) == nil)
        for (count, id) in [(2, "FT-251"), (1, "FT-256"), (0, "FT-260")] {
            plan.setPoints(1, of: id)
            let expected = [nil, "1 issue still needs an estimate", "2 issues still need an estimate"][count]
            #expect(SprintWords.unestimatedText(in: plan) == expected)
        }
    }

    @Test func theBarSaysHowMuchRoomIsLeftAndWhatItWouldBeWithTheHeldIssue() {
        var reading = SprintCapacityReading(sprintName: "Sprint 24", plannedPoints: 25, capacity: 28)
        #expect(reading.roomText == "Room for 3 more points" && reading.amountText == "25 of 28 points")
        reading.addedPoints = 2
        #expect(reading.roomText == "Sprint 24 would have room for 1 more point" && reading.amountText == "27 of 28 points")
        reading.addedPoints = 3
        #expect(reading.roomText == "Sprint 24 would be full, to the last point")
        #expect(reading.spokenText == "Sprint 24 would be full, to the last point, 28 of 28 points")
        reading.addedPoints = 8
        #expect(reading.roomText == "Sprint 24 would have 5 points too many" && reading.overrunPoints == 5)
        #expect(SprintCapacityReading(sprintName: "Sprint 26", plannedPoints: 0, capacity: 24).roomText == "Room for 24 points")
        #expect(SprintCapacityReading(sprintName: "Sprint 24", plannedPoints: 28, capacity: 28).roomText == "Full, to the last point")
        #expect(SprintCapacityReading(sprintName: "Sprint 24", plannedPoints: 29, capacity: 28).roomText == "1 point too many")
    }

    /// The bar is made of the issues: each has a piece as long as its points, cut where the capacity ends.
    @Test func theBarIsMadeOfTheIssuesAndCutWhereTheCapacityEnds() {
        let issues = [5, 4, 2, nil].enumerated().map { SprintSample.issue("\($0.offset)", in: .sprint(1), points: $0.element) }
        let pieces = SprintBarPiece.pieces(of: issues, capacity: 8)
        #expect(pieces.map(\.issue.id) == ["0", "1", "1", "2"])
        #expect(pieces.map(\.startPoints) == [0, 5, 8, 9])
        #expect(pieces.map(\.points) == [5, 3, 1, 2])
        #expect(pieces.map(\.isBeyondCapacity) == [false, false, true, true])
        #expect(SprintBarPiece.pieces(of: issues, capacity: 11).allSatisfy { !$0.isBeyondCapacity }, "just full")
    }
}
