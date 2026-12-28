import LazyReorder

/// What may go where, for the drag, the menu, the keys and "Share out" alike. `nil`: it may. Else the reason, as it is
/// shown to the one who holds the request.
nonisolated enum SupportRules {
    static func refusalReason(for request: SupportRequest, movedBy move: SupportMove, in store: SupportRequestStore) -> String? {
        if let answerer = request.answeredBy { return "\(answerer) is answering it now" }
        guard case .person(let personID) = move.destination.groupID, let person = store.people.first(where: { $0.id == personID })
        else { return nil }
        let requests = store.requests(in: move.destination.groupID)
        if move.source.groupID != move.destination.groupID, let reason = refusalReason(for: request, givenTo: person, whoHas: requests.count) {
            return reason
        }
        // The index of a move counts without the request itself, so this does too. No search hides rows of a person.
        let urgentCount = requests.count { $0.isUrgent && $0.id != request.id }
        if request.isUrgent {
            return move.destination.indexInGroup > urgentCount ? "Urgent goes above the others" : nil
        }
        return move.destination.indexInGroup < urgentCount ? "Urgent ones stay on top" : nil
    }

    /// Whether a person takes a request at all, wherever in their list.
    static func refusalReason(for request: SupportRequest, givenTo person: SupportPerson, whoHas requestCount: Int) -> String? {
        if let awayUntil = person.awayUntil { return "\(person.firstName) is away until \(awayUntil)" }
        if !person.topics.contains(request.topic) { return "\(person.firstName) doesn't do \(request.topic.title)" }
        if requestCount >= person.limit { return "\(person.firstName) has \(requestCount) of \(person.limit)" }
        return nil
    }

    /// Who gets what when the most urgent requests of the queue are shared out: each goes to the one with the most room
    /// among those who can take it. A request that nobody can take stays.
    static func movesToShareOut(_ requestCount: Int, of store: SupportRequestStore) -> [SupportMove] {
        var store = store
        return mostUrgent(requestCount, of: store).compactMap { request in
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

    /// Urgent ones first, then those with the least time left, without those that are being answered.
    static func mostUrgent(_ requestCount: Int, of store: SupportRequestStore) -> [SupportRequest] {
        let waiting = store.requests(in: .queue).filter { !$0.isLocked }
        let sorted = waiting.sorted { ($0.isUrgent ? 0 : 1, $0.minutesLeft, $0.id) < ($1.isUrgent ? 0 : 1, $1.minutesLeft, $1.id) }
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
