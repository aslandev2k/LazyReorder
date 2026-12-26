/// What the first press of a process cost. One start of the demo gives one.
nonisolated struct FirstPress: Equatable, Sendable {
    /// Most work in one turn from the press to the release, in milliseconds.
    let heldWork: Double
    /// When that turn began and how long it took, in milliseconds. It tells the press itself from the start of the drag.
    let slowestAt: Double
    let slowestLength: Double
    /// The same as `heldWork` in the 0.5 s after the release, SwiftUI's part included.
    let dropWork: Double
    let isLanded: Bool
    let heights: DemoHeights
    let isRelease: Bool
    let framesPerSecond: Int
    /// Whether the user had to click the window first: then this was not the first press.
    let isClicked: Bool

    init(turns: [Turn], pressed: Double, release: Double, record: DropRecord, heights: DemoHeights, isRelease: Bool, framesPerSecond: Int, isClicked: Bool) {
        let slowest = turns.filter { $0.end > pressed && $0.start < release }.max { $0.work < $1.work }
        heldWork = (slowest?.work ?? 0) * 1000
        slowestAt = slowest.map { ($0.start - pressed) * 1000 } ?? 0
        slowestLength = slowest.map { ($0.end - $0.start) * 1000 } ?? 0
        dropWork = record.values[.dropWork] ?? 0
        isLanded = record.outcome == .landed && record.flaw == nil
        self.heights = heights
        self.isRelease = isRelease
        self.framesPerSecond = framesPerSecond
        self.isClicked = isClicked
    }

    /// One line for a script: names and values with no space in them, always in this order.
    var line: String {
        let parts = [
            "heldWork=\(DropRecord.short(heldWork))", "slowestAt=\(DropRecord.short(slowestAt))", "slowestLength=\(DropRecord.short(slowestLength))",
            "dropWork=\(DropRecord.short(dropWork))", "landed=\(isLanded ? "yes" : "no")", "clicked=\(isClicked ? "yes" : "no")",
            "heights=\(heights.rawValue)", "build=\(isRelease ? "release" : "debug")", "fps=\(framesPerSecond)",
        ]
        return "first-press \(parts.joined(separator: " "))"
    }
}
