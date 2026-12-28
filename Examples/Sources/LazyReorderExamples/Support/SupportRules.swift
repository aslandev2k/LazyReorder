import LazyReorder

/// What may go where, for the drag, the menu, the keys and "Share out" alike. `nil`: it may. Else the reason, as it is
/// shown to the one who holds the request.
nonisolated enum SupportRules {
    static func refusalReason(for request: SupportRequest, movedBy move: SupportMove, in store: SupportRequestStore) -> String? {
        if let answerer = request.answeredBy { return "\(answerer) is answering this one right now" }
        guard case .person(let personID) = move.destination.groupID, let person = store.people.first(where: { $0.id == personID })
        else { return nil }
        let requests = store.requests(in: move.destination.groupID)
        if move.source.groupID != move.destination.groupID, let reason = refusalReason(for: request, givenTo: person, whoHas: requests.count) {
            return reason
        }
        // The index of a move counts without the request itself, so this does too. No search hides rows of a person.
        let importantCount = requests.count { $0.isImportant && $0.id != request.id }
        if request.isImportant {
            return move.destination.indexInGroup > importantCount ? "Important ones go first, try higher" : nil
        }
        return move.destination.indexInGroup < importantCount ? "Important ones stay on top, try lower" : nil
    }

    /// Whether a person takes a request at all, wherever in their list.
    static func refusalReason(for request: SupportRequest, givenTo person: SupportPerson, whoHas requestCount: Int) -> String? {
        if let awayUntil = person.awayUntil { return "\(person.firstName) is away until \(awayUntil)" }
        if !person.topics.contains(request.topic) { return "\(person.firstName) doesn't handle \(request.topic.words)" }
        if requestCount >= person.limit { return "\(person.firstName) has a full plate with \(requestCount) \(requestCount == 1 ? "request" : "requests")" }
        return nil
    }

    /// Those who can take a request, without the one who has it: what would work where one refuses.
    static func helpers(for request: SupportRequest, in store: SupportRequestStore) -> [SupportPerson] {
        guard !request.isLocked else { return [] }
        let listID = store.listID(of: request.id)
        return store.people.filter { person in
            listID != .person(person.id) && refusalReason(for: request, givenTo: person, whoHas: store.requestCount(in: .person(person.id))) == nil
        }
    }

    static func helperNames(for request: SupportRequest, in store: SupportRequestStore) -> [String] { helpers(for: request, in: store).map(\.firstName) }

    /// Who gets what when the most important requests of the queue are shared out: each goes to the one with the most room
    /// among those who can take it. A request that nobody can take stays.
    static func movesToShareOut(_ requestCount: Int, of store: SupportRequestStore) -> [SupportMove] {
        var store = store
        return mostImportant(requestCount, of: store).compactMap { request in
            let takers = store.people.filter { person in
                refusalReason(for: request, givenTo: person, whoHas: store.requestCount(in: .person(person.id))) == nil
            }
            func room(_ person: SupportPerson) -> Double {
                1 - Double(store.requestCount(in: .person(person.id))) / Double(person.limit)
            }
            guard let taker = takers.max(by: { room($0) < room($1) }) else { return nil }
            return store.move(request.id, to: .person(taker.id)).flatMap { store.make($0) }
        }
    }

    /// Important ones first, then those with the least time left, without those that are being answered.
    static func mostImportant(_ requestCount: Int, of store: SupportRequestStore) -> [SupportRequest] {
        let waiting = store.requests(in: .queue).filter { !$0.isLocked }
        let sorted = waiting.sorted { ($0.isImportant ? 0 : 1, $0.minutesLeft, $0.id) < ($1.isImportant ? 0 : 1, $1.minutesLeft, $1.id) }
        return Array(sorted.prefix(requestCount))
    }
}

/// Which requests of the queue are shown.
nonisolated struct SupportFilter: Equatable, Sendable {
    var text = ""
    var topic: SupportTopic?

    var isOn: Bool { topic != nil || !words.isEmpty }
    private var words: [Substring] { text.lowercased().split(separator: " ") }

    /// Every word that was typed is somewhere in the number, the subject or the customer.
    func shown(of requests: [SupportRequest], alsoShowing keptIDs: Set<SupportRequest.ID> = []) -> [SupportRequest] {
        guard isOn else { return requests }
        let words = words
        return requests.filter { request in
            keptIDs.contains(request.id)
                || (topic == nil || request.topic == topic) && words.allSatisfy { request.searchedText.contains($0) }
        }
    }
}
