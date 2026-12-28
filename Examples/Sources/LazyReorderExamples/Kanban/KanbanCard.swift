import Foundation

/// One piece of work on the board.
struct KanbanCard: Identifiable, Equatable {
    enum Priority { case urgent, high, normal }

    /// "PAY-142", as people say it to each other.
    let id: String
    var title: String
    var labels: [KanbanLabel]
    var priority: Priority = .normal
    var personName: String
    var dueDate: KanbanDueDate?
    var doneSubtaskCount = 0
    var subtaskCount = 0
    var commentCount = 0
    /// Stays on top of its column.
    var isPinned = false
    /// Can't be moved by anybody until it is unlocked.
    var isLocked = false
    /// What it waits for, as it stands behind "Waits for". `nil`: it is not blocked.
    var blockedBy: String?

    var isBlocked: Bool { blockedBy != nil }
    var isUrgent: Bool { priority == .urgent }
}

enum KanbanLabel: String, CaseIterable {
    case checkout = "Checkout", payouts = "Payouts", ledger = "Ledger", fraud = "Fraud", mobile = "Mobile"
}

/// A day, with its words made once: a row that is drawn formats no date.
struct KanbanDueDate: Equatable {
    /// The board's own today, Wednesday 16 December 2026, so that the page looks the same on any day.
    static let todayText = "Wednesday, 16 December"

    let text: String
    let isLate: Bool
    let isToday: Bool

    static func december(_ day: Int) -> Self { Self(daysFromToday: day - 16, date: "\(day) December") }
    static func january(_ day: Int) -> Self { Self(daysFromToday: day + 15, date: "\(day) January") }

    /// Days near by are said as one says them, others with their date.
    private init(daysFromToday days: Int, date: String) {
        isLate = days < 0
        isToday = days == 0
        let weekdays = ["Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "Monday", "Tuesday"]
        text = switch days {
        case -1: "1 day late"
        case ..<0: "\(-days) days late"
        case 0: "Due today"
        case 1: "Due tomorrow"
        case 2..<7: "Due \(weekdays[days])"
        default: "Due \(date)"
        }
    }
}

/// The columns, in their order: a card goes on from the first to the last.
enum KanbanColumnID: Int, CaseIterable, Comparable {
    case backlog, ready, inProgress, review, testing, done

    var title: String {
        switch self {
        case .backlog: "Backlog"
        case .ready: "Ready"
        case .inProgress: "In Progress"
        case .review: "Review"
        case .testing: "Testing"
        case .done: "Done"
        }
    }

    /// How many cards it holds at most. `nil`: any number.
    var cardLimit: Int? {
        switch self {
        case .inProgress: 4
        case .review, .testing: 3
        case .backlog, .ready, .done: nil
        }
    }

    /// The columns it takes cards from, beside its own.
    var sourceColumnIDs: Set<Self> {
        switch self {
        case .backlog: [.ready, .inProgress]
        case .testing: [.review]
        case .done: [.testing]
        case .ready, .inProgress, .review: Set(Self.allCases).subtracting([self])
        }
    }

    static func < (first: Self, second: Self) -> Bool { first.rawValue < second.rawValue }
}

struct KanbanColumn: Identifiable, Equatable {
    let id: KanbanColumnID
    /// From the top, the pinned ones first.
    var cards: [KanbanCard]

    var pinnedCount: Int { cards.prefix { $0.isPinned }.count }
}
