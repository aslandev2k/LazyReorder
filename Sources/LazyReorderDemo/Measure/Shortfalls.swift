/// How often something was right, of all the times it was tried.
nonisolated struct SuccessCount: Equatable, Sendable {
    let right: Int
    let all: Int
}

extension DropSummary {
    /// What keeps a run from proving the limits of STANDARDS.md, in words. Empty: all of them are met.
    ///
    /// A limit that was not judged, or not measured at all, is not met either.
    /// - Parameters:
    ///   - pictures: how often the picture was at the pointer before the release. `nil`: not looked at.
    ///   - secondDrags: how often a drag right after a drop landed too. `nil`: not tried.
    nonisolated func shortfalls(pictures: SuccessCount? = nil, secondDrags: SuccessCount? = nil) -> [String] {
        var all: [String] = []
        if onTarget < drops { all.append("On target: \(onTarget) of \(drops)") }
        for (name, count) in [("The picture was at the pointer", pictures), ("Second drag right after a release", secondDrags)] {
            if let count, count.right < count.all { all.append("\(name): \(count.right) of \(count.all)") }
        }
        let reasons = conditions.problems
            + (conditions.heights == DemoHeights.same.rawValue ? [] : ["the limits are for plain rows"])
            + (conditions.provider == ReorderProvider.system.rawValue ? ["the system's drag is only compared"] : [])
        guard reasons.isEmpty else { return all + ["The limits are not judged: \(reasons.joined(separator: ", "))"] }
        for metric in Metric.allCases {
            guard let limit = metric.limit else { continue }
            guard let row = rows.first(where: { $0.metric == metric }) else {
                all.append("\(metric.title): not measured")
                continue
            }
            guard row.verdict != .met else { continue }
            let values = "\(DropRecord.short(row.middle)) / \(DropRecord.short(row.worst)), limit \(DropRecord.short(limit.middle)) / \(DropRecord.short(limit.worst))"
            all.append("\(metric.title): \(values), \((row.verdict ?? .notProven).rawValue)")
        }
        return all
    }

    /// What a run with `--measure` ends with, when it could do its work: 0 or 2.
    nonisolated static func exitCode(for shortfalls: [String]) -> Int32 { shortfalls.isEmpty ? 0 : 2 }

    /// The last lines of such a run.
    nonisolated static func text(for shortfalls: [String]) -> String {
        let lines = shortfalls.isEmpty ? ["Every limit is met"] : ["NOT MET, or not proven:"] + shortfalls.map { "    \($0)" }
        return (lines + [notJudged]).joined(separator: "\n")
    }

    /// What STANDARDS.md asks of a drop and no number here decides: the screen still shows frames that were made
    /// before the app could draw anything.
    nonisolated static let notJudged = """
        Not judged by this run: that the first frame after the release shows the new order (STANDARDS.md 3.1).
            "\(Metric.heldFrames.title)" has no limit, it is only shown.
            That the first frame the app draws has it is proven by the test theFirstPictureAfterADropIsRight
            and by --check edges, groups, lists, heights and horizontal.
        """
}
