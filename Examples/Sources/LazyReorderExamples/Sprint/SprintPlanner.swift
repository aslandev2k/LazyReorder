import LazyReorder
import Observation

/// The page's state: the plan, its undo, what is selected and what is held. Each view reads only what it shows, so
/// that a held issue evaluates the capacity bars and nothing else.
@Observable final class SprintPlanner {
    private(set) var plan = SprintPlan.start
    /// What the line at the bottom says. A hint for the first time, until something was moved.
    private(set) var note = SprintNote(text: "Drag an issue into a sprint and watch its bar fill up.", kind: .hint)
    private(set) var changeLog = SprintChangeLog()
    private var undoStack = UndoStack<SprintPlan>()

    var openGroupIDs = SprintPlanner.openGroupIDsAtStart
    private(set) var selectedIssueID: SprintIssue.ID?
    /// Counts the clicks on rows: with each the keys belong to the plan again, also with one on the selected row.
    private(set) var rowClickCount = 0
    var searchText = ""

    /// The issue in the hand, and whether it is over a place that refuses it.
    private(set) var heldIssue: SprintIssue?
    private var refusingGroupID: SprintGroupID?
    var isHeldIssueRefused: Bool { refusingGroupID != nil }
    var heldIssueRefusalReason: String? { refusingGroupID.flatMap(refusals.refusalReason) }
    let refusals = RefusalReasons<SprintGroupID>()

    /// The row that a menu or a key asks the lists to show.
    private(set) var rowToShow: SprintRowToShow?

    /// The next sprint and not the one that runs: it is the one to plan, and it needs a look. So all three bars are in view.
    private static let openGroupIDsAtStart: Set<SprintGroupID> = [
        .sprint(25), .backlog(.offline), .backlog(.gates), .backlog(.timetables), .backlog(.refunds),
    ]

    var canUndo: Bool { undoStack.canUndo }
    var canRedo: Bool { undoStack.canRedo }

    // MARK: Moves

    /// A drop, a menu and a key all end here: the data at once, then what tells of it.
    func perform(_ move: SprintMove) {
        guard let move = plan.apply(move) else { return }
        // Dropped among the rows of a group that the drag had opened: it stays open, so that the row stays in view.
        // Dropped on the heading, the bar there shows the issue, and the group stays closed.
        if !move.wasDroppedOnHeading { openGroupIDs.insert(move.destination.groupID) }
        undoStack.record(move) { move, plan in plan.apply(move) }
        tell(of: change(by: move))
    }

    private func change(by move: SprintMove) -> SprintChange {
        let title = plan.issue(move.itemID).map { SprintWords.quoted($0.title) } ?? ""
        func text(_ groupID: SprintGroupID) -> String { groupID.isBacklog ? "\(plan.name(of: groupID)) in the backlog" : plan.name(of: groupID) }
        let groupID = move.destination.groupID
        guard groupID != move.source.groupID else {
            return SprintChange(doneText: "Moved \(title) within \(text(groupID)).", undoneText: "\(title) is back where it was.")
        }
        var doneText = "Moved \(title) to \(text(groupID))."
        if case .sprint(let id) = groupID, let sprint = plan.sprint(id), let group = plan.group(groupID), group.points > sprint.capacity {
            doneText += " It now has \(SprintWords.points(group.points - sprint.capacity)) too many."
        }
        return SprintChange(doneText: doneText, undoneText: "\(title) is back in \(text(move.source.groupID)).")
    }

    private func tell(of change: SprintChange) {
        changeLog.add(change)
        note = SprintNote(text: change.doneText, kind: .done)
    }

    private func tellRefusal(_ reason: String) { note = SprintNote(text: "Nothing moved. \(reason)", kind: .refusal) }

    func refusalReason(for move: SprintMove) -> String? { SprintRule.refusalReason(for: move, in: plan) }

    /// For the menu and the keys: to the allowed place nearest to an end of the group.
    func move(_ issueID: SprintIssue.ID, to groupID: SprintGroupID, from end: SprintGroupEnd) {
        switch SprintRule.moveToNearestAllowedPlace(of: issueID, to: groupID, from: end, in: plan) {
        case .success(let move): performAndShow(move)
        case .failure(let refusal): tellRefusal(refusal.reason)
        }
    }

    func move(_ issueID: SprintIssue.ID, stepsForwardInGroup steps: Int) {
        guard let move = SprintMove(itemID: issueID, stepsForwardInGroup: steps, in: plan.groups, items: \.issues) else { return }
        if let reason = refusalReason(for: move) {
            tellRefusal(reason)
        } else {
            performAndShow(move)
        }
    }

    func moveToBacklog(_ issueID: SprintIssue.ID) {
        guard let issue = plan.issue(issueID) else { return }
        move(issueID, to: .backlog(issue.epic), from: .top)
    }

    /// One stop earlier or later: from sprint to sprint, and after the last one the backlog.
    func moveToNextGroup(_ issueID: SprintIssue.ID, isLater: Bool) {
        guard let issue = plan.issue(issueID) else { return }
        let stops = plan.sprints.map { SprintGroupID.sprint($0.id) } + [.backlog(issue.epic)]
        guard let index = stops.firstIndex(of: issue.groupID) else { return }
        let nextIndex = index + (isLater ? 1 : -1)
        guard stops.indices.contains(nextIndex) else { return }
        move(issueID, to: stops[nextIndex], from: stops[nextIndex].isBacklog ? .top : .bottom)
    }

    private func performAndShow(_ move: SprintMove) {
        perform(move)
        selectedIssueID = move.itemID
        show(move.itemID)
    }

    // MARK: Points, and the end of a sprint

    func setPoints(_ points: Int?, of issueID: SprintIssue.ID) {
        guard let issue = plan.issue(issueID), issue.points != points, SprintRule.lockReason(for: issue, in: plan) == nil else { return }
        let oldPoints = issue.points
        plan.setPoints(points, of: issueID)
        undoStack.record(undo: { $0.setPoints(oldPoints, of: issueID) }, redo: { $0.setPoints(points, of: issueID) })
        let title = SprintWords.quoted(issue.title)
        tell(of: SprintChange(
            doneText: points.map { "Estimated \(title) at \(SprintWords.points($0))." } ?? "Took the estimate off \(title).",
            undoneText: oldPoints.map { "\(title) has \(SprintWords.points($0)) again." } ?? "\(title) has no estimate again."
        ))
    }

    /// The sprint that can be completed now, and the one that starts then.
    var sprintToComplete: (active: Sprint, next: Sprint)? {
        guard let index = plan.sprints.firstIndex(where: { $0.state == .active }), index + 1 < plan.sprints.count else { return nil }
        return (plan.sprints[index], plan.sprints[index + 1])
    }

    /// Several moves and two changes of state, and one step to undo.
    func completeActiveSprint() {
        guard let (active, next) = sprintToComplete else { return }
        let moves = SprintRule.movesCompletingSprint(active.id, nextSprintID: next.id, in: plan)
        func complete(_ plan: inout SprintPlan) {
            for move in moves { plan.apply(move) }
            plan.setState(.completed, of: active.id)
            plan.setState(.active, of: next.id)
        }
        complete(&plan)
        showActiveSprint(insteadOf: active.id)
        undoStack.record(
            undo: { plan in
                plan.setState(next.state, of: next.id)
                plan.setState(active.state, of: active.id)
                for move in moves.reversed() { plan.apply(move.reversedMove) }
            },
            redo: complete
        )
        let went = moves.isEmpty ? "" : " \(SprintWords.issues(moves.count)) went on to \(next.name)."
        tell(of: SprintChange(doneText: "\(active.name) is finished.\(went)", undoneText: "\(active.name) is open again, as it was."))
    }

    /// Closes the sprint that is over and opens the one that is active now, also when that comes from an undo or a redo.
    private func showActiveSprint(insteadOf previousSprintID: Sprint.ID?) {
        guard let activeID = activeSprintID, activeID != previousSprintID else { return }
        openGroupIDs.insert(.sprint(activeID))
        if let previousSprintID, plan.sprint(previousSprintID)?.state == .completed { openGroupIDs.remove(.sprint(previousSprintID)) }
    }

    private var activeSprintID: Sprint.ID? { plan.sprints.first { $0.state == .active }?.id }

    // MARK: Undo

    // While an issue is held the plan stays as it is: rows that move under the pointer change where it lands.
    func undo() {
        guard canUndo, heldIssue == nil else { return }
        let previousSprintID = activeSprintID
        undoStack.undo(in: &plan)
        showActiveSprint(insteadOf: previousSprintID)
        if let change = changeLog.takeBack() { note = SprintNote(text: change.undoneText, kind: .done) }
    }

    func redo() {
        guard canRedo, heldIssue == nil else { return }
        let previousSprintID = activeSprintID
        undoStack.redo(in: &plan)
        showActiveSprint(insteadOf: previousSprintID)
        if let change = changeLog.putBack() { note = SprintNote(text: change.doneText, kind: .done) }
    }

    func startOver() {
        plan = .start
        undoStack = UndoStack()
        changeLog = SprintChangeLog()
        openGroupIDs = Self.openGroupIDsAtStart
        selectedIssueID = nil
        searchText = ""
        note = SprintNote(text: "The plan is as it was at the start.", kind: .done)
    }

    // MARK: A drag

    func follow(_ drag: LazyReorderDrag<SprintIssue.ID, SprintGroupID>) {
        if drag.isInProgress {
            if drag.event == .began { heldIssue = plan.issue(drag.itemID) }
            refusingGroupID = drag.targetAcceptsHeldItem ? nil : drag.targetedGroupID
        } else {
            // Let go where it is refused: the reason stays to be read, now in the line at the bottom.
            if drag.event == .droppedWithoutMove, isHeldIssueRefused, let reason = drag.targetedGroupIDBeforeChange.flatMap(refusals.refusalReason) {
                tellRefusal(reason)
            }
            heldIssue = nil
            refusingGroupID = nil
            refusals.forgetReasons()
        }
    }

    // MARK: Selection and search

    func click(_ issueID: SprintIssue.ID) {
        selectedIssueID = issueID
        rowClickCount += 1
    }

    /// Shows an issue that was clicked in the bar of its sprint: its card, also in a sprint that was closed.
    func showIssue(_ issueID: SprintIssue.ID) {
        guard let groupID = plan.issue(issueID)?.groupID else { return }
        openGroupIDs.insert(groupID)
        rowClickCount += 1
        select(issueID)
    }

    /// Marks what one person works on, and with a second click no more.
    func toggleSearch(for person: String) { searchText = searchText == person ? "" : person }

    /// The issues whose rows the lists show, in their order, at the left or at the right.
    private func shownIssueIDs(inBacklog isBacklog: Bool) -> [SprintIssue.ID] {
        plan.groups.filter { $0.id.isBacklog == isBacklog && openGroupIDs.contains($0.id) }.flatMap(\.issues).map(\.id)
    }

    func selectNext(isLater: Bool) {
        let isBacklog = selectedIssueID.flatMap(plan.issue)?.groupID.isBacklog ?? false
        let ids = shownIssueIDs(inBacklog: isBacklog)
        guard let index = selectedIssueID.flatMap(ids.firstIndex(of:)) else { return select(ids.first) }
        let nextIndex = index + (isLater ? 1 : -1)
        if ids.indices.contains(nextIndex) { select(ids[nextIndex]) }
    }

    func selectInOtherList(isBacklog: Bool) {
        guard selectedIssueID.flatMap(plan.issue)?.groupID.isBacklog != isBacklog else { return }
        select(shownIssueIDs(inBacklog: isBacklog).first)
    }

    private func select(_ issueID: SprintIssue.ID?) {
        guard let issueID else { return }
        selectedIssueID = issueID
        show(issueID)
    }

    private func show(_ issueID: SprintIssue.ID) {
        guard let issue = plan.issue(issueID) else { return }
        let ids = shownIssueIDs(inBacklog: issue.groupID.isBacklog)
        guard let index = ids.firstIndex(of: issueID) else { return }
        rowToShow = SprintRowToShow(
            issueID: issueID, twoRowsAboveID: index >= 2 ? ids[index - 2] : nil, isInBacklog: issue.groupID.isBacklog,
            requestNumber: (rowToShow?.requestNumber ?? 0) + 1
        )
    }

    private func isFound(_ issue: SprintIssue) -> Bool {
        [issue.id, issue.title, issue.person, issue.epic.rawValue, issue.kind.rawValue].contains { $0.localizedStandardContains(searchText) }
    }

    /// Whether a row is drawn faint, as it is not what is looked for. It keeps its place: the order is the plan.
    func isFaint(_ issue: SprintIssue) -> Bool { !searchText.isEmpty && !isFound(issue) }

    /// Whether the title of a row is marked, as it is what is looked for.
    func isMarkedAsFound(_ issue: SprintIssue) -> Bool { !searchText.isEmpty && isFound(issue) }

    var foundIssueIDs: [SprintIssue.ID] {
        searchText.isEmpty ? [] : plan.groups.flatMap(\.issues).filter(isFound).map(\.id)
    }

    /// The next issue that is found, after the selected one, with its group opened.
    func selectNextFound() {
        let ids = foundIssueIDs
        guard !ids.isEmpty else { return }
        let index = selectedIssueID.flatMap(ids.firstIndex(of:)).map { ($0 + 1) % ids.count } ?? 0
        if let groupID = plan.issue(ids[index])?.groupID { openGroupIDs.insert(groupID) }
        select(ids[index])
    }
}

/// What the line at the bottom says of the last drag, menu or key.
nonisolated struct SprintNote: Equatable {
    enum Kind: Sendable {
        case hint, done, refusal
    }

    let text: String
    let kind: Kind
}

nonisolated struct SprintRowToShow: Equatable {
    let issueID: SprintIssue.ID
    /// With this row in view the wanted one is not under a heading that stays in view. `nil`: it is near the top.
    let twoRowsAboveID: SprintIssue.ID?
    let isInBacklog: Bool
    /// The same row can be asked for twice.
    let requestNumber: Int
}

/// One step of the undo, in the words for when it is made and for when it is taken back.
nonisolated struct SprintChange: Equatable {
    let doneText: String
    let undoneText: String
}

/// What the steps of the undo are told as.
nonisolated struct SprintChangeLog: Equatable {
    private(set) var all: [SprintChange] = []
    /// How many of them stand. Those after it were undone, and can be redone.
    private(set) var standingCount = 0

    mutating func add(_ change: SprintChange) {
        all.removeSubrange(standingCount...)
        all.append(change)
        standingCount += 1
    }

    mutating func takeBack() -> SprintChange? {
        guard standingCount > 0 else { return nil }
        standingCount -= 1
        return all[standingCount]
    }

    mutating func putBack() -> SprintChange? {
        guard standingCount < all.count else { return nil }
        standingCount += 1
        return all[standingCount - 1]
    }
}
