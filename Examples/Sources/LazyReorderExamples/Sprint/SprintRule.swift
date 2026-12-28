import LazyReorder

/// What may go where. The drag, the menu and the keys all ask here.
nonisolated enum SprintRule {
    /// Why a move is refused, in the words the page shows. `nil`: it may be made.
    static func refusalReason(for move: SprintMove, in plan: SprintPlan) -> String? {
        guard let issue = plan.issue(move.itemID) else { return "This issue is gone" }
        if let reason = lockReason(for: issue, in: plan) { return reason }
        if move.destination.groupID != move.source.groupID {
            if let reason = groupRefusalReason(for: issue, movedTo: move.destination.groupID, in: plan) { return reason }
        }
        return waitingReason(for: issue, move, in: plan)
    }

    /// Why an issue stays where it is, whatever the place.
    static func lockReason(for issue: SprintIssue, in plan: SprintPlan) -> String? {
        if case .sprint(let id) = issue.groupID, let sprint = plan.sprint(id), sprint.state == .completed {
            return "\(sprint.name) is complete, \(issue.id) stays in it"
        }
        return issue.isDone ? "\(issue.id) is done and stays in \(plan.name(of: issue.groupID))" : nil
    }

    /// Why a sprint takes no issue at all.
    static func closedReason(for sprint: Sprint) -> String? {
        sprint.state == .completed ? "\(sprint.name) is complete and takes nothing more" : nil
    }

    /// What the group as a whole says, whatever the place in it.
    private static func groupRefusalReason(for issue: SprintIssue, movedTo groupID: SprintGroupID, in plan: SprintPlan) -> String? {
        switch groupID {
        case .backlog(let epic):
            return epic == issue.epic ? nil : "\(issue.id) belongs to \(issue.epic.rawValue)"
        case .sprint(let id):
            guard let sprint = plan.sprint(id), let group = plan.group(groupID) else { return "This sprint is gone" }
            if let reason = closedReason(for: sprint) { return reason }
            guard let points = issue.points else { return "Estimate \(issue.id) first" }
            if sprint.state == .active, group.points + points > sprint.capacity {
                let room = max(sprint.capacity - group.points, 0)
                return "Room for \(room) pt in \(sprint.name), \(issue.id) has \(points)"
            }
            return nil
        }
    }

    /// The plan as the move would make it: does each issue still come after those it waits for?
    private static func waitingReason(for issue: SprintIssue, _ move: SprintMove, in plan: SprintPlan) -> String? {
        // Only the moved issue changes its place among the others, so no other pair can go wrong.
        let pairs = plan.waitingPairs.filter { $0.firstIssueID == issue.id || $0.waitingIssueID == issue.id }
        guard !pairs.isEmpty else { return nil }
        let order = SprintOrder(of: plan, after: move)
        guard let pair = pairs.first(where: { !order.isRight(for: $0) }) else { return nil }
        let isMovedOneWaiting = pair.waitingIssueID == issue.id
        let otherID = isMovedOneWaiting ? pair.firstIssueID : pair.waitingIssueID
        let otherGroupID = plan.issue(otherID)?.groupID
        if otherGroupID == move.destination.groupID {
            return isMovedOneWaiting ? "\(issue.id) waits for \(otherID): below it only" : "\(otherID) waits for \(issue.id): above it only"
        }
        let place = otherGroupID.map { $0.isBacklog ? "the backlog" : plan.name(of: $0) } ?? ""
        return isMovedOneWaiting ? "\(issue.id) waits for \(otherID) in \(place)" : "\(otherID) in \(place) waits for \(issue.id)"
    }

    /// For a menu or a key, which name a group and no place in it: the allowed place that is nearest to one of its ends.
    /// - Returns: the move, or why there is none.
    static func moveToNearestAllowedPlace(
        of issueID: SprintIssue.ID, to groupID: SprintGroupID, from end: SprintGroupEnd, in plan: SprintPlan
    ) -> Result<SprintMove, SprintRefusal> {
        let nextIssueIDs: [SprintIssue.ID?] = (plan.group(groupID)?.issues.map(\.id) ?? []) + [nil]
        var firstReason: String?
        for nextIssueID in end == .top ? nextIssueIDs : nextIssueIDs.reversed() {
            // No move: this is the place the issue has, and all those nearer to the end refuse it.
            guard let move = SprintMove(itemID: issueID, toGroupID: groupID, beforeItemID: nextIssueID, in: plan.groups, items: \.issues)
            else { return .failure(SprintRefusal(reason: firstReason ?? "\(issueID) is there already")) }
            guard let reason = refusalReason(for: move, in: plan) else { return .success(move) }
            firstReason = firstReason ?? reason
        }
        return .failure(SprintRefusal(reason: firstReason ?? "\(issueID) is there already"))
    }

    /// The moves that end the active sprint: its open issues go to the top of the next one, in their order.
    static func movesCompletingSprint(_ sprintID: Sprint.ID, nextSprintID: Sprint.ID, in plan: SprintPlan) -> [SprintMove] {
        var plan = plan
        let topIssueID = plan.group(.sprint(nextSprintID))?.issues.first?.id
        let openIssues = plan.group(.sprint(sprintID))?.issues.filter { !$0.isDone } ?? []
        return openIssues.compactMap { issue in
            SprintMove(itemID: issue.id, toGroupID: .sprint(nextSprintID), beforeItemID: topIssueID, in: plan.groups, items: \.issues)
                .flatMap { plan.apply($0) }
        }
    }
}

nonisolated enum SprintGroupEnd: Sendable {
    case top, bottom
}

nonisolated struct SprintRefusal: Error, Equatable {
    let reason: String
}

/// The order of all issues, by their ids alone: light enough to make anew for each place that is asked about.
nonisolated struct SprintOrder {
    private struct Place {
        /// The sprints count from the first one. The whole backlog comes after all of them.
        let sprintIndex: Int
        let groupID: SprintGroupID
        let indexInGroup: Int
    }

    private var placesByIssueID: [SprintIssue.ID: Place] = [:]

    init(of plan: SprintPlan, after move: SprintMove) {
        for (groupIndex, group) in plan.groups.enumerated() {
            var issueIDs = group.issues.map(\.id).filter { $0 != move.itemID }
            if group.id == move.destination.groupID {
                let index = move.destination.nextItemID.flatMap(issueIDs.firstIndex(of:)) ?? issueIDs.endIndex
                issueIDs.insert(move.itemID, at: index)
            }
            for (index, id) in issueIDs.enumerated() {
                placesByIssueID[id] = Place(sprintIndex: min(groupIndex, plan.sprints.count), groupID: group.id, indexInGroup: index)
            }
        }
    }

    /// Whether the issue that waits comes after the one it waits for. Two epics of the backlog have no order.
    func isRight(for pair: SprintWaitingPair) -> Bool {
        guard let first = placesByIssueID[pair.firstIssueID], let waiting = placesByIssueID[pair.waitingIssueID] else { return true }
        if first.groupID == waiting.groupID { return first.indexInGroup < waiting.indexInGroup }
        return first.sprintIndex <= waiting.sprintIndex
    }
}
