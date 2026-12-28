import Foundation

/// A day of the plan's year. The page has a fixed today, so that its words are the same at each start.
nonisolated struct SprintDay: Equatable, Sendable {
    let day: Int
    let month: Int

    static let today = SprintDay(day: 10, month: 3)

    private static let monthNames = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December",
    ]
    private static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private var date: Date { Self.calendar.date(from: DateComponents(year: 2026, month: month, day: day)) ?? .distantPast }
    private var weekdayName: String { Self.weekdayNames[Self.calendar.component(.weekday, from: date) - 1] }
    var dateText: String { "\(day) \(Self.monthNames[month - 1])" }
    var longText: String { "\(weekdayName) \(dateText)" }

    func daysAfter(_ other: SprintDay) -> Int {
        Self.calendar.dateComponents([.day], from: other.date, to: date).day ?? 0
    }

    /// As one says it on `today`: the days of the coming week by their name, the others by their date.
    func spokenText(on today: SprintDay = .today) -> String {
        switch daysAfter(today) {
        case -1: "yesterday"
        case 0: "today"
        case 1: "tomorrow"
        case 2...6: weekdayName
        default: dateText
        }
    }
}

/// How the page says things. All of it is worked out from the plan, with no view.
nonisolated enum SprintWords {
    static func points(_ count: Int) -> String { count == 1 ? "1 point" : "\(count) points" }
    static func firstName(of person: String) -> String { person.split(separator: " ").first.map(String.init) ?? person }
    static func issues(_ count: Int) -> String { count == 1 ? "1 issue" : "\(count) issues" }

    static func quoted(_ title: String) -> String { "“\(title)”" }

    /// "one, two and three"
    static func list(_ parts: [String]) -> String {
        guard let last = parts.last, parts.count > 1 else { return parts.first ?? "" }
        return "\(parts.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// When a sprint is, from where the team stands today.
    static func time(of sprint: Sprint, in plan: SprintPlan, on today: SprintDay = .today) -> String {
        switch sprint.state {
        case .completed:
            // Completed on this page, before its last day.
            sprint.lastDay.daysAfter(today) >= 0 ? "Finished today" : "Finished \(sprint.lastDay.spokenText(on: today))"
        case .active:
            "This sprint, ends \(sprint.lastDay.spokenText(on: today))"
        case .planned:
            plan.sprints.first { $0.state == .planned }?.id == sprint.id
                ? "Next, starts \(sprint.firstDay.spokenText(on: today))" : "Starts \(sprint.firstDay.spokenText(on: today))"
        }
    }

    /// What somebody who plans has to look at, `nil` when there is nothing: sprints with too much in them, and issues
    /// that nobody has estimated.
    static func overfullText(in plan: SprintPlan) -> String? {
        let overfull = plan.sprints.compactMap { sprint -> String? in
            guard sprint.state != .completed, let group = plan.group(.sprint(sprint.id)), group.points > sprint.capacity else { return nil }
            return "\(sprint.name) has \(points(group.points - sprint.capacity)) too many"
        }
        return overfull.isEmpty ? nil : list(overfull)
    }

    static func unestimatedText(in plan: SprintPlan) -> String? {
        let count = plan.groups.flatMap(\.issues).count { $0.points == nil }
        return count == 0 ? nil : "\(issues(count)) still \(count == 1 ? "needs" : "need") an estimate"
    }

    /// What a card says of the issues it waits for.
    static func waitingText(for issueID: SprintIssue.ID, in plan: SprintPlan) -> String? {
        let titles = (plan.issueIDsWaitedFor[issueID] ?? []).compactMap { plan.issue($0).map { quoted($0.title) } }
        return titles.isEmpty ? nil : "Waits for \(list(titles))"
    }
}

/// How full a sprint is: its points, those of a held issue that would come to them, and what the team can take on.
nonisolated struct SprintCapacityReading: Equatable {
    let sprintName: String
    let plannedPoints: Int
    /// The points of an issue that is held over the sprint and is not in it. `nil`: there is none.
    var addedPoints: Int?
    let capacity: Int

    var totalPoints: Int { plannedPoints + (addedPoints ?? 0) }
    var overrunPoints: Int { max(totalPoints - capacity, 0) }

    /// With a held issue it names the sprint: the held card can lie over the name in the heading.
    var roomText: String {
        let room = capacity - totalPoints
        let text = overrunPoints > 0 ? "\(SprintWords.points(overrunPoints)) too many"
            : room == 0 ? "full, to the last point"
            : totalPoints == 0 ? "room for \(SprintWords.points(room))"
            : "room for \(room) more \(room == 1 ? "point" : "points")"
        guard addedPoints != nil else { return text.prefix(1).uppercased() + text.dropFirst() }
        return "\(sprintName) would \(room == 0 ? "be" : "have") \(text)"
    }

    /// For VoiceOver, with the name of the sprint once.
    var spokenText: String { "\(addedPoints == nil ? "\(sprintName): " : "")\(roomText), \(amountText)" }

    var amountText: String { "\(totalPoints) of \(SprintWords.points(capacity))" }
}
