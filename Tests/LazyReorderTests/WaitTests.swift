import Testing

/// The waits that the other tests are made of.
struct WaitTests {
    private nonisolated func says(_ words: String) -> @Sendable (Issue) -> Bool {
        { issue in issue.comments.contains { "\($0)".contains(words) } }
    }

    @Test func aWaitThatEndsInVainSaysWhatWasMissing() async throws {
        withKnownIssue {
            _ = turnUntil("a row that never comes", limit: .zero, snapshot: { 0 }, condition: { false }, turn: {})
        } matching: { says("a row that never comes")($0) }
        try await withKnownIssue {
            _ = try await sleepUntil("a pulse that never comes", interval: .zero, limit: .zero, snapshot: { 0 }, condition: { false })
        } matching: { says("a pulse that never comes")($0) }
    }

    @Test func aListThatDoesNotStandStillIsAFailure() {
        var moved = 0
        withKnownIssue {
            _ = turnUntil("a row that is there", stillTurns: 2, limit: .zero, snapshot: { moved }, condition: { true }, turn: { moved += 1 })
        } matching: { says("did not stand still")($0) }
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
