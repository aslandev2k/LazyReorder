import LazyReorder

/// What may go where. The drag, the menu and the keys all ask here.
nonisolated enum SprintRule {
    /// Why a move is refused, in the words the page shows: first why, then what would work. "This one" is the issue in
    /// the hand, or the selected one. `nil`: the move may be made.
    static func refusalReason(for move: SprintMove, in plan: SprintPlan) -> String? {
        guard let issue = plan.issue(move.itemID) else { return "This issue is not in the plan any more." }
        if let reason = lockReason(for: issue, in: plan) { return reason }
        if move.destination.groupID != move.source.groupID {
            if let reason = groupRefusalReason(for: issue, movedTo: move.destination.groupID, in: plan) { return reason }
        }
        return waitingReason(for: issue, move, in: plan)
    }

    /// Why an issue stays where it is, whatever the place.
    static func lockReason(for issue: SprintIssue, in plan: SprintPlan) -> String? {
        if case .sprint(let id) = issue.groupID, let sprint = plan.sprint(id), sprint.state == .completed {
            return "\(sprint.name) is finished, so its issues stay where they are."
        }
        return issue.isDone ? "This one is done, so it stays in \(plan.name(of: issue.groupID))." : nil
    }

    /// Why a sprint takes no issue at all.
    static func closedReason(for sprint: Sprint) -> String? {
        sprint.state == .completed ? "\(sprint.name) is finished and takes nothing more. Choose a later one." : nil
    }

    /// What the group as a whole says, whatever the place in it.
    private static func groupRefusalReason(for issue: SprintIssue, movedTo groupID: SprintGroupID, in plan: SprintPlan) -> String? {
        switch groupID {
        case .backlog(let epic):
            return epic == issue.epic ? nil : "This one belongs to \(issue.epic.rawValue). Drop it there, or into a sprint."
        case .sprint(let id):
            guard let sprint = plan.sprint(id), let group = plan.group(groupID) else { return "This sprint is not in the plan any more." }
            if let reason = closedReason(for: sprint) { return reason }
            guard let points = issue.points else { return "This one has no estimate yet. Click Estimate on its card first." }
            if sprint.state == .active, group.points + points > sprint.capacity {
                let room = max(sprint.capacity - group.points, 0)
                let why = room == 0 ? "\(sprint.name) is full, and this one has \(SprintWords.points(points))."
                    : "\(sprint.name) has room for \(SprintWords.points(room)), and this one has \(points)."
                let hasLaterSprint = plan.sprints.last?.id != sprint.id
                return "\(why) Move something out first\(hasLaterSprint ? ", or choose a later sprint" : "")."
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
        guard let other = plan.issue(isMovedOneWaiting ? pair.firstIssueID : pair.waitingIssueID) else { return nil }
        let title = SprintWords.quoted(other.title)
        if other.groupID == move.destination.groupID {
            return isMovedOneWaiting ? "This one waits for \(title). Drop it below that one."
                : "\(title) waits for this one. Drop it above that one."
        }
        if other.groupID.isBacklog { return "This one waits for \(title), still in the backlog. Plan that one first." }
        let place = plan.name(of: other.groupID)
        return isMovedOneWaiting ? "This one waits for \(title) in \(place). Drop it below that one, or in a later sprint."
            : "\(title) in \(place) waits for this one. Drop it above that one, or in an earlier sprint."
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
            else { return .failure(SprintRefusal(reason: firstReason ?? alreadyThereReason)) }
            guard let reason = refusalReason(for: move, in: plan) else { return .success(move) }
            firstReason = firstReason ?? reason
        }
        return .failure(SprintRefusal(reason: firstReason ?? alreadyThereReason))
    }

    private static let alreadyThereReason = "It is there already."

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
