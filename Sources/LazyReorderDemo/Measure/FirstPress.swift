/// What the first press of a process cost. One start of the demo gives one.
nonisolated struct FirstPress: Equatable, Sendable {
    /// Most work in one turn from the press to the release, in milliseconds.
    let heldWorkMs: Double
    /// When that turn began and how long it took, in milliseconds. It tells the press itself from the start of the drag.
    let slowestTurnStartMs: Double
    let slowestTurnLengthMs: Double
    /// The same as `heldWork` in the 0.5 s after the release, SwiftUI's part included.
    let dropWorkMs: Double
    let isLanded: Bool
    let heights: DemoHeights
    let isReleaseBuild: Bool
    let framesPerSecond: Int
    /// Whether the user had to click the window first: then this was not the first press.
    let neededClick: Bool

    init(turns: [Turn], pressed: Double, release: Double, record: DropRecord, heights: DemoHeights, isReleaseBuild: Bool, framesPerSecond: Int, neededClick: Bool) {
        let slowest = turns.filter { $0.end > pressed && $0.start < release }.max { $0.workSeconds < $1.workSeconds }
        heldWorkMs = (slowest?.workSeconds ?? 0) * 1000
        slowestTurnStartMs = slowest.map { ($0.start - pressed) * 1000 } ?? 0
        slowestTurnLengthMs = slowest.map { ($0.end - $0.start) * 1000 } ?? 0
        dropWorkMs = record.values[.dropWork] ?? 0
        isLanded = record.outcome == .landed && record.flaw == nil
        self.heights = heights
        self.isReleaseBuild = isReleaseBuild
        self.framesPerSecond = framesPerSecond
        self.neededClick = neededClick
    }

    /// One line for a script: names and values with no space in them, always in this order.
    var line: String {
        let parts = [
            "heldWork=\(DropRecord.short(heldWorkMs))", "slowestAt=\(DropRecord.short(slowestTurnStartMs))", "slowestLength=\(DropRecord.short(slowestTurnLengthMs))",
            "dropWork=\(DropRecord.short(dropWorkMs))", "landed=\(isLanded ? "yes" : "no")", "clicked=\(neededClick ? "yes" : "no")",
            "heights=\(heights.rawValue)", "build=\(isReleaseBuild ? "release" : "debug")", "fps=\(framesPerSecond)",
        ]
        return "first-press \(parts.joined(separator: " "))"
    }
}
