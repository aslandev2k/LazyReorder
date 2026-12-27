import Testing
@testable import LazyReorderDemo

/// Which hover that is not told says something about the list, and how a run of `--check` words the rest.
struct HoverRuleTests {
    @Test(arguments: [
        (true, false, HoverRule.told), (true, true, .told), (false, false, .notTold), (false, true, .notChecked),
    ])
    func onlyALateHoverWithThePointerHiddenIsNotChecked(isTold: Bool, isPointerHidden: Bool, result: HoverRule) {
        #expect(HoverRule.of(isTold: isTold, isPointerHidden: isPointerHidden) == result)
    }

    @Test func aHoverThatCouldNotBeCheckedIsNeitherRightNorWrong() async throws {
        let run = CheckRun(isOffScreen: true)
        run.isPointerHidden = { true }
        run.check("one", true, seen: "1", wanted: "1")
        let goesOn = try await run.checkTold("two", within: 0.02, wanted: "[2]", { false }, seen: { "[]" })
        let why = "the pointer is hidden, and SwiftUI tells of no hover then"
        #expect(goesOn && run.lines == ["PASS one: 1", "NOT CHECKED two: the hover could not be checked, \(why)"])
        #expect(run.summary == "1 could not be checked (\(why)), 1 of 1 right")

        // With the pointer shown it fails, and so it does in the last line.
        run.isPointerHidden = { false }
        let goesOnShown = try await run.checkTold("three", within: 0.02, wanted: "[3]", { false }, seen: { "[]" })
        #expect(!goesOnShown && run.lines.last == "FAIL three: wanted [3] within 0.02 s, seen []")
        #expect(run.summary == "1 could not be checked (\(why)), 1 of 2 right")
    }
}
