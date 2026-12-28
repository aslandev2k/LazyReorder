import LazyReorder
import Testing
@testable import LazyReorderExamples

/// What may go where: each reason once, and beside it the move that is allowed.
struct SupportRulesTests {
    private static func request(
        _ id: Int, _ topic: SupportTopic = .billing, minutesLeft: Int = 60, isUrgent: Bool = false, answeredBy: String? = nil
    ) -> SupportRequest {
        SupportRequest(id: id, subject: "Subject \(id)", customer: "Wren & Co", topic: topic, plan: "Team", minutesLeft: minutesLeft, isUrgent: isUrgent, answeredBy: answeredBy)
    }

    private static let priya = SupportPerson(id: 1, name: "Priya Raman", topics: [.billing, .refund], limit: 4)
    private static let kwame = SupportPerson(id: 2, name: "Kwame Mensah", topics: [.billing, .login], limit: 1)
    private static let yuki = SupportPerson(id: 3, name: "Yuki Tanaka", topics: [.billing], limit: 6, awayUntil: "13:00")

    /// In the queue: 10 is about billing, 11 about login, 12 urgent, 13 being answered. Priya has two urgent ones above
    /// a common one, Kwame is full.
    private let store = SupportRequestStore(people: [priya, kwame, yuki], requestsByList: [
        .queue: [request(10), request(11, .login), request(12, isUrgent: true), request(13, answeredBy: "Marta")],
        .person(1): [request(20, isUrgent: true), request(21, isUrgent: true), request(22)],
        .person(2): [request(30)],
        .person(3): [request(40), request(41)],
    ])

    private func reason(_ id: Int, to listID: SupportListID, before nextID: Int? = nil) throws -> String? {
        let move = try #require(SupportMove(itemID: id, toGroupID: listID, beforeItemID: nextID, in: store.lists, items: \.listedRequests))
        let request = try #require(store.requestsByID[id])
        return SupportRules.refusalReason(for: request, movedBy: move, in: store)
    }

    @Test func aPersonTakesOnlyTopicsTheyKnow() throws {
        #expect(try reason(10, to: .person(1)) == nil)
        #expect(try reason(11, to: .person(1)) == "Priya doesn't do Login")
    }

    @Test func aPersonTakesNoMoreThanTheirLimitButMovesWhatTheyHave() throws {
        #expect(try reason(10, to: .person(2)) == "Kwame has 1 of 1")
        #expect(try reason(20, to: .person(1), before: 22) == nil, "within a list the limit is not asked")
    }

    @Test func aPersonWhoIsAwayTakesNothingAndGivesAway() throws {
        #expect(try reason(10, to: .person(3)) == "Yuki is away until 13:00")
        #expect(try reason(40, to: .person(1)) == nil)
        #expect(try reason(40, to: .queue) == nil)
    }

    @Test func aRequestThatIsBeingAnsweredStays() throws {
        #expect(try reason(13, to: .person(1)) == "Marta is answering it now")
        #expect(try reason(13, to: .queue, before: 10) == "Marta is answering it now")
    }

    @Test func urgentOnesStayOnTopOfAPersonsList() throws {
        #expect(try reason(10, to: .person(1), before: 21) == "Urgent ones stay on top")
        #expect(try reason(10, to: .person(1), before: 22) == nil)
        #expect(try reason(12, to: .person(1)) == "Urgent goes above the others")
        #expect(try reason(12, to: .person(1), before: 22) == nil)
        #expect(try reason(22, to: .person(1), before: 20) == "Urgent ones stay on top", "in its own list too")
        #expect(try reason(20, to: .person(1)) == "Urgent goes above the others")
    }

    @Test func theQueueTakesEverythingBackAnywhere() throws {
        #expect(try reason(22, to: .queue, before: 12) == nil)
        #expect(try reason(20, to: .queue) == nil)
        #expect(try reason(10, to: .queue) == nil)
    }

    @Test func aMoveThatNamesOnlyAListFindsThePlaceThatIsAllowed() throws {
        for (id, listID) in [(10, SupportListID.person(1)), (12, .person(1)), (22, .queue), (20, .queue)] {
            let move = try #require(store.move(id, to: listID))
            let request = try #require(store.requestsByID[id])
            #expect(SupportRules.refusalReason(for: request, movedBy: move, in: store) == nil)
        }
        #expect(store.move(12, to: .person(1))?.destination.nextItemID == 22)
        #expect(store.move(22, to: .queue)?.destination.nextItemID == 10)
    }

    @Test func theMostUrgentAreSharedOutToWhoeverHasTheMostRoom() throws {
        let store = SupportRequestStore(people: [
            SupportPerson(id: 1, name: "Priya Raman", topics: [.billing], limit: 4),
            SupportPerson(id: 2, name: "Kwame Mensah", topics: [.billing, .login], limit: 2),
            SupportPerson(id: 3, name: "Yuki Tanaka", topics: SupportTopic.allCases, limit: 9, awayUntil: "13:00"),
        ], requestsByList: [
            .queue: [
                Self.request(10, minutesLeft: 5), Self.request(11, .login, minutesLeft: 90, isUrgent: true), Self.request(12, minutesLeft: 1, answeredBy: "Marta"),
                Self.request(13, .api, minutesLeft: 80, isUrgent: true), Self.request(14, minutesLeft: 8), Self.request(15, minutesLeft: 9),
            ],
            .person(1): [Self.request(20), Self.request(21)],
        ])
        #expect(SupportRules.mostUrgent(4, of: store).map(\.id) == [13, 11, 10, 14], "urgent first, then the time left, without the locked one")
        let moves = SupportRules.movesToShareOut(4, of: store)
        // Nobody knows API but Yuki, who is away. Kwame takes the login, then both have half of their room.
        #expect(moves.map(\.itemID) == [11, 10, 14])
        #expect(moves[0].destination.groupID == .person(2))
        #expect(Set(moves.dropFirst().map(\.destination.groupID)) == [.person(1), .person(2)])
    }

    @Test func aFilterTakesEachWordAndTheTopic() {
        let requests = [
            SupportRequest(id: 41_207, subject: "Charged twice", customer: "Wren & Co", topic: .billing, plan: "Team", minutesLeft: 4),
            SupportRequest(id: 41_208, subject: "Charged, no parcel", customer: "Casa Verde", topic: .shipping, plan: "Team", minutesLeft: 5),
        ]
        #expect(SupportFilter().shown(of: requests).count == 2)
        #expect(SupportFilter(text: "  charged VERDE").shown(of: requests).map(\.id) == [41_208])
        #expect(SupportFilter(text: "41207").shown(of: requests).map(\.id) == [41_207])
        #expect(SupportFilter(topic: .billing).shown(of: requests).map(\.id) == [41_207])
        #expect(SupportFilter(text: "parcel", topic: .billing).shown(of: requests).isEmpty)
        #expect(SupportFilter(text: "parcel", topic: .billing).shown(of: requests, alsoShowing: [41_207]).map(\.id) == [41_207])
    }
}
