/// One issue that has to be finished before another one can start.
nonisolated struct SprintWaitingPair: Hashable, Sendable {
    let firstIssueID: SprintIssue.ID
    let waitingIssueID: SprintIssue.ID
}

/// What one row draws of the leader line from an issue down to the one that waits for it. Each row draws its own part,
/// so the line is right in the first frame after a drop, and only rows that are seen draw any of it.
nonisolated struct SprintLeaderPart: Hashable, Sendable {
    enum Kind: Sendable {
        /// The line starts here, at the issue the other one waits for.
        case start
        case through
        /// The line ends here, at the issue that waits.
        case end
    }

    let kind: Kind
    /// Lines that run side by side have lanes of their own, from 0.
    let lane: Int

    static let laneCount = 2

    /// The parts of each row, for the pairs whose two issues are in one group.
    static func parts(for pairs: [SprintWaitingPair], in groups: [SprintPlanGroup]) -> [SprintIssue.ID: [SprintLeaderPart]] {
        var parts: [SprintIssue.ID: [SprintLeaderPart]] = [:]
        for group in groups {
            let ids = group.issues.map(\.id)
            let spans = pairs.compactMap { pair -> ClosedRange<Int>? in
                guard let first = ids.firstIndex(of: pair.firstIssueID), let waiting = ids.firstIndex(of: pair.waitingIssueID),
                      first < waiting else { return nil }
                return first...waiting
            }
            .sorted { ($0.lowerBound, $0.upperBound) < ($1.lowerBound, $1.upperBound) }
            var lastRowOfLane = [Int](repeating: -1, count: laneCount)
            for span in spans {
                // More lines side by side than there are lanes share the last one.
                let lane = lastRowOfLane.firstIndex { $0 < span.lowerBound } ?? laneCount - 1
                lastRowOfLane[lane] = max(lastRowOfLane[lane], span.upperBound)
                for index in span {
                    let kind: Kind = index == span.lowerBound ? .start : index == span.upperBound ? .end : .through
                    parts[ids[index], default: []].append(SprintLeaderPart(kind: kind, lane: lane))
                }
            }
        }
        return parts
    }
}
