import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    struct TripPageTests {
        @Test func saysThatItIsNotBuiltYet() async throws {
            let page = try await HiddenPageWindow(TripPage())
            defer { page.close() }
            let isSaid = page.isShown("Trip planner is not built yet")
            #expect(isSaid)
        }
    }
}
