/// How long a held item has been on the heading of a group that may open. A plain rule: it is told the heading under
/// the pointer and the time, and knows no list and no clock.
nonisolated struct HeadingHold<GroupID: Hashable> {
    /// The heading that is counted, and since when.
    private(set) var held: (group: GroupID, since: ContinuousClock.Instant)?

    /// - Parameters:
    ///   - heading: the heading the pointer is on, of a group that may open. `nil`: none.
    ///   - wait: how long the item has to be held there.
    ///   - isScrolling: whether the list scrolls by itself: then no group opens.
    /// - Returns: how much longer it has to be held. Zero or less: the group opens now. `nil`: nothing is counted.
    mutating func left(on heading: GroupID?, after wait: Duration, isScrolling: Bool, at now: ContinuousClock.Instant) -> Duration? {
        guard let heading, !isScrolling else {
            held = nil
            return nil
        }
        // Another heading, or back on one: from the start.
        if held?.group != heading { held = (heading, now) }
        return held.map { wait - (now - $0.since) }
    }
}
