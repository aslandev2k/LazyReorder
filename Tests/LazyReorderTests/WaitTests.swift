import Testing

/// The waits that the other tests are made of.
struct WaitTests {
    @Test func aWaitThatEndsInVainSaysWhatWasMissing() async throws {
        var reported: [String] = []
        turnUntil("a row that never comes", limit: .zero, reportFailure: { message, _ in reported.append("\(message)") }, snapshot: { 0 }, condition: { false }, turn: {})
        try #require(reported.count == 1)
        #expect(reported[0].contains("a row that never comes"))
        reported = []
        try await sleepUntil("a pulse that never comes", interval: .zero, limit: .zero, reportFailure: { message, _ in reported.append("\(message)") }, snapshot: { 0 }, condition: { false })
        try #require(reported.count == 1)
        #expect(reported[0].contains("a pulse that never comes"))
    }

    @Test func aListThatDoesNotStandStillIsAFailure() throws {
        var moved = 0, reported: [String] = []
        turnUntil("a row that is there", stillTurns: 2, limit: .zero, reportFailure: { message, _ in reported.append("\(message)") }, snapshot: { moved }, condition: { true }, turn: { moved += 1 })
        try #require(reported.count == 1)
        #expect(reported[0].contains("did not stand still"))
    }

    @Test func aWaitLastsUntilWhatItWaitsForIsSoAndHasStoodStill() {
        var turns = 0
        // So from the third turn on, but what is seen changes up to the fourth: two more in which nothing does.
        turnUntil("the third turn", stillTurns: 2, snapshot: { min(turns, 4) }, condition: { turns >= 3 }, turn: { turns += 1 })
        #expect(turns == 6)
        // Nothing that is seen changes, and it is not so before the fifth turn.
        turns = 0
        turnUntil("the fifth turn", stillTurns: 2, snapshot: { 0 }, condition: { turns >= 5 }, turn: { turns += 1 })
        #expect(turns == 5)
    }
}
