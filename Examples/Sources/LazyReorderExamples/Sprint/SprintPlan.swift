import LazyReorder

typealias SprintMove = LazyReorderMove<SprintIssue.ID, SprintGroupID>

/// The lists of the page: each sprint at the left and each epic of the backlog at the right is a group, all in one
/// container, so one type names them all.
nonisolated enum SprintGroupID: Hashable, Sendable {
    case sprint(Sprint.ID)
    case backlog(SprintEpic)

    var isBacklog: Bool {
        if case .backlog = self { true } else { false }
    }
}

nonisolated enum SprintEpic: String, CaseIterable, Sendable {
    case offline = "Offline tickets"
    case gates = "Gate scanners"
    case timetables = "Timetables"
    case refunds = "Refunds"
}

nonisolated enum SprintIssueKind: String, Sendable {
    case feature, bug, chore
}

nonisolated struct Sprint: Identifiable, Equatable, Sendable {
    enum State: String, Sendable {
        case completed, active, planned
    }

    let id: Int
    let firstDay: SprintDay
    let lastDay: SprintDay
    /// How many points the team takes on in it.
    let capacity: Int
    var state: State

    var name: String { "Sprint \(id)" }
}

nonisolated struct SprintIssue: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let kind: SprintIssueKind
    let epic: SprintEpic
    /// 1 comes first.
    let priority: Int
    let person: String
    /// `nil` until somebody has estimated it.
    var points: Int?
    let isDone: Bool
    /// The issues that have to be finished before this one can start.
    let waitsForIssueIDs: [String]
    /// Where it is kept: its group, and a number between those of its two neighbours.
    var groupID: SprintGroupID
    var rank: Double

    var firstName: String { SprintWords.firstName(of: person) }
}

/// A group as the lists show it.
nonisolated struct SprintPlanGroup: Identifiable, Equatable, Sendable {
    let id: SprintGroupID
    var issues: [SprintIssue]

    var points: Int { issues.reduce(0) { $0 + ($1.points ?? 0) } }
}

/// One issue that has to be finished before another one can start.
nonisolated struct SprintWaitingPair: Hashable, Sendable {
    let firstIssueID: SprintIssue.ID
    let waitingIssueID: SprintIssue.ID
}

/// What one person still has to do.
nonisolated struct SprintPersonLoad: Identifiable, Equatable, Sendable {
    let name: String
    let points: Int

    var id: String { name }
    var firstName: String { SprintWords.firstName(of: name) }
}

/// The store of the page: a table of issues, each with its group and its rank. What the lists show is worked out from
/// it, once for each change.
nonisolated struct SprintPlan: Equatable, Sendable {
    private var issuesByID: [SprintIssue.ID: SprintIssue]
    private(set) var sprints: [Sprint]
    /// The sprints, then the epics of the backlog, each with its issues in their order.
    private(set) var groups: [SprintPlanGroup] = []
    /// What waits for what, without the issues that are done: nobody waits for those any more.
    private(set) var waitingPairs: [SprintWaitingPair] = []
    private(set) var issueIDsWaitedFor: [SprintIssue.ID: [SprintIssue.ID]] = [:]

    init(sprints: [Sprint], issues: [SprintIssue]) {
        self.sprints = sprints
        issuesByID = Dictionary(uniqueKeysWithValues: issues.map { ($0.id, $0) })
        updateWhatIsShown()
    }

    func issue(_ id: SprintIssue.ID) -> SprintIssue? { issuesByID[id] }
    func sprint(_ id: Sprint.ID) -> Sprint? { sprints.first { $0.id == id } }
    func group(_ id: SprintGroupID) -> SprintPlanGroup? { groups.first { $0.id == id } }

    func name(of groupID: SprintGroupID) -> String {
        switch groupID {
        case .sprint(let id): sprint(id)?.name ?? ""
        case .backlog(let epic): epic.rawValue
        }
    }

    /// The open points of each person in the sprints that are not over.
    func loads(of people: [String]) -> [SprintPersonLoad] {
        let openSprintIDs = sprints.filter { $0.state != .completed }.map { SprintGroupID.sprint($0.id) }
        let issues = groups.filter { openSprintIDs.contains($0.id) }.flatMap(\.issues).filter { !$0.isDone }
        return people.map { name in
            SprintPersonLoad(name: name, points: issues.filter { $0.person == name }.reduce(0) { $0 + ($1.points ?? 0) })
        }
    }

    // MARK: Changes

    /// Makes a move and writes one row of the table: the group and the rank of the moved issue.
    /// - Returns: the move as it was made, to undo it with. `nil`: nothing changed.
    @discardableResult mutating func apply(_ move: SprintMove) -> SprintMove? {
        // The library works out the neighbours, on a copy. The store keeps its own way of saving the order.
        var movedGroups = groups
        guard let move = move.apply(to: &movedGroups, items: \.issues) else { return nil }
        let place = move.destination
        if rank(at: place) == nil { renumber(place.groupID, without: move.itemID) }
        let rank = rank(at: place) ?? 0
        issuesByID[move.itemID]?.groupID = place.groupID
        issuesByID[move.itemID]?.rank = rank
        updateWhatIsShown()
        return move
    }

    mutating func setPoints(_ points: Int?, of issueID: SprintIssue.ID) {
        issuesByID[issueID]?.points = points
        updateWhatIsShown()
    }

    mutating func setState(_ state: Sprint.State, of sprintID: Sprint.ID) {
        guard let index = sprints.firstIndex(where: { $0.id == sprintID }) else { return }
        sprints[index].state = state
    }

    // MARK: Ranks

    private func rank(at place: LazyReorderPlace<SprintIssue.ID, SprintGroupID>) -> Double? {
        Self.rank(
            between: place.previousItemID.flatMap { issuesByID[$0]?.rank },
            and: place.nextItemID.flatMap { issuesByID[$0]?.rank }
        )
    }

    /// A number between two others, `nil` when a `Double` has none left there: after some 50 moves into one gap.
    static func rank(between previousRank: Double?, and nextRank: Double?) -> Double? {
        switch (previousRank, nextRank) {
        case (nil, nil): return 0
        case (let previous?, nil): return previous + 1
        case (nil, let next?): return next - 1
        case (let previous?, let next?):
            let middle = previous + (next - previous) / 2
            return previous < middle && middle < next ? middle : nil
        }
    }

    private mutating func renumber(_ groupID: SprintGroupID, without movedIssueID: SprintIssue.ID) {
        let others = group(groupID)?.issues.filter { $0.id != movedIssueID } ?? []
        for (index, issue) in others.enumerated() { issuesByID[issue.id]?.rank = Double(index) }
    }

    // MARK: What is shown

    private mutating func updateWhatIsShown() {
        let issuesByGroupID = Dictionary(grouping: issuesByID.values, by: \.groupID)
        let groupIDs = sprints.map { SprintGroupID.sprint($0.id) } + SprintEpic.allCases.map(SprintGroupID.backlog)
        groups = groupIDs.map { id in
            SprintPlanGroup(id: id, issues: (issuesByGroupID[id] ?? []).sorted { $0.rank < $1.rank })
        }
        waitingPairs = groups.flatMap(\.issues).flatMap { issue in
            issue.waitsForIssueIDs.filter { issuesByID[$0]?.isDone == false }
                .map { SprintWaitingPair(firstIssueID: $0, waitingIssueID: issue.id) }
        }
        issueIDsWaitedFor = Dictionary(grouping: waitingPairs, by: \.waitingIssueID).mapValues { $0.map(\.firstIssueID) }
    }
}
