import LazyReorder

/// The store of the page. It is no array of groups with their items: each request is there once, by its number, and a
/// list is only an order of numbers.
nonisolated struct SupportRequestStore: Sendable {
    /// A number in an order. The library's moves work on anything that has an `id`.
    struct ListedRequest: Identifiable, Sendable {
        let id: SupportRequest.ID
    }

    struct RequestList: Identifiable, Sendable {
        let id: SupportListID
        var listedRequests: [ListedRequest]
    }

    let people: [SupportPerson]
    private(set) var requestsByID: [SupportRequest.ID: SupportRequest] = [:]
    /// The queue first, then a list for each person. All requests are in it, also those a search hides.
    private(set) var lists: [RequestList] = []
    /// The moves that were made and not yet handed out to be saved, undone and redone ones too.
    private var movesToSave: [SupportMove] = []

    init(people: [SupportPerson], requestsByList: [SupportListID: [SupportRequest]]) {
        self.people = people
        let listIDs = [SupportListID.queue] + people.map { SupportListID.person($0.id) }
        lists = listIDs.map { listID in
            let requests = requestsByList[listID] ?? []
            for request in requests { requestsByID[request.id] = request }
            return RequestList(id: listID, listedRequests: requests.map { ListedRequest(id: $0.id) })
        }
    }

    func requests(in listID: SupportListID) -> [SupportRequest] {
        listedRequests(in: listID).compactMap { requestsByID[$0.id] }
    }

    func requestCount(in listID: SupportListID) -> Int { listedRequests(in: listID).count }

    func listID(of requestID: SupportRequest.ID) -> SupportListID? {
        // The lists of the people are short, so the queue is looked through last.
        lists.reversed().first { list in list.listedRequests.contains { $0.id == requestID } }?.id
    }

    private func listedRequests(in listID: SupportListID) -> [ListedRequest] { lists.first { $0.id == listID }?.listedRequests ?? [] }

    /// Makes a move and hands it back as it was made in the whole order: that one is for undo and for the server.
    ///
    /// The move of a drop knows only the rows that are shown. When a search hides some, its index means nothing here,
    /// but its neighbours do: right before the next one, else right after the previous one, else, with no row shown, to
    /// the top.
    @discardableResult mutating func make(_ move: SupportMove) -> SupportMove? {
        let listID = move.destination.groupID, listedRequests = listedRequests(in: listID)
        var nextID = move.destination.nextItemID.flatMap { id in listedRequests.contains { $0.id == id } ? id : nil }
        if nextID == nil {
            let others = listedRequests.filter { $0.id != move.itemID }
            if let previousID = move.destination.previousItemID, let previous = others.firstIndex(where: { $0.id == previousID }) {
                nextID = previous + 1 < others.count ? others[previous + 1].id : nil
            } else {
                nextID = others.first?.id
            }
        }
        let wholeMove = SupportMove(itemID: move.itemID, toGroupID: listID, beforeItemID: nextID, in: lists, items: \.listedRequests)
        guard let made = wholeMove?.apply(to: &lists, items: \.listedRequests) else { return nil }
        movesToSave.append(made)
        return made
    }

    mutating func takeMovesToSave() -> [SupportMove] {
        defer { movesToSave = [] }
        return movesToSave
    }

    /// The move for a menu or a key, which name a list and no place in it. A person gets an important request below the
    /// important ones they have, and any other at the end. The queue takes it back at its top, where the next one looks.
    func move(_ requestID: SupportRequest.ID, to listID: SupportListID) -> SupportMove? {
        guard let request = requestsByID[requestID] else { return nil }
        var nextID: SupportRequest.ID?
        switch listID {
        case .queue: nextID = listedRequests(in: .queue).first?.id
        case .person: if request.isImportant { nextID = requests(in: listID).first { !$0.isImportant && $0.id != requestID }?.id }
        }
        return SupportMove(itemID: requestID, toGroupID: listID, beforeItemID: nextID, in: lists, items: \.listedRequests)
    }
}
