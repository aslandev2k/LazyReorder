import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    struct KanbanPageTests {
        @Test func saysThatItIsNotBuiltYet() async throws {
            let page = try await HiddenPageWindow(KanbanPage())
            defer { page.close() }
            let isSaid = page.isShown("Kanban board is not built yet")
            #expect(isSaid)
        }
    }
}
