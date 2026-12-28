import Foundation

/// How one gets from an entry to the next one.
nonisolated struct TripWay: Equatable, Sendable {
    let minutes: Int
    let isOnFoot: Bool

    /// Worked out from the map: on foot as long as that takes 25 minutes at most, else by tram or metro.
    init(from start: TripArea, to end: TripArea) {
        let kilometers = hypot(end.east - start.east, end.north - start.north)
        // The hills and corners make a way longer than the line on the map.
        let minutesOnFoot = kilometers * 17
        isOnFoot = minutesOnFoot <= 25
        let exact = isOnFoot ? max(minutesOnFoot, 1) : 8 + kilometers * 3
        minutes = Int((exact / 5).rounded(.up)) * 5
    }

    var text: String { "\(minutes) min \(isOnFoot ? "on foot" : "by tram or metro")" }
}

/// When an entry begins and ends on its day.
nonisolated struct TripVisit: Equatable, Sendable {
    let entryID: TripEntry.ID
    /// From the entry before it. `nil` for the first one: the day begins there.
    let way: TripWay?
    let arrives: TripTime
    /// Later than one arrives where it opens later, or is booked for later. A booked one starts when it is booked for,
    /// also when one arrives too late for it.
    let starts: TripTime
    let ends: TripTime

    var minutesToSpare: Int { max(0, starts - arrives) }
}

/// The times of a day, worked out from the order of its entries and from nothing else.
nonisolated func tripVisits(of entries: [TripEntry], dayStarts: TripTime) -> [TripVisit] {
    var visits: [TripVisit] = []
    var now = dayStarts
    for (index, entry) in entries.enumerated() {
        let way = index == 0 ? nil : TripWay(from: entries[index - 1].area, to: entry.area)
        let arrives = now + (way?.minutes ?? 0)
        let starts = entry.booking?.time ?? max(arrives, entry.opens ?? arrives)
        let ends = starts + entry.minutes
        visits.append(TripVisit(entryID: entry.id, way: way, arrives: arrives, starts: starts, ends: ends))
        now = ends
    }
    return visits
}

/// A day with its times and its sums, worked out once for all the views that show it.
nonisolated struct TripSchedule: Equatable, Sendable {
    let visits: [TripVisit]
    let ends: TripTime
    let price: Int
    let minutesOnFoot: Int

    init(entries: [TripEntry], day: TripDay) {
        visits = tripVisits(of: entries, dayStarts: day.starts)
        ends = visits.last?.ends ?? day.starts
        price = entries.reduce(0) { $0 + $1.price }
        minutesOnFoot = visits.reduce(0) { $0 + ($1.way.map { $0.isOnFoot ? $0.minutes : 0 } ?? 0) }
    }
}
