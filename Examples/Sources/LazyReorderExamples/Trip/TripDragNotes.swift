import LazyReorder
import SwiftUI

/// What the page itself has to know while an entry is held: when it would start at each place, and which one the line is
/// at. Only the small views that show it read it, never one that holds a list, which would build all its rows again.
@Observable final class TripDragNotes {
    /// What a day would be like with the held entry at one place of it.
    struct Landing: Equatable {
        let starts: TripTime
        let ends: TripTime
        /// All of the day as it would be, the held entry in it.
        let visits: [TripVisit]
        var dayEnds: TripTime { visits.last?.ends ?? ends }
    }

    /// Where the line is: at which edge of which row.
    private struct Line: Hashable {
        let entryID: TripEntry.ID
        let isAboveIt: Bool
    }

    /// The group the held entry is over, where that does not take it.
    private(set) var refusingGroupID: TripGroup.ID?
    var isRefused: Bool { refusingGroupID != nil }
    /// The days that have a place for the held entry somewhere, not only at their end.
    private(set) var dayIDsWithPlace: Set<TripGroup.ID> = []
    private var line: Line?
    private var landings: [Line: Landing] = [:]
    /// For a drop on a heading, or into an empty day.
    private var firstLandings: [TripGroup.ID: Landing] = [:]

    /// Worked out once, when an entry is taken: the data stay as they are while it is held.
    func follow(_ drag: LazyReorderDrag<TripEntry.ID, TripGroup.ID>, in groups: [TripGroup]) {
        guard drag.isInProgress else { return forget() }
        let refusingGroupID = drag.targetAcceptsHeldItem ? nil : drag.targetedGroupID
        if self.refusingGroupID != refusingGroupID { self.refusingGroupID = refusingGroupID }
        guard drag.event == .began, let held = groups.lazy.flatMap(\.entries).first(where: { $0.id == drag.itemID }) else { return }
        for group in groups {
            guard let day = group.day else { continue }
            let others = group.entries.filter { $0.id != held.id }
            func landing(at index: Int) -> Landing {
                var entries = others
                entries.insert(held, at: index)
                let visits = tripVisits(of: entries, dayStarts: day.starts)
                return Landing(starts: visits[index].starts, ends: visits[index].ends, visits: visits)
            }
            for (index, entry) in others.enumerated() {
                landings[Line(entryID: entry.id, isAboveIt: true)] = landing(at: index)
                landings[Line(entryID: entry.id, isAboveIt: false)] = landing(at: index + 1)
            }
            if let ownIndex = group.entries.firstIndex(of: held) {
                // Its own row: at either edge it stays where it is.
                for isAboveIt in [true, false] { landings[Line(entryID: held.id, isAboveIt: isAboveIt)] = landing(at: ownIndex) }
            }
            if let index = TripRules.firstAllowedIndex(for: held, in: group) {
                dayIDsWithPlace.insert(group.id)
                firstLandings[group.id] = landing(at: index)
            }
        }
    }

    /// Told by each row of the line at it. The row it left and the one it came to can tell in any order.
    func noteLine(at edge: VerticalEdge?, of entryID: TripEntry.ID) {
        let next = edge.map { Line(entryID: entryID, isAboveIt: $0 == .top) }
        if next != nil { line = next } else if line?.entryID == entryID { line = nil }
    }

    /// Where the entry would land at the line. `nil` in a list of ideas, which has no times.
    var landingAtLine: Landing? { line.flatMap { landings[$0] } }

    func firstLanding(inDay groupID: TripGroup.ID) -> Landing? { firstLandings[groupID] }

    private func forget() {
        refusingGroupID = nil
        dayIDsWithPlace = []
        line = nil
        landings = [:]
        firstLandings = [:]
    }
}
