import Foundation
import LazyReorder
import Testing
@testable import LazyReorderExamples

/// What the menu, the keys and "Share out" do, and what becomes of a move that can't be saved.
struct SupportDeskModelTests {
    private let desk = SupportDeskModel()

    private func ids(_ listID: SupportListID) -> [Int] { (desk.shownRequests[listID] ?? []).map(\.id) }

    /// The first ones of the queue that Priya takes, not important and not locked.
    private func requestsForPriya() -> [Int] {
        (desk.shownRequests[.queue] ?? []).filter { [.billing, .refund].contains($0.topic) && !$0.isImportant && !$0.isLocked }.map(\.id)
    }

    private func subject(_ id: Int) -> String { desk.store.requestsByID[id]?.subject ?? "" }

    private func waitUntil(_ what: Comment, _ isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(5)
        while !isSo(), .now < end { try await Task.sleep(for: .milliseconds(5)) }
        #expect(isSo(), what)
    }

    @Test func aKeyShowsOnlyAtThoseWhoCanTakeTheSelectedRequest() async throws {
        await desk.load()
        let start = try #require(desk.selectedID.flatMap { desk.store.requestsByID[$0] })
        #expect(start.topic == .login && desk.helperIDsForSelected == [2], "Kwame knows about logins too, but has a full plate")
        let billing = requestsForPriya()[0]
        desk.select(billing)
        #expect(desk.helperIDsForSelected == [1, 3])
        desk.send(billing, to: .person(3))
        desk.select(billing)
        #expect(desk.helperIDsForSelected == [1], "not at the one who has it")
        desk.select(try #require(desk.shownRequests[.queue]?.first { $0.isLocked }).id)
        #expect(desk.helperIDsForSelected.isEmpty)
    }

    @Test func theMenuGivesARequestAwayAndPutsItBackAndEachIsUndoneAndRedone() async throws {
        await desk.load()
        let id = requestsForPriya()[0], queue = ids(.queue), priya = ids(.person(1))

        desk.send(id, to: .person(1))
        #expect(ids(.person(1)) == priya + [id])
        #expect(desk.waitingCount == 9_999)
        #expect(desk.message == "\u{201C}\(subject(id))\u{201D} is with Priya now")
        desk.undo()
        #expect(desk.message == "Undone. \u{201C}\(subject(id))\u{201D} is back in the queue")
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
        #expect(desk.message == "Yuki is away until 13:00. Priya or Ada can take it.", "why, and what would work")
        desk.send(id, to: .queue)
        #expect(desk.message == "It is in the queue already")
        let locked = try #require(desk.shownRequests[.queue]?.first { $0.isLocked })
        desk.send(locked.id, to: .person(1))
        #expect(desk.message.hasSuffix("is answering this one right now"))
        #expect(ids(.queue) == queue && !desk.undoStack.canUndo)
    }

    @Test func sharingOutIsOneStepToUndo() async throws {
        await desk.load()
        let queue = ids(.queue)
        desk.shareOut()
        let count = 10_000 - desk.waitingCount
        #expect(count > 0 && count <= 10)
        #expect(desk.message == SupportWords.sharedOut(count, of: 10))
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
        #expect(desk.message == "No connection, so the last 3 moves were taken back. Try again in a moment")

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

        // Ada has none.
        var seen: [SupportListID?] = []
        for _ in 0..<5 {
            desk.selectInNextList(listsForward: 1)
            seen.append(desk.selectedID.flatMap { desk.store.listID(of: $0) })
        }
        #expect(seen == [.person(1), .person(2), .person(4), .person(5), .queue])
        desk.selectInNextList(listsForward: -1)
        #expect(desk.selectedID == ids(.person(5)).first, "and around to the last person")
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
