import Foundation

/// What the page says about its numbers, as one would say it to a colleague.
enum KanbanWords {
    /// How much room a column has. One with no limit says what it is for.
    static func room(in columnID: KanbanColumnID, count: Int) -> String {
        guard let limit = columnID.cardLimit else {
            return switch columnID {
            case .backlog: "Ideas for later"
            case .ready: "Up next"
            default: "All finished"
            }
        }
        return count < limit ? "Room for \(limit - count) more" : "Full"
    }

    /// The same once a held card is dropped there.
    static func roomAfterDrop(in columnID: KanbanColumnID, count: Int) -> String {
        guard let limit = columnID.cardLimit else { return "Drop it here" }
        return count + 1 < limit ? "Then room for \(limit - count - 1) more" : "Full with this one"
    }

    /// How busy a person is with the cards between Ready and Done.
    static func load(cardCount: Int) -> String {
        switch cardCount {
        case 0: "Free to help"
        case 1: "On 1 card"
        case ..<fullPlateCount: "On \(cardCount) cards"
        default: "Full plate, \(cardCount) cards"
        }
    }

    /// What stands beside a name in the team: only who has too much to do, and who has time.
    static func loadWorthSaying(cardCount: Int) -> String? {
        cardCount == 0 ? "free to help" : cardCount >= fullPlateCount ? "full plate" : nil
    }

    /// From so many cards on, a person has enough to do.
    static let fullPlateCount = 3

    /// What needs somebody today. The late cards are apart, as they have a color.
    static func attention(lateCount: Int, dueTodayCount: Int, fullColumnTitles: [String]) -> (late: String, others: String) {
        let late = switch lateCount {
        case 0: ""
        case 1: "1 card is late"
        default: "\(lateCount) cards are late"
        }
        var others: [String] = []
        if dueTodayCount > 0 {
            others.append(dueTodayCount == 1 ? "1 \(late.isEmpty ? "card " : "")is due today" : "\(dueTodayCount) \(late.isEmpty ? "cards " : "")are due today")
        }
        if !fullColumnTitles.isEmpty {
            others.append("\(fullColumnTitles.formatted(.list(type: .and).locale(english))) \(fullColumnTitles.count == 1 ? "is" : "are") full")
        }
        switch others.count {
        case 0: return (late, late.isEmpty ? "Nothing is late, and there is room everywhere." : ".")
        case 1: return (late, (late.isEmpty ? "" : ", and ") + others[0] + ".")
        default: return (late, (late.isEmpty ? "" : ", ") + others[0] + ", and " + others[1] + ".")
        }
    }

    static func steps(doneCount: Int, count: Int) -> String {
        doneCount == count ? (count == 1 ? "The one step is done" : "All \(count) steps done") : "\(doneCount) of \(count) steps"
    }

    static func comments(_ count: Int) -> String {
        switch count {
        case 0: "no comments"
        case 1: "1 comment"
        default: "\(count) comments"
        }
    }

    static func firstName(of name: String) -> String { name.split(separator: " ").first.map(String.init) ?? name }

    static func title(_ card: KanbanCard) -> String { "“\(card.title)”" }

    private static let english = Locale(identifier: "en_US")
}

extension KanbanColumnID {
    /// "Ready or In Progress": where its cards come from.
    var sourceTitles: String {
        let sources = sourceColumnIDs.sorted()
        return sources.count > 2 ? "any column" : sources.map(\.title).joined(separator: " or ")
    }
}

extension KanbanCard {
    /// The words on the due day, where one still matters.
    func dueText(in columnID: KanbanColumnID) -> String? { columnID == .done ? nil : dueDate?.text }

    /// What is finished is not late.
    func isLate(in columnID: KanbanColumnID) -> Bool { columnID != .done && dueDate?.isLate == true }

    /// "Urgent, due Friday", with the first word in ember. What the card waits for comes before its day. `nil` for a late
    /// one: that it is late is the one thing to know, and is said in a pill.
    func factText(in columnID: KanbanColumnID) -> AttributedString? {
        if isLate(in: columnID) { return nil }
        let fact = blockedBy.map { "Waits for \($0)" } ?? dueText(in: columnID)
        guard isUrgent, columnID != .done else { return fact.map { AttributedString($0) } }
        var words = AttributedString("Urgent")
        words.foregroundColor = KanbanColor.ember
        return words + AttributedString(fact.map { ", \($0.prefix(1).lowercased())\($0.dropFirst())" } ?? "")
    }

    /// Once the first step is done.
    func stepsText(in columnID: KanbanColumnID) -> String? {
        columnID == .done || doneSubtaskCount == 0 ? nil : "\(doneSubtaskCount) of \(subtaskCount) steps"
    }

    /// What the card does not say at rest, a line for each.
    func details(in columnID: KanbanColumnID, withSteps: Bool) -> [String] {
        var lines: [String] = []
        // What it waits for has taken the place of its day.
        if isBlocked, !isLate(in: columnID), let due = dueText(in: columnID) { lines.append(due) }
        if isLate(in: columnID) {
            if isUrgent { lines.append("Urgent") }
            if let blockedBy { lines.append("Waits for \(blockedBy)") }
        }
        if priority == .high, columnID != .done { lines.append("Important") }
        if withSteps, let steps = stepsText(in: columnID) { lines.append(steps) }
        lines.append(labels.map(\.rawValue).joined(separator: " and "))
        lines.append("\(id), \(KanbanWords.comments(commentCount))")
        return lines
    }

    /// All there is to know of the card, for VoiceOver. What is not on the card at rest is in its tooltip.
    func spokenSummary(in columnID: KanbanColumnID) -> String {
        var parts = [title, personName]
        if isUrgent { parts.append("urgent") } else if priority == .high { parts.append("important") }
        if let due = dueText(in: columnID) { parts.append(due) }
        if let blockedBy { parts.append("waits for \(blockedBy)") }
        if isPinned { parts.append("pinned") }
        if isLocked { parts.append("locked") }
        parts.append(labels.map(\.rawValue).joined(separator: " and "))
        if subtaskCount > 0 { parts.append(KanbanWords.steps(doneCount: doneSubtaskCount, count: subtaskCount)) }
        parts.append(KanbanWords.comments(commentCount))
        parts.append(id)
        return parts.joined(separator: ", ")
    }

    func tooltip(in columnID: KanbanColumnID) -> String {
        var lines = [personName] + details(in: columnID, withSteps: false)
        if subtaskCount > 0 { lines.append(KanbanWords.steps(doneCount: doneSubtaskCount, count: subtaskCount)) }
        if isPinned { lines.append("Pinned to the top of its column.") }
        if isLocked { lines.append("Locked. Right-click to unlock it.") }
        return lines.joined(separator: "\n")
    }
}
