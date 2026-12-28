import Foundation

/// What the page says, in the words one would use to a friend. Functions without a view, so that each sentence has a test.
nonisolated enum TripWords {
    // MARK: Cards

    /// "Alfama, €15, open until 21:00"
    static func planned(_ entry: TripEntry) -> String {
        let price = entry.price > 0 ? "€\(entry.price)" : entry.isBooked ? nil : "free"
        let hours = entry.isBooked ? "booked" : entry.closes.map { "open until \($0.text)" }
        return [entry.area.name, price, hours].compactMap(\.self).joined(separator: ", ")
    }

    static func inTheRain(_ entry: TripEntry) -> String { "Out in the rain, \(entry.area.name)" }

    /// "Chiado, 1 h, €7"
    static func idea(_ entry: TripEntry) -> String {
        "\(entry.area.name), \(TripTime.lengthText(minutes: entry.minutes)), \(entry.price > 0 ? "€\(entry.price)" : "free")"
    }

    /// All there is to know, for a tooltip: "The roof fell in 1755, and nobody put it back. Open 10:00 to 19:00, closed on Sundays."
    static func tooltip(of entry: TripEntry) -> String {
        guard !entry.isBooked else { return "\(entry.tip) Booked, so it stays at this time." }
        guard let opens = entry.opens, let closes = entry.closes else { return "\(entry.tip) Always open." }
        let openDays = TripWeekday.allCases.filter { !entry.closedOn.contains($0) }
        let days = switch entry.closedOn.count {
        case 0: ""
        case 1...3: ", closed on \(list(TripWeekday.allCases.filter(entry.closedOn.contains).map { $0.name + "s" }))"
        default: ", on \(list(openDays.map { $0.name + "s" })) only"
        }
        return "\(entry.tip) Open \(opens.text) to \(closes.text)\(days)."
    }

    // MARK: Between two cards

    /// "20 min walk, then 1 h 40 min for a coffee". `nil` for the first entry of a day.
    static func way(to visit: TripVisit) -> String? {
        guard let way = visit.way else { return nil }
        let spare = visit.minutesToSpare, length = TripTime.lengthText(minutes: spare)
        return switch spare {
        case 0: way.text
        case ..<30: "\(way.text), then a wait of \(length)"
        case ..<120: "\(way.text), then \(length) for a coffee"
        default: "\(way.text), then \(length) to rest"
        }
    }

    /// For two short lines: what would work, the last sentence of a reason, goes to the next line as a whole.
    static func keepingLastSentenceTogether(_ reason: String) -> String {
        guard let end = reason.range(of: ". ", options: .backwards) else { return reason }
        return String(reason[..<end.upperBound]) + reason[end.upperBound...].replacing(" ", with: "\u{A0}")
    }

    // MARK: Days and the trip

    /// "A busy day until 22:00. €92 each, 1 h 10 min of walking."
    static func day(_ group: TripGroup, _ schedule: TripSchedule, isRaining: Bool) -> String {
        guard !group.entries.isEmpty else { return "The whole day is free." }
        let until = "\(group.entries.count >= 6 ? "A busy day until" : "Planned until") \(schedule.ends.text)."
        let wetCount = isRaining ? group.entries.filter { $0.kind == .outdoors }.count : 0
        if wetCount > 0 { return "\(until) \(wetCount == 1 ? "One visit" : "\(wetCount) visits") would be out in the rain." }
        let price = schedule.price > 0 ? "€\(schedule.price) each" : "It costs nothing"
        let walking = schedule.minutesOnFoot > 0 ? "\(TripTime.lengthText(minutes: schedule.minutesOnFoot)) of walking" : "no walking"
        return "\(until) \(price), \(walking)."
    }

    /// What a day says while an entry is held over a place of it.
    static func day(with landing: TripDragNotes.Landing) -> String {
        let rest = landing.dayEnds == landing.ends ? "and nothing after it" : "and the day ends at \(landing.dayEnds.text)"
        return "From \(landing.starts.text) to \(landing.ends.text), \(rest)."
    }

    /// "9 to 12 April, €191 each so far."
    static func trip(_ days: [TripGroup]) -> String { "\(TripStart.dates), €\(days.flatMap(\.entries).reduce(0) { $0 + $1.price }) each so far." }

    /// What the trip still needs: "Sunday is still free."
    static func whatIsLeft(of days: [TripGroup]) -> String {
        let free = days.filter(\.entries.isEmpty).map(\.title)
        return switch free.count {
        case 0: "There is something for every day."
        case days.count: "Nothing is planned yet."
        case 1: "\(free[0]) is still free."
        default: "\(list(free)) are still free."
        }
    }

    static func ideas(count: Int) -> String {
        switch count {
        case 0: "Every idea has its day."
        case 1: "One idea is waiting for a day."
        default: "\(count) ideas are waiting for a day."
        }
    }

    private static func list(_ words: [String]) -> String {
        words.formatted(.list(type: .and).locale(Locale(identifier: "en_GB")))
    }
}
