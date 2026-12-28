import Foundation
import LazyReorder
import Testing
@testable import LazyReorderExamples

/// What the menu, the keys and "Share out" do, and what becomes of a move that can't be saved.
struct SupportDeskModelTests {
    private let desk = SupportDeskModel()

    private func ids(_ listID: SupportListID) -> [Int] { (desk.shownRequests[listID] ?? []).map(\.id) }

    /// The first ones of the queue that Priya takes, not urgent and not locked.
    private func requestsForPriya() -> [Int] {
        (desk.shownRequests[.queue] ?? []).filter { [.billing, .refund].contains($0.topic) && !$0.isUrgent && !$0.isLocked }.map(\.id)
    }

    private func waitUntil(_ what: Comment, _ isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(5)
        while !isSo(), .now < end { try await Task.sleep(for: .milliseconds(5)) }
        #expect(isSo(), what)
    }

    @Test func theMenuGivesARequestAwayAndPutsItBackAndEachIsUndoneAndRedone() async throws {
        await desk.load()
        let id = requestsForPriya()[0], queue = ids(.queue), priya = ids(.person(1))

        desk.send(id, to: .person(1))
        #expect(ids(.person(1)) == priya + [id])
        #expect(desk.waitingCount == 9_999)
        desk.undo()
        #expect(ids(.queue) == queue && ids(.person(1)) == priya)
        desk.redo()
        #expect(ids(.person(1)) == priya + [id])

        desk.send(id, to: .person(3))
        #expect(ids(.person(3)) == [id], "from one person to another")
        desk.send(id, to: .queue)
        #expect(ids(.queue).first == id)
        desk.undo()
        desk.undo()
        desk.undo()
        #expect(ids(.queue) == queue && ids(.person(1)) == priya)
    }

    @Test func aMoveTheRulesRefuseSaysWhyAndChangesNothing() async throws {
        await desk.load()
        let queue = ids(.queue), id = requestsForPriya()[0]
        desk.send(id, to: .person(5))
        #expect(desk.message == "\(id) stays: Yuki is away until 13:00")
        let locked = try #require(desk.shownRequests[.queue]?.first { $0.isLocked })
        desk.send(locked.id, to: .person(1))
        #expect(desk.message.hasSuffix("is answering it now"))
        #expect(ids(.queue) == queue && !desk.undoStack.canUndo)
    }

    @Test func sharingOutIsOneStepToUndo() async throws {
        await desk.load()
        let queue = ids(.queue)
        desk.shareOut()
        let count = 10_000 - desk.waitingCount
        #expect(count > 0 && count <= 10)
        #expect(desk.message.hasPrefix("Shared out \(count) of the 10 most urgent"))
        desk.undo()
        #expect(ids(.queue) == queue && !desk.undoStack.canUndo)
        desk.redo()
        #expect(desk.waitingCount == 10_000 - count)
    }

    @Test func aFailedSaveTakesBackItsMoveAndAllThatWaitBehindIt() async throws {
        await desk.load()
        let queue = ids(.queue), priya = ids(.person(1)), requests = requestsForPriya()
        desk.send(requests[0], to: .person(1))
        try await waitUntil("the first is saved") { desk.saveState == .saved }

        desk.connectionFails = true
        // An undo is saved too, and after it a new move leaves nothing to redo.
        desk.undo()
        desk.send(requests[1], to: .person(1))
        desk.send(requests[2], to: .person(3))
        #expect(ids(.person(3)) == [requests[2]], "it is shown before it is saved")
        try await waitUntil("the save fails") { desk.saveState == .failed }
        #expect(ids(.person(1)) == priya + [requests[0]] && ids(.person(3)).isEmpty)
        #expect(ids(.queue) == queue.filter { $0 != requests[0] })
        #expect(desk.message == "No connection: 3 moves are taken back")

        // What there is to undo is again what the server has.
        desk.connectionFails = false
        desk.undo()
        #expect(ids(.queue) == queue && !desk.undoStack.canUndo)
        try await waitUntil("and that is saved") { desk.saveState == .saved }
    }

    @Test func aRequestThatComesBackStaysInSightThoughTheFilterHidesItsLike() async throws {
        await desk.load()
        let id = requestsForPriya()[0]
        desk.send(id, to: .person(1))
        desk.filter = SupportFilter(topic: .api)
        desk.undo()
        #expect(ids(.queue).contains(id))
        desk.filter = SupportFilter(topic: .shipping)
        #expect(!ids(.queue).contains(id))
    }

    @Test func theArrowsSelectInAListAndGoAroundTheListsThatHaveRequests() async throws {
        await desk.load()
        let queue = ids(.queue)
        desk.select(queue[0])
        desk.selectNext(stepsForward: -1)
        #expect(desk.selectedID == queue[0], "there is none above the first")
        desk.selectNext(stepsForward: 1)
        #expect(desk.selectedID == queue[1])

        // Ada, at gate 3, has none.
        var seen: [SupportListID?] = []
        for _ in 0..<5 {
            desk.selectInNextList(listsForward: 1)
            seen.append(desk.selectedID.flatMap { desk.store.listID(of: $0) })
        }
        #expect(seen == [.person(1), .person(2), .person(4), .person(5), .queue])
        desk.selectInNextList(listsForward: -1)
        #expect(desk.selectedID == ids(.person(5)).first, "and around to the last gate")
        for _ in ids(.person(5)) { desk.selectNext(stepsForward: 1) }
        #expect(desk.selectedID == ids(.person(5)).last)
    }

    @Test func aFilterThatHidesTheSelectedRequestSelectsOneThatIsShown() async throws {
        await desk.load()
        let id = requestsForPriya()[0]
        desk.select(id)
        desk.filter = SupportFilter(topic: .api)
        let selectedID = try #require(desk.selectedID)
        #expect(selectedID != id && ids(.queue).contains(selectedID))
        desk.filter = SupportFilter(text: "nothing has these words")
        #expect(desk.selectedID == nil)
    }
}
