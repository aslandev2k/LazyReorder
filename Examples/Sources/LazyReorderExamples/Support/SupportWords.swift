import Foundation

/// The sentences of the page, made of plain values: how long is left, who has room, and what a move did.
nonisolated enum SupportWords {
    private static let english = Locale(identifier: "en_GB")

    // MARK: Time

    /// "4 min left", "73 min left", "3 days left".
    static func timeLeft(minutes: Int) -> String { "\(time(minutes: minutes)) left" }

    /// For the short rows of a person: "73 min", "3 h", "2 days". It never promises more time than there is.
    static func time(minutes: Int) -> String {
        if minutes < 100 { return "\(minutes) min" }
        return minutes < 2_880 ? "\(minutes / 60) h" : "\(minutes / 1_440) days"
    }

    // MARK: Names and numbers

    /// "Priya, Tomás and Ada".
    static func all(of words: [String]) -> String { words.formatted(.list(type: .and).locale(english)) }

    /// "Priya or Ada".
    static func any(of words: [String]) -> String { words.formatted(.list(type: .or).locale(english)) }

    static func number(_ count: Int) -> String { count.formatted(.number.locale(english)) }

    private static func requests(_ count: Int) -> String { count == 1 ? "1 request" : "\(number(count)) requests" }

    // MARK: The queue

    static func queue(waitingCount: Int, dueSoonCount: Int) -> String {
        if waitingCount == 0 { return "Nobody is waiting" }
        let waiting = "\(number(waitingCount)) waiting"
        return dueSoonCount == 0 ? "\(waiting), none due within half an hour" : "\(waiting), \(number(dueSoonCount)) due within half an hour"
    }

    // MARK: The people

    /// What someone knows, as it stands under their name: "Billing, refunds".
    static func topics(of person: SupportPerson) -> String {
        let words = person.topics.map(\.words).joined(separator: ", ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// How full someone's day is.
    static func day(of person: SupportPerson, whoHas requestCount: Int) -> String {
        if let awayUntil = person.awayUntil { return "Away until \(awayUntil)" }
        let room = person.limit - requestCount
        return room > 0 ? "Room for \(room)\(requestCount > 0 ? " more" : "")" : "A full plate"
    }

    /// Who has room now, and what is with the others.
    static func day(of people: [SupportPerson], requestCount: (SupportPerson) -> Int) -> (headline: String, detail: String) {
        let withRoom = people.filter { !$0.isAway && requestCount($0) < $0.limit }.map(\.firstName)
        let full = people.filter { !$0.isAway && requestCount($0) >= $0.limit }.map(\.firstName)
        let headline = switch withRoom.count {
        case 0: "Nobody has room right now"
        case 1: "Only \(withRoom[0]) has room"
        default: "\(all(of: withRoom)) have room"
        }
        var details: [String] = []
        if !full.isEmpty { details.append("\(all(of: full)) \(full.count == 1 ? "has" : "have") a full plate.") }
        for person in people { if let awayUntil = person.awayUntil { details.append("\(person.firstName) is away until \(awayUntil).") } }
        return (headline, details.isEmpty ? "Everybody is here." : details.joined(separator: " "))
    }

    /// The same place while a request is held: who can take it.
    static func help(from helperNames: [String]) -> (headline: String, detail: String) {
        helperNames.isEmpty
            ? ("Nobody else can take this now", "Press Esc to leave it where it is.")
            : ("\(all(of: helperNames)) can take this", "Let go on \(any(of: helperNames)), or press Esc.")
    }

    /// What would work, after the reason why someone can't.
    static func otherHelp(from helperNames: [String]) -> String {
        helperNames.isEmpty ? "Nobody else can take it right now." : "\(any(of: helperNames)) can take it."
    }

    // MARK: What was done

    static func quoted(_ request: SupportRequest) -> String { "\u{201C}\(request.subject)\u{201D}" }

    /// - Parameter person: who has it now. `nil`: it is in the queue.
    static func moved(_ request: SupportRequest, to person: SupportPerson?, isSameList: Bool) -> String {
        if isSameList { return "\(quoted(request)) has a new place \(person.map { "on \($0.firstName)'s list" } ?? "in the queue")" }
        return "\(quoted(request)) is \(whereabouts(person))"
    }

    static func undone(_ request: SupportRequest, isNowWith person: SupportPerson?) -> String { "Undone. \(quoted(request)) is \(whereabouts(person))" }
    static func redone(_ request: SupportRequest, isNowWith person: SupportPerson?) -> String { "Done again. \(quoted(request)) is \(whereabouts(person))" }

    private static func whereabouts(_ person: SupportPerson?) -> String { person.map { "with \($0.firstName) now" } ?? "back in the queue" }

    static func sharedOut(_ count: Int, of wantedCount: Int) -> String {
        if count == 0 { return "Nobody can take any of the \(wantedCount) most important right now" }
        if count == wantedCount { return "Shared out the \(count) most important" }
        return "Shared out \(count) of the \(wantedCount) most important. Nobody can take the other \(wantedCount - count) right now"
    }

    static func notSaved(_ request: SupportRequest, isAgainWith person: SupportPerson?) -> String {
        "No connection, so \(quoted(request)) is \(person.map { "with \($0.firstName) again" } ?? "back in the queue"). Try again in a moment"
    }

    static func notSaved(moveCount: Int) -> String {
        "No connection, so the last \(moveCount) moves were taken back. Try again in a moment"
    }

    static func severalMoves(_ count: Int, isUndone: Bool) -> String {
        isUndone ? "Undone. \(requests(count)) are back where they were" : "Done again, for \(requests(count))"
    }
}
