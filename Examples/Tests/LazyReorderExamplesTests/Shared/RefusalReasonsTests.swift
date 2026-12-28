import Testing
@testable import LazyReorderExamples

struct RefusalReasonsTests {
    private func wait(until isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(3)
        while !isSo(), .now < end { await Task.yield() }
        let isMet = isSo()
        #expect(isMet)
    }

    @Test func aMoveWithNoReasonIsAllowedAndTheReasonOfEachGroupIsKept() async throws {
        let reasons = RefusalReasons<Int>()
        let allowsFirst = reasons.allowsMove(intoGroupID: 1, notingRefusalReason: "Full")
        let allowsSecond = reasons.allowsMove(intoGroupID: 2, notingRefusalReason: nil)
        #expect(!allowsFirst && allowsSecond)
        // Not yet: `allowsMove:` may change nothing that a view reads.
        #expect(reasons.refusalReason(for: 1) == nil)
        try await wait { reasons.refusalReason(for: 1) == "Full" }
        #expect(reasons.refusalReason(for: 2) == nil)
        _ = reasons.allowsMove(intoGroupID: 1, notingRefusalReason: nil)
        try await wait { reasons.refusalReason(for: 1) == nil }
    }

    @Test func forgottenReasonsDoNotComeBack() async throws {
        let reasons = RefusalReasons<Int>()
        _ = reasons.allowsMove(intoGroupID: 1, notingRefusalReason: "Full")
        try await wait { reasons.refusalReason(for: 1) == "Full" }
        _ = reasons.allowsMove(intoGroupID: 2, notingRefusalReason: "Closed")
        // Also the one that was not told yet.
        reasons.forgetReasons()
        for _ in 0..<10 { await Task.yield() }
        #expect(reasons.refusalReason(for: 1) == nil && reasons.refusalReason(for: 2) == nil)
    }
}
