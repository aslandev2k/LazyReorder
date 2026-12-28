import Foundation

/// A time of a day, in whole minutes since midnight.
nonisolated struct TripTime: Hashable, Comparable, Sendable {
    let minutes: Int

    init(minutes: Int) { self.minutes = minutes }
    init(_ hour: Int, _ minute: Int = 0) { minutes = hour * 60 + minute }

    static func < (left: Self, right: Self) -> Bool { left.minutes < right.minutes }
    static func + (time: Self, minutes: Int) -> Self { Self(minutes: time.minutes + minutes) }
    static func - (later: Self, earlier: Self) -> Int { later.minutes - earlier.minutes }

    /// "09:05"
    var text: String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    /// "1 h 30", "45 min"
    static func lengthText(minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest)"
    }
}

nonisolated enum TripWeekday: String, CaseIterable, Sendable {
    case monday, tuesday, wednesday, thursday, friday, saturday, sunday

    var name: String { rawValue.capitalized }
}

/// A part of the city, with where it lies: so many kilometers east and north of the Baixa, the lower town.
nonisolated struct TripArea: Hashable, Sendable {
    let name: String
    let east: Double
    let north: Double
}

nonisolated enum TripKind: String, Sendable {
    case travel, sight, food, outdoors, indoors

    var name: String { rawValue.capitalized }
}

/// Something to do: an idea, or part of a day once it is planned.
nonisolated struct TripEntry: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    /// How a sentence speaks of it: "The tile museum".
    let place: String
    let kind: TripKind
    let area: TripArea
    let minutes: Int
    var price = 0
    /// Between these one can go in. `nil`: at any time.
    var opens: TripTime?
    var closes: TripTime?
    var closedOn: Set<TripWeekday> = []
    /// Booked for this time: it stays where it is, and all before it must be over by then.
    var booking: Booking?
    /// A tip, for a page with room for it.
    let tip: String

    struct Booking: Equatable, Sendable {
        let time: TripTime
        /// "The boat leaves", said with the time behind it.
        let phrase: String
        var role = Role.duringTheTrip

        enum Role: Sendable { case arrival, duringTheTrip, departure }
    }

    var isBooked: Bool { booking != nil }

    /// "10:00 to 18:00", "Booked", "Always open"
    var hoursText: String {
        if isBooked { return "booked" }
        return switch (opens, closes) {
        case (let opens?, let closes?): "\(opens.text) to \(closes.text)"
        case (let opens?, nil): "from \(opens.text)"
        case (nil, let closes?): "until \(closes.text)"
        case (nil, nil): "always open"
        }
    }

    var priceText: String { price > 0 ? "€\(price)" : isBooked ? "paid" : "free" }
}

/// A day of the trip, or a group of ideas. Both are groups of one kind, so that an entry can go from any to any other.
nonisolated struct TripGroup: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    /// `nil`: a group of ideas.
    var day: TripDay?
    var entries: [TripEntry]
    var isOpen = true
}

nonisolated struct TripDay: Equatable, Sendable {
    /// Also the key that sends an entry there.
    let number: Int
    let weekday: TripWeekday
    /// "9 April"
    let date: String
    let starts: TripTime
}
