import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    struct SprintPageTests {
        @Test func saysThatItIsNotBuiltYet() async throws {
            let page = try await HiddenPageWindow(SprintPage())
            defer { page.close() }
            let isSaid = page.isShown("Sprint planning is not built yet")
            #expect(isSaid)
        }
    }
}
