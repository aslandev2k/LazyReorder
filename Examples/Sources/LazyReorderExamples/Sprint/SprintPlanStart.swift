extension SprintPlan {
    /// The team, in the order the page shows it.
    static let team = ["Ines Moreau", "Sam Okafor", "Tomasz Wrona", "Priya Raman", "Aiko Tanaka", "Jonas Lindqvist"]

    /// On Tuesday 10 March 2026, in the second week of Sprint 24: the same plan at each start of the page.
    static let start = SprintPlan(
        sprints: [
            Sprint(id: 23, firstDay: SprintDay(day: 16, month: 2), lastDay: SprintDay(day: 27, month: 2), capacity: 26, state: .completed),
            Sprint(id: 24, firstDay: SprintDay(day: 2, month: 3), lastDay: SprintDay(day: 13, month: 3), capacity: 28, state: .active),
            Sprint(id: 25, firstDay: SprintDay(day: 16, month: 3), lastDay: SprintDay(day: 27, month: 3), capacity: 30, state: .planned),
            Sprint(id: 26, firstDay: SprintDay(day: 30, month: 3), lastDay: SprintDay(day: 10, month: 4), capacity: 24, state: .planned),
        ],
        issues: numbered(.sprint(23), [
            issue(201, "Print tickets without a network", .feature, .offline, 1, "Ines Moreau", 8, isDone: true),
            issue(203, "Wake the scanner within a second", .feature, .gates, 1, "Tomasz Wrona", 5, isDone: true),
            issue(206, "Show the next three sailings", .feature, .timetables, 2, "Aiko Tanaka", 3, isDone: true),
            issue(207, "Refund a crossing the weather cancelled", .feature, .refunds, 1, "Priya Raman", 5, isDone: true),
            issue(209, "Double beep at pier 4", .bug, .gates, 3, "Tomasz Wrona", 2, isDone: true),
            issue(210, "Say cycle, not bike", .chore, .timetables, 3, "Aiko Tanaka", 1, isDone: true),
        ])
        + numbered(.sprint(24), [
            issue(212, "Keep sold tickets on the tablet", .feature, .offline, 1, "Ines Moreau", 8, isDone: true),
            issue(214, "Read cracked QR codes", .feature, .gates, 1, "Tomasz Wrona", 5, isDone: true),
            issue(218, "Send sold tickets when the signal is back", .feature, .offline, 1, "Ines Moreau", 5, waitsFor: [212]),
            issue(221, "Refund mail goes out twice", .bug, .refunds, 2, "Sam Okafor", 5),
            issue(219, "Warn before the tablet is full", .feature, .offline, 2, "Jonas Lindqvist", 2, waitsFor: [218]),
        ])
        + numbered(.sprint(25), [
            issue(224, "Sign tickets, so that a copy is noticed", .feature, .offline, 1, "Ines Moreau", 8),
            issue(227, "Show delays on the pier displays", .feature, .timetables, 1, "Aiko Tanaka", 5),
            issue(226, "Turn away a ticket that was used", .feature, .gates, 1, "Tomasz Wrona", 5, waitsFor: [224]),
            issue(229, "Refund to the card that paid", .feature, .refunds, 2, "Priya Raman", 5),
            issue(232, "Timetable in four languages", .feature, .timetables, 2, "Sam Okafor", 5),
            issue(231, "Open the gate for the crew", .feature, .gates, 3, "Tomasz Wrona", 3),
            issue(234, "Group refunds are a cent off", .bug, .refunds, 2, "Priya Raman", 2),
        ])
        + numbered(.backlog(.offline), [
            issue(241, "Sell tickets in flight mode", .feature, .offline, 1, "Ines Moreau", 13),
            issue(243, "Hand sales over to another tablet", .feature, .offline, 2, "Jonas Lindqvist", 8, waitsFor: [224]),
            issue(252, "Crash at start when the disk is full", .bug, .offline, 1, "Jonas Lindqvist", 3),
            issue(246, "Delete tickets after 90 days", .chore, .offline, 3, "Ines Moreau", 3),
            issue(248, "Tell passengers we are offline", .feature, .offline, 2, "Sam Okafor", 2),
            issue(251, "Sales report for the harbour office", .feature, .offline, 3, "Jonas Lindqvist", nil),
        ])
        + numbered(.backlog(.gates), [
            issue(258, "Bluetooth drops after lunch", .bug, .gates, 1, "Tomasz Wrona", 5),
            issue(244, "Scan from 40 cm in bright sun", .feature, .gates, 2, "Tomasz Wrona", 8),
            issue(250, "One group ticket for ten people", .feature, .gates, 2, "Sam Okafor", 5, waitsFor: [226]),
            issue(253, "Warn at 15 % battery", .feature, .gates, 3, "Sam Okafor", 2),
            issue(247, "Vibrate as well as beep", .feature, .gates, 3, "Tomasz Wrona", 1),
            issue(256, "Let a spare scanner take over", .feature, .gates, 2, "Tomasz Wrona", nil),
        ])
        + numbered(.backlog(.timetables), [
            issue(257, "Night ferry shows the wrong day", .bug, .timetables, 1, "Aiko Tanaka", 2),
            issue(242, "Load the summer timetable", .chore, .timetables, 1, "Aiko Tanaka", 5),
            issue(245, "Mark sailings without a car deck", .feature, .timetables, 2, "Aiko Tanaka", 3, waitsFor: [242]),
            issue(254, "Announce a change of pier", .feature, .timetables, 2, "Sam Okafor", 3, waitsFor: [227]),
            issue(249, "Timetable on the lock screen", .feature, .timetables, 3, "Aiko Tanaka", 5),
            issue(260, "Tides beside each sailing", .feature, .timetables, 3, "Sam Okafor", nil),
        ])
        + numbered(.backlog(.refunds), [
            issue(263, "One ticket, refunded twice", .bug, .refunds, 1, "Priya Raman", 3),
            issue(255, "Refund two of five in a group", .feature, .refunds, 2, "Priya Raman", 8, waitsFor: [229]),
            issue(259, "Monthly list for the bookkeepers", .feature, .refunds, 2, "Jonas Lindqvist", 3),
            issue(261, "Offer a voucher, not money", .feature, .refunds, 3, "Priya Raman", 5, waitsFor: [259]),
            issue(262, "Refund link in the ticket mail", .feature, .refunds, 2, "Priya Raman", 2),
            issue(264, "Ask why a crossing is cancelled", .feature, .refunds, 3, "Sam Okafor", 1),
        ])
    )

    private static func issue(
        _ number: Int, _ title: String, _ kind: SprintIssueKind, _ epic: SprintEpic, _ priority: Int, _ person: String, _ points: Int?,
        isDone: Bool = false, waitsFor: [Int] = []
    ) -> SprintIssue {
        SprintIssue(
            id: "FT-\(number)", title: title, kind: kind, epic: epic, priority: priority, person: person, points: points,
            isDone: isDone, waitsForIssueIDs: waitsFor.map { "FT-\($0)" }, groupID: .backlog(epic), rank: 0
        )
    }

    /// The issues in a group, ranked as they stand here.
    private static func numbered(_ groupID: SprintGroupID, _ issues: [SprintIssue]) -> [SprintIssue] {
        issues.enumerated().map { index, issue in
            var issue = issue
            issue.groupID = groupID
            issue.rank = Double(index)
            return issue
        }
    }
}
