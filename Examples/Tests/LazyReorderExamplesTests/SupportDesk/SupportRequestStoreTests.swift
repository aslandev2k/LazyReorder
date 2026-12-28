import Foundation
import LazyReorder
import Testing
@testable import LazyReorderExamples

/// The store: an order of numbers in which a search hides some.
struct SupportRequestStoreTests {
    private static func request(_ id: Int, _ topic: SupportTopic) -> SupportRequest {
        SupportRequest(id: id, subject: "Subject", customer: "Wren & Co", topic: topic, plan: "Team", minutesLeft: 9)
    }

    /// The billing ones have even numbers. With only those shown, 3 and 5 are hidden between 2 and 6.
    private var store = SupportRequestStore(people: SupportStartData.people, requestsByList: [
        .queue: [request(2, .billing), request(3, .login), request(5, .login), request(6, .billing), request(7, .login)],
        .person(1): [request(20, .billing)],
    ])

    private func order(_ store: SupportRequestStore) -> [Int] { store.requests(in: .queue).map(\.id) }

    /// As the list makes it that shows only the billing ones.
    private func shownMove(_ id: Int, to listID: SupportListID, before nextID: Int?) throws -> SupportMove {
        struct ShownList: Identifiable {
            let id: SupportListID
            let requests: [SupportRequest]
        }
        let shown = store.lists.map { ShownList(id: $0.id, requests: store.requests(in: $0.id).filter { $0.topic == .billing }) }
        return try #require(SupportMove(itemID: id, toGroupID: listID, beforeItemID: nextID, in: shown, items: \.requests))
    }

    @Test mutating func aMoveBetweenTwoShownRowsLandsRightBeforeTheNextWithTheHiddenOnesAbove() throws {
        let move = try shownMove(20, to: .queue, before: 6)
        let result = store.make(move), made = try #require(result)
        #expect(order(store) == [2, 3, 5, 20, 6, 7])
        #expect(made.destination.indexInGroup == 3, "the place in the whole order, not among the shown ones")
        store.make(made.reversedMove)
        #expect(order(store) == [2, 3, 5, 6, 7])
        #expect(store.requests(in: .person(1)).map(\.id) == [20])
    }

    @Test mutating func aMoveBelowTheLastShownRowLandsRightAfterIt() throws {
        store.make(try shownMove(20, to: .queue, before: nil))
        #expect(order(store) == [2, 3, 5, 6, 20, 7])
    }

    @Test mutating func undoPutsARequestBackBetweenTheHiddenOnes() throws {
        let move = try #require(store.move(5, to: .person(2)))
        let result = store.make(move), made = try #require(result)
        #expect(order(store) == [2, 3, 6, 7])
        store.make(made.reversedMove)
        #expect(order(store) == [2, 3, 5, 6, 7])
    }

    @Test mutating func withNoRowShownARequestGoesToTheTop() throws {
        let nowhere = SupportRequestStore(people: SupportStartData.people, requestsByList: [.person(1): [Self.request(20, .billing)]])
        let move = try #require(SupportMove(itemID: 20, toGroupID: .queue, beforeItemID: nil, in: nowhere.lists, items: \.listedRequests))
        store.make(move)
        #expect(order(store) == [20, 2, 3, 5, 6, 7])
    }

    @Test mutating func everyMoveIsHandedOutToBeSavedOnce() throws {
        let move = try #require(store.move(3, to: .person(2)))
        let result = store.make(move), made = try #require(result)
        store.make(made.reversedMove)
        #expect(store.takeMovesToSave() == [made, made.reversedMove])
        #expect(store.takeMovesToSave().isEmpty)
    }

    @Test func theStartIsTheSameEachTimeAndHoldsWhatTheRulesAsk() {
        let store = SupportStartData.make(), queue = store.requests(in: .queue)
        #expect(queue.count == 10_000)
        #expect(store.requestsByID.count == 10_000 + store.people.map { store.requestCount(in: .person($0.id)) }.reduce(0, +), "no number twice")
        #expect(queue == SupportStartData.make().requests(in: .queue))
        #expect(queue.map(\.minutesLeft) == queue.map(\.minutesLeft).sorted())
        #expect(queue.last.map { $0.minutesLeft < 6_000 } == true, "none waits for more than four days")
        for person in store.people {
            let requests = store.requests(in: .person(person.id))
            #expect(requests.count <= person.limit)
            #expect(requests.allSatisfy { person.topics.contains($0.topic) })
            #expect(requests.map(\.isImportant) == requests.map(\.isImportant).sorted { $0 && !$1 })
        }
    }
}
