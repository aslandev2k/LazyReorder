import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    struct FormPageTests {
        @Test func saysThatItIsNotBuiltYet() async throws {
            let page = try await HiddenPageWindow(FormPage())
            defer { page.close() }
            let isSaid = page.isShown("Form builder is not built yet")
            #expect(isSaid)
        }
    }
}
