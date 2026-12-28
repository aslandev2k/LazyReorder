import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    struct SupportPageTests {
        @Test func saysThatItIsNotBuiltYet() async throws {
            let page = try await HiddenPageWindow(SupportPage())
            defer { page.close() }
            let isSaid = page.isShown("Support desk is not built yet")
            #expect(isSaid)
        }
    }
}
