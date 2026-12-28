import LazyReorder

typealias TripMove = LazyReorderMove<TripEntry.ID, TripGroup.ID>

/// What may go where. The drag, the menu and the keys all ask here, so they all give the same answer and the same words.
nonisolated enum TripRules {
    static let latestEnd = TripTime(23)

    /// Why a move can't be made, in words for the one who plans, or `nil`: it can.
    static func refusalReason(for entry: TripEntry, _ move: TripMove, in groups: [TripGroup]) -> String? {
        guard !entry.isBooked else { return bookedReason(entry) }
        guard let group = groups.first(where: { $0.id == move.destination.groupID }) else { return "There is no such day." }
        // Ideas are kept in any order. The day an entry leaves needs no look: without it, all after it is earlier.
        guard let day = group.day else { return nil }
        if move.wasDroppedOnHeading { return refusalReason(for: entry, anywhereIn: group, of: groups) }
        let others = group.entries.filter { $0.id != entry.id }
        let index = move.destination.nextItemID.flatMap { id in others.firstIndex { $0.id == id } } ?? others.count
        guard let reason = refusalReason(for: entry, at: index, among: others, on: day) else { return nil }
        return withSuggestion(reason, for: entry, in: group, of: groups)
    }

    /// For a drop on a heading, a menu or a key: no place was chosen, so any that is right will do.
    static func refusalReason(for entry: TripEntry, anywhereIn group: TripGroup, of groups: [TripGroup]) -> String? {
        guard let day = group.day, firstAllowedIndex(for: entry, in: group) == nil else { return nil }
        return withSuggestion(closedReason(entry, on: day.weekday) ?? "\(day.weekday.name) has no room for this.", for: entry, in: group, of: groups)
    }

    static func bookedReason(_ entry: TripEntry) -> String { "\(entry.place) is booked, so it stays where it is." }

    /// Says also what would work: another time of the same day, or else another day.
    private static func withSuggestion(_ reason: String, for entry: TripEntry, in group: TripGroup, of groups: [TripGroup]) -> String {
        if let day = group.day {
            let others = group.entries.filter { $0.id != entry.id }, ownIndex = group.entries.firstIndex { $0.id == entry.id }
            if let index = (0...others.count).first(where: { $0 != ownIndex && refusalReason(for: entry, at: $0, among: others, on: day) == nil }) {
                var entries = others
                entries.insert(entry, at: index)
                return "\(reason) It would fit at \(tripVisits(of: entries, dayStarts: day.starts)[index].starts.text)."
            }
        }
        let otherDay = groups.first { other in
            other.day != nil && other.id != group.id && !other.entries.contains { $0.id == entry.id } && firstAllowedIndex(for: entry, in: other) != nil
        }
        return otherDay.map { "\(reason) \($0.title) has room for it." } ?? reason
    }

    /// The day as it would be, and the first thing on it that breaks.
    /// - Parameters:
    ///   - index: among the other entries of that day.
    static func refusalReason(for entry: TripEntry, at index: Int, among others: [TripEntry], on day: TripDay) -> String? {
        if let arrival = others.lastIndex(where: { $0.booking?.role == .arrival }), index <= arrival { return "Nothing fits before the flight lands." }
        if let departure = others.firstIndex(where: { $0.booking?.role == .departure }), index > departure { return "By then you are on the flight home." }
        if let reason = closedReason(entry, on: day.weekday) { return reason }
        var entries = others
        entries.insert(entry, at: index)
        for (entry, visit) in zip(entries, tripVisits(of: entries, dayStarts: day.starts)) {
            if let booking = entry.booking, visit.arrives > booking.time {
                return "\(booking.phrase) at \(booking.time.text), and you would arrive at \(visit.arrives.text)."
            }
            if let closes = entry.closes, visit.starts >= closes {
                return "\(entry.place) closes at \(closes.text), and you would arrive at \(visit.starts.text)."
            }
            if visit.ends > latestEnd {
                return "\(entry.place) would take until \(clockText(visit.ends)), and a day ends by \(latestEnd.text)."
            }
        }
        return nil
    }

    /// The first place of a day that is right for an entry, among the others of that day.
    /// - Parameter fromEnd: the last such place instead.
    static func firstAllowedIndex(for entry: TripEntry, in group: TripGroup, fromEnd: Bool = false) -> Int? {
        let others = group.entries.filter { $0.id != entry.id }
        guard let day = group.day else { return fromEnd ? others.count : 0 }
        let indices = Array(0...others.count)
        return (fromEnd ? indices.reversed() : indices).first { refusalReason(for: entry, at: $0, among: others, on: day) == nil }
    }

    /// The move to the first place that is right, for a drop on a heading, a menu or a key: `nil` when there is none.
    static func moveToFirstAllowedPlace(of entry: TripEntry, in group: TripGroup, of groups: [TripGroup], fromEnd: Bool = false) -> TripMove? {
        guard let index = firstAllowedIndex(for: entry, in: group, fromEnd: fromEnd) else { return nil }
        let others = group.entries.filter { $0.id != entry.id }
        let nextID = others.indices.contains(index) ? others[index].id : nil
        return TripMove(itemID: entry.id, toGroupID: group.id, beforeItemID: nextID, in: groups, items: \.entries)
    }

    private static func closedReason(_ entry: TripEntry, on weekday: TripWeekday) -> String? {
        entry.closedOn.contains(weekday) ? "\(entry.place) is closed on \(weekday.name)s." : nil
    }

    /// After midnight the hours start again.
    private static func clockText(_ time: TripTime) -> String { TripTime(minutes: time.minutes % (24 * 60)).text }
}
