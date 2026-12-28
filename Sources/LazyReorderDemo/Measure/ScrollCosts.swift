import CoreGraphics

/// The numbers of a run with `--scroll`. All work is that of the main thread in one turn, in milliseconds.
nonisolated struct ScrollCosts: Equatable, Sendable {
    enum Scroll: String, CaseIterable, Sendable {
        case withoutLibrary = "the lists without the library"
        case library = "with the library"
        case held = "with the library, an item held"
        case edge = "held at the edge, the library scrolls"
    }

    enum Drop: String, CaseIterable, Sendable {
        case near = "near"
        /// The rows in between were never built.
        case afterJump = "after a jump"
        /// Every row in between was in view for a frame.
        case afterScrollingThrough = "after scrolling through the rows"
    }

    struct ScrollTotals: Equatable, Sendable {
        /// The most work in one turn for each frame it was measured for.
        var workMs: [Double] = []
        /// How many frames were scrolled.
        var steps = 0
        /// How often the main thread was late for a frame, see `MainThreadStalls`.
        var late = 0
        /// How far the list went, in points.
        var points: CGFloat = 0
        /// How often the content of a row was asked for.
        var evaluated = 0

        /// Rows that came into view.
        var passed: Int { Int(points / ScrollRun.rowHeight) }

        /// Why these numbers say nothing, if they do not.
        var problem: String? {
            if Double(workMs.count) < 0.9 * Double(steps) || steps == 0 { return "only \(workMs.count) of \(steps) frames were measured" }
            // A row that is not built costs nothing, and would make the scroll look better.
            if Double(evaluated) < 0.9 * Double(passed) { return "only \(evaluated) rows were evaluated while \(passed) came into view" }
            return nil
        }

        static func += (all: inout Self, one: Self) {
            all.workMs += one.workMs
            all.steps += one.steps
            all.late += one.late
            all.points += one.points
            all.evaluated += one.evaluated
        }
    }

    struct Drops: Equatable, Sendable {
        /// The most work in one turn in the 0.5 s after each release.
        var wholeTurnWorkMs: [Double] = []
        /// The same moves made without the library.
        var workWithoutLibraryMs: [Double] = []
        /// How many rows lie between where the items were taken and where they were dropped.
        var rowsMoved: [Int] = []
        /// The same of the moves without the library.
        var rowsMovedWithoutLibrary: [Int] = []

        /// Why the two can't be compared, if they can't. A move to where no row is built is less work, and the
        /// difference would count as the library's.
        var problem: String? {
            guard let least = rowsMoved.min(), let most = rowsMoved.max(), !rowsMovedWithoutLibrary.isEmpty else { return "nothing was measured" }
            let wrong = rowsMovedWithoutLibrary.first { $0 < least - ScrollRun.rowsInView || $0 > most + ScrollRun.rowsInView }
            return wrong.map { "a move without the library went \($0) rows, and with it \(least) to \(most)" }
        }
    }

    var scrolls: [Scroll: ScrollTotals] = [:]
    var drops: [Drop: Drops] = [:]

    /// The most work in one turn for each step of a scroll, in milliseconds. A turn counts for the last step before its
    /// end: the one that makes a step has begun before it.
    ///
    /// A step in whose time no turn ended is left out: its work is in the turn of the next one.
    /// - Parameters:
    ///   - steps: when each was made, in order.
    ///   - until: when the frame after the last one began.
    static func workMs(of steps: [Double], turns: [Turn], until: Double) -> [Double] {
        zip(steps, steps.dropFirst() + [until]).compactMap { from, to in
            turns.filter { $0.end >= from && $0.end < to }.map { $0.workSeconds * 1000 }.max()
        }
    }

    /// - Parameter conditions: in words. What a number is worth depends on them.
    func text(_ conditions: String) -> String {
        func cell(_ text: String, _ width: Int) -> String { String(repeating: " ", count: max(0, width - text.count)) + text }
        func name(_ text: String, _ width: Int) -> String { text + String(repeating: " ", count: max(0, width - text.count)) }
        func line(_ title: String, _ values: [Double], middle: ([Double]) -> Double? = DropSummary.middle, _ last: String) -> String {
            guard let middle = middle(values), let worst = values.max() else { return "  \(title): not measured" }
            return "  " + name(title, 40) + cell(DropRecord.short(middle), 8) + cell(DropRecord.short(worst), 8) + last
        }
        func head(_ title: String, _ last: String) -> String { name(title, 42) + cell("middle", 8) + cell("worst", 8) + last }
        func scroll(_ kind: Scroll) -> String {
            let one = scrolls[kind] ?? ScrollTotals(), points = one.steps == 0 ? 0 : Double(one.points) / Double(one.steps)
            return line(kind.rawValue, one.workMs, "   late \(one.late) of \(one.steps), \(DropRecord.short(points)) points a frame, "
                + "\(one.workMs.count) frames measured, \(one.evaluated) rows evaluated for \(one.passed) that came into view")
        }
        func drop(_ kind: Drop) -> [String] {
            let drops = drops[kind] ?? Drops(), count = cell("\(drops.wholeTurnWorkMs.count)", 8)
            let far = drops.rowsMoved.map(abs), rows = far.min().map { ", \($0) to \(far.max() ?? $0) rows away" } ?? ""
            // As in STANDARDS.md 4.5: the middle value that is shown is the one that is taken off.
            let library = DropSummary.lowerMiddle(drops.workWithoutLibraryMs).map { withoutLibrary in drops.wholeTurnWorkMs.map { $0 - withoutLibrary } } ?? []
            return [
                head("A drop \(kind.rawValue)\(rows)", cell("drops", 8)), line("the whole turn", drops.wholeTurnWorkMs, count),
                line("the same moves without the library", drops.workWithoutLibraryMs, middle: DropSummary.lowerMiddle, cell("\(drops.workWithoutLibraryMs.count)", 8)),
                line("the library's part", library, count),
            ]
        }
        return ([conditions, "Most work of the main thread in one turn (ms)", head("Each frame of a scroll", "")] + Scroll.allCases.map(scroll)
            + Drop.allCases.flatMap(drop) + ["Nothing is judged here: the limits of STANDARDS.md are for --measure library."]).joined(separator: "\n")
    }
}
