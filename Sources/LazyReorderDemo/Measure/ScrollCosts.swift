import CoreGraphics

/// The numbers of a run with `--scroll --readers light`: a scroll at the edge with an item held, and the drops after.
nonisolated struct ReaderCosts: Equatable, Sendable {
    struct Kind: Hashable, Sendable {
        /// The picture is a view of the app's own, by `preview:`.
        let hasOwnPicture: Bool
        let hasReactions: Bool
    }

    struct Drop: Equatable, Sendable {
        /// The most work in one turn after the release.
        let workMs: Double
        /// How often the main thread was late for a frame after it.
        let late: Int
    }

    var edge: [Kind: ScrollCosts.ScrollTotals] = [:]
    var drops: [Kind: [Drop]] = [:]
    /// The same moves made without the library.
    var withoutLibraryMs: [Double] = []

    private static func picture(_ hasOwnPicture: Bool) -> String { hasOwnPicture ? "a view of preview:" : "the library's picture" }

    /// What is measured of a kind, for each line of STANDARDS.md: 4.1, 4.2 and 4.3.
    private func values(_ kind: Kind) -> [(metric: Metric, values: [Double])] {
        let of = drops[kind] ?? []
        // As in STANDARDS.md 4.5: the library's part is what is more than the same moves without it.
        let library = DropSummary.lowerMiddle(withoutLibraryMs).map { withoutLibrary in of.map { $0.workMs - withoutLibrary } } ?? []
        return [(.heldWork, edge[kind]?.workMs ?? []), (.libraryWork, library), (.lateFrames, of.map { Double($0.late) })]
    }

    /// The lines of STANDARDS.md with the reactions. Without them they are only shown.
    /// - Parameter problems: why no limit can be judged.
    func shortfalls(_ problems: [String]) -> [String] {
        guard problems.isEmpty else { return ["The limits are not judged: \(problems.joined(separator: ", "))"] }
        return [false, true].flatMap { hasOwnPicture in
            values(Kind(hasOwnPicture: hasOwnPicture, hasReactions: true)).compactMap { metric, values in
                guard let limit = metric.limit, let middle = DropSummary.middle(values), let worst = values.max() else { return "\(metric.title): not measured" }
                guard middle > limit.middle || worst > limit.worst else { return nil }
                return "\(metric.title): \(DropRecord.short(middle)) / \(DropRecord.short(worst)), limit \(DropRecord.short(limit.middle)) / \(DropRecord.short(limit.worst)) with \(Self.picture(hasOwnPicture)), MISSED"
            }
        }
    }

    func text(_ conditions: String) -> String {
        func cell(_ text: String) -> String { String(repeating: " ", count: max(0, 8 - text.count)) + text }
        func line(_ title: String, _ values: [Double], _ last: String = "") -> String {
            "  " + title + String(repeating: " ", count: max(1, 48 - title.count)) + cell(DropSummary.middle(values).map(DropRecord.short) ?? "-")
                + cell(values.max().map(DropRecord.short) ?? "-") + last
        }
        let lines = [false, true].flatMap { hasOwnPicture in
            ["With \(Self.picture(hasOwnPicture))"] + [false, true].flatMap { hasReactions in
                let kind = Kind(hasOwnPicture: hasOwnPicture, hasReactions: hasReactions), one = edge[kind] ?? .init(), name = hasReactions ? "with reactions" : "without reactions"
                let measured = values(kind).map(\.values)
                return [
                    line("\(name), each frame at the edge", measured[0], "   late \(one.late) of \(one.steps), \(one.workMs.count) frames measured, rows told \(one.told) times in them"),
                    line("\(name), a drop, the library's part", measured[1], "   \(measured[1].count) drops"),
                    line("\(name), late frames after a drop", measured[2]),
                ]
            }
        }
        return ([conditions, "Main thread, an item held at the edge at full speed (work in one turn in ms)",
                 String(repeating: " ", count: 50) + cell("middle") + cell("worst")] + lines
            + [line("the same moves without the library", withoutLibraryMs)]).joined(separator: "\n")
    }
}

extension DropSummary {
    /// The last lines of a run with readers: as those of a run with `--measure`, so that what is missed is read the same way.
    nonisolated static func text(forReaders shortfalls: [String]) -> String {
        (shortfalls.isEmpty ? ["4.1, 4.2 and 4.3 are met with the reactions"] : ["NOT MET, or not proven:"] + shortfalls.map { "    \($0)" }).joined(separator: "\n")
    }
}

/// What a run with `--scroll --readers slow` saw.
nonisolated struct SlowReaderResult: Equatable, Sendable {
    /// How long the reaction of a row takes.
    static let seconds = 0.03

    var drops = 0
    /// Drops after which the item was where the pointer had been.
    var landed = 0
    /// Rows told of the place, each change once.
    var told = 0
    var twiceInAFrame = 0
    var toldOfLeftPlace = 0
    /// The turns in which a row was told: how long the picture stood still, and how long the app's reaction took of it.
    var stoodStillMs: [Double] = []
    var appMs: [Double] = []

    var isRight: Bool { drops > 0 && landed == drops && told >= drops && twiceInAFrame == 0 && toldOfLeftPlace == 0 }

    func text(_ conditions: String) -> String {
        func line(_ title: String, _ values: [Double]) -> String {
            guard let middle = DropSummary.middle(values), let worst = values.max() else { return "  \(title): not measured" }
            return "  \(title): \(DropRecord.short(middle)) in the middle, \(DropRecord.short(worst)) at worst"
        }
        return [
            "The reaction of a row takes \(Int(Self.seconds * 1000)) ms. \(conditions)",
            "Drops that landed at the line: \(landed) of \(drops)",
            "Times a row was told of the place: \(told), more than once in a frame: \(twiceInAFrame), of a place that was left: \(toldOfLeftPlace)",
            "The picture stood still while a row was told (ms)",
            line("all of it", stoodStillMs),
            line("the app's reaction", appMs),
            line("the library's part and SwiftUI's", zip(stoodStillMs, appMs).map(-)),
            isRight ? "Every drop and every telling was right" : "WRONG: see above",
        ].joined(separator: "\n")
    }
}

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
        /// How often a view in a row was told of the place, in a run with reactions.
        var told = 0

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
            all.told += one.told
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
