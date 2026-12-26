/// The numbers of one drop, and two that only a whole run has: `plainWork` and `libraryWork`.
/// Those with a limit are lines of STANDARDS.md.
nonisolated enum Metric: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case heldWork, dropWork, plainWork, libraryWork, lateFrames, longestStop, allStill, rippleOver, itemStill, heldFrames, oldPlaceFrames, missingFrames, twiceFrames, unseenFrames
    case moveAt, moveWork, evaluatedRows, builtRows, keptRows

    var title: String {
        switch self {
        case .heldWork: "Most work in one turn, held (ms)"
        case .dropWork: "Most work in one turn, 0.5 s after (ms)"
        case .plainWork: "SwiftUI's own part, the same moves without the library (ms)"
        case .libraryWork: "The library's part, the rest of it (ms)"
        case .lateFrames: "Late frames, 0.5 s after"
        case .longestStop: "Longest stop of the main thread, 0.5 s after (ms)"
        case .allStill: "Until everything but a ripple stands still (ms)"
        case .rippleOver: "Until the ripple is over (ms)"
        case .itemStill: "Until the item stands still (ms)"
        case .heldFrames: "Frames before the first one with the new order"
        case .oldPlaceFrames: "Frames with the item in its old place"
        case .missingFrames: "Frames without the item"
        case .twiceFrames: "Frames with the item twice"
        case .unseenFrames: "Frames the recorder has not seen"
        case .moveAt: "Until the move ran (ms)"
        case .moveWork: "The app's own work in the move (ms)"
        case .evaluatedRows: "Rows evaluated after the release"
        case .builtRows: "Most rows in the lists at once"
        case .keptRows: "Most rows kept in memory"
        }
    }

    /// From STANDARDS.md, sections 3 and 4. Never raised to make a run pass.
    ///
    /// While an item is held the whole turn counts. After the release only the library's part does.
    var limit: (middle: Double, worst: Double)? {
        switch self {
        case .heldWork, .libraryWork: (4, 8)
        case .lateFrames: (0, 1)
        case .allStill: (120, 120)
        case .rippleOver: (700, 700)
        case .oldPlaceFrames, .missingFrames, .twiceFrames: (0, 0)
        case .dropWork, .plainWork, .longestStop, .itemStill, .heldFrames, .unseenFrames, .moveAt, .moveWork, .evaluatedRows, .builtRows, .keptRows: nil
        }
    }

    /// Whether a frame nobody looked at could have broken the limit.
    var needsEveryFrame: Bool {
        switch self {
        case .oldPlaceFrames, .missingFrames, .twiceFrames: true
        default: false
        }
    }

    /// What the frames of a drop say means nothing when no move ran.
    var needsMove: Bool {
        switch self {
        case .heldWork, .builtRows, .keptRows: false
        default: true
        }
    }
}

nonisolated enum DropOutcome: Codable, Equatable, Sendable {
    /// Moved once, to the wanted place, or to any place when none was named.
    case landed
    case noMove
    /// Moved once, but to another place.
    case wrongGap(landed: Int)
    case movedTimes(Int)
    /// The item is right, but others around it are not where they were.
    case wrongOrder
    /// The app has it in its place, but the screen shows it somewhere else.
    case notShown

    /// - Parameters:
    ///   - wanted: the place in the group the drag aimed at. None for a drag by hand.
    ///   - isShown: whether the last picture shows the item in its place. None: not known.
    init(calls: Int, wanted: Int?, landed: Int, isOrderRight: Bool = true, isShown: Bool? = nil) {
        if calls == 0 { self = .noMove }
        else if calls > 1 { self = .movedTimes(calls) }
        else if let wanted, wanted != landed { self = .wrongGap(landed: landed) }
        else if !isOrderRight { self = .wrongOrder }
        else if isShown == false { self = .notShown }
        else { self = .landed }
    }

    var text: String {
        switch self {
        case .landed: "landed"
        case .noMove: "MISS, the move never ran"
        case .wrongGap(let index): "MISS, landed at \(index)"
        case .movedTimes(let count): "MISS, the move ran \(count) times"
        case .wrongOrder: "MISS, other items changed their order"
        case .notShown: "MISS, the screen does not show it in its place"
        }
    }
}

/// All that is known of one drop: the raw times, and the numbers made of them.
nonisolated struct DropRecord: Codable, Sendable {
    /// What a recorder has noted from the press until after the drop. Times in seconds of the media clock.
    struct Raw: Sendable {
        var pressed: Double
        var release: Double
        /// Length of one frame of the display, in seconds.
        var framePeriod: Double
        var frames: [ScreenFrame]
        /// Every time the screen was looked at.
        var looks: [Double]
        /// When the recording ended.
        var until: Double
        /// Where the marked item was before it was pressed. Empty when another item is dragged.
        var old: [PixelRange]
        /// Where the item belongs now, if known.
        var place: PixelRange?
        var turns: [Turn]
        var ticks: [Tick]
        var calls: [MoveCall]
        var builtRows: Int
        var keptRows: Int
        /// When a row was evaluated.
        var evaluations: [Double]
        /// Whether the way to drag shows a ripple.
        var hasRipple = false
        /// Whether the part of the picture beside the ripple is known. By hand it is not.
        var isRippleKnown = true
        /// The first items of the group after the drop, and those there should be, if known.
        var order: [Int]
        var expectedOrder: [Int]?
        /// Why this drop says nothing, if it does not.
        var flaw: String?
    }

    struct TurnNote: Codable, Equatable, Sendable {
        /// Milliseconds from the release to the start of the turn. Below zero: before it.
        let ms: Double
        let length: Double
        let work: Double
    }

    let number: Int
    let wanted: Int?
    let landed: Int
    let outcome: DropOutcome
    /// Why this drop is left out of the summary. None: it counts.
    let flaw: String?
    /// The first items of the group after the drop.
    let order: [Int]
    let calls: [MoveCall]
    let frames: [FrameNote]
    let turns: [TurnNote]
    /// Milliseconds from the release to each tick of the display.
    let ticks: [Double]
    /// Milliseconds from the release to each time the screen was looked at.
    let looks: [Double]
    /// The stretches in which the main thread was late for a frame.
    let stops: [TurnNote]
    let values: [Metric: Double]

    /// - Parameters:
    ///   - wanted: the place in the group the drag aimed at.
    ///   - landed: the place in the group the item has after the drop.
    init(number: Int, wanted: Int?, landed: Int, raw: Raw) {
        let release = raw.release, end = raw.release + DropFrames.window
        let shown = DropFrames(frames: raw.frames, release: release, old: raw.old, place: raw.place)
        let late = MainThreadStops.find(turns: raw.turns, ticks: raw.ticks, from: release, to: end, until: raw.until, period: raw.framePeriod)
        self.number = number
        self.wanted = wanted
        self.landed = landed
        outcome = DropOutcome(
            calls: raw.calls.count, wanted: wanted, landed: landed,
            isOrderRight: raw.expectedOrder.map { $0 == raw.order } ?? true, isShown: raw.old.isEmpty ? nil : shown.isInPlace
        )
        flaw = raw.flaw ?? (raw.ticks.isEmpty ? "the display never called" : raw.looks.isEmpty ? "the screen was never seen" : nil)
        order = raw.order
        calls = raw.calls
        frames = shown.notes
        turns = raw.turns.filter { $0.end > raw.pressed && $0.start < end }.map {
            TurnNote(ms: ($0.start - release) * 1000, length: ($0.end - $0.start) * 1000, work: $0.work * 1000)
        }
        ticks = raw.ticks.map(\.frame).filter { $0 >= release && $0 <= end }.map { ($0 - release) * 1000 }
        looks = raw.looks.filter { $0 >= release - 0.1 && $0 <= end }.map { ($0 - release) * 1000 }
        stops = late.map { TurnNote(ms: ($0.lowerBound - release) * 1000, length: ($0.upperBound - $0.lowerBound) * 1000, work: Turn.mostWork(in: raw.turns, from: $0.lowerBound, to: $0.upperBound) * 1000) }

        var values: [Metric: Double] = [
            .heldWork: Turn.mostWork(in: raw.turns, from: raw.pressed, to: release) * 1000,
            .dropWork: Turn.mostWork(in: raw.turns, from: release, to: end) * 1000,
            .lateFrames: Double(late.count),
            .longestStop: (late.map { $0.upperBound - $0.lowerBound }.max() ?? 0) * 1000,
            .allStill: shown.allStill,
            .unseenFrames: Double(DropFrames.unseen(looks: raw.looks, from: release, to: end, period: raw.framePeriod)),
            .evaluatedRows: Double(raw.evaluations.count { $0 >= release }),
            .builtRows: Double(raw.builtRows),
            .keptRows: Double(raw.keptRows),
        ]
        if raw.hasRipple {
            values[.rippleOver] = shown.rippleOver
            if !raw.isRippleKnown { values[.allStill] = nil }
        }
        if !raw.old.isEmpty {
            values[.itemStill] = shown.itemStill
            values[.heldFrames] = Double(shown.count(.held))
            values[.oldPlaceFrames] = Double(shown.count(.old))
            values[.missingFrames] = Double(shown.count(.missing))
            values[.twiceFrames] = Double(shown.count(.twice))
        }
        // It never got there: the time is at least as long as it was waited for, not none.
        if outcome == .notShown, values[.allStill] != nil {
            values[.allStill] = max(shown.allStill, (raw.until - release) * 1000)
            values[.itemStill] = max(shown.itemStill, (raw.until - release) * 1000)
        }
        if let call = raw.calls.first {
            values[.moveAt] = (call.at - release) * 1000
            values[.moveWork] = raw.calls.reduce(0) { $0 + $1.work } * 1000
        }
        self.values = values
    }

    var sawEveryFrame: Bool { values[.unseenFrames] == 0 }

    /// One line for one drop.
    var line: String {
        let moves = calls.map { call in "\(call.item) before \(call.before.map(String.init) ?? "the end") of group \(call.group)\(call.changed ? "" : ", nothing changed")" }
        let numbers = [Metric.itemStill, .allStill, .dropWork, .heldWork, .lateFrames].compactMap { metric in
            values[metric].map { "\(metric.rawValue) \(Self.short($0))" }
        }
        let aim = wanted.map { " to \($0)" } ?? ""
        let left = flaw.map { " | left out: \($0)" } ?? ""
        return "drop \(number)\(aim): \(outcome.text) | move: \(moves.isEmpty ? "none" : moves.joined(separator: "; ")) | \(numbers.joined(separator: ", "))\(left)"
    }

    static func short(_ value: Double) -> String {
        let tenths = (value * 10).rounded() / 10
        return tenths == tenths.rounded() ? String(Int(tenths)) : String(tenths)
    }
}

/// What a run was made with. STANDARDS.md asks for a release build, 120 frames a second and 20 drops.
nonisolated struct RunConditions: Codable, Equatable, Sendable {
    var way: String
    var items: Int
    var heights: String
    /// How the mouse was moved.
    var mouse: String
    var isRelease: Bool
    var framesPerSecond: Int
    /// Whether a strip that changes at every frame kept the display at its full rate, see `Beat`.
    var hasBeat = false
    /// Whether a second recorder looked at the whole screen meanwhile, see `LateChanges`.
    var hasWholeScreen = false

    static let neededDrops = 20
    static let byHand = "by hand"

    static var isReleaseBuild: Bool {
        #if DEBUG
        false
        #else
        true
        #endif
    }

    /// Why the limits can't be judged with it.
    var problems: [String] {
        (mouse == Self.byHand ? ["drags by hand"] : [])
            + (isRelease ? [] : ["a debug build"])
            + (framesPerSecond == 120 ? [] : ["a display of \(framesPerSecond) frames a second, not 120"])
            + (items >= 10_000 ? [] : ["fewer than 10,000 items"])
    }

    var text: String {
        "\(way), \(items) items, heights \(heights), mouse \(mouse), \(isRelease ? "release" : "debug") build, \(framesPerSecond) frames a second\(hasBeat ? ", kept there by a strip at the edge" : "")\(hasWholeScreen ? ", the whole screen recorded too" : "")"
    }
}

/// The middle and the worst value of each number over all drops.
nonisolated struct DropSummary: Codable, Sendable {
    enum Verdict: String, Codable, Sendable {
        case met
        case missed = "MISSED"
        /// Nothing was seen that breaks the limit, but not everything was seen.
        case notProven = "not proven"
    }

    struct Row: Codable, Equatable, Sendable {
        let metric: Metric
        let drops: Int
        let middle: Double
        let worst: Double
        /// None: STANDARDS.md has no limit for it, or the run can't judge it.
        let verdict: Verdict?
    }

    let conditions: RunConditions
    let drops: Int
    let onTarget: Int
    let leftOut: Int
    let rows: [Row]

    /// - Parameter plainMoves: the most work in one turn of each move made without the library in the same run, in
    ///   milliseconds. None: the library's part of the work is not known, so it is not judged.
    init(_ records: [DropRecord], conditions: RunConditions, plainMoves: [Double] = []) {
        let good = records.filter { $0.flaw == nil }
        self.conditions = conditions
        drops = good.count
        leftOut = records.count - good.count
        // The numbers of a miss count, so that none is hidden, but only drops that landed prove something.
        let landed = good.count { $0.outcome == .landed }
        onTarget = landed
        let plain = Self.lowerMiddle(plainMoves)
        rows = Metric.allCases.compactMap { metric in
            let counted = good.filter { !metric.needsMove || !$0.calls.isEmpty }
            let values: [Double] = switch metric {
            case .plainWork: plainMoves
            // Below zero it stays as it is: cut to zero it would hide that the two can't be compared.
            case .libraryWork: plain.map { plain in counted.compactMap { $0.values[.dropWork].map { $0 - plain } } } ?? []
            default: counted.compactMap { $0.values[metric] }
            }
            guard let middle = Self.middle(values), let worst = values.max() else { return nil }
            var verdict: Verdict?
            if let limit = metric.limit, conditions.problems.isEmpty {
                // What breaks the limit counts in every drop. To prove that nothing does, enough of them must be fully seen.
                let sawAll = !metric.needsEveryFrame || counted.count { $0.sawEveryFrame && $0.outcome == .landed } >= RunConditions.neededDrops
                // What is taken off must be as sure as what it is taken off from.
                let hasPlain = metric != .libraryWork || plainMoves.count >= RunConditions.neededDrops
                if middle > limit.middle || worst > limit.worst { verdict = .missed }
                else { verdict = landed >= RunConditions.neededDrops && sawAll && hasPlain ? .met : .notProven }
            }
            return Row(metric: metric, drops: values.count, middle: middle, worst: worst, verdict: verdict)
        }
    }

    /// Whether a run must do one more drop. One the user's hand got into is left out, and another one done for it.
    /// Another one is also done for a drop with a frame that was not seen, but that one still counts.
    /// - Parameter spare: how many more than `wanted` there can be.
    static func needsAnother(after records: [DropRecord], wanted: Int, spare: Int) -> Bool {
        records.count { $0.flaw == nil && $0.sawEveryFrame } < wanted && records.count < wanted + spare
    }

    /// Of two values in the middle the higher one: a real value, and never a flattering one where less is better.
    static func middle(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.sorted()[values.count / 2]
    }

    /// Of two values in the middle the lower one: for a value that is taken off, where the higher one would flatter.
    static func lowerMiddle(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.sorted()[(values.count - 1) / 2]
    }

    var text: String {
        func cell(_ text: String, _ width: Int) -> String { String(repeating: " ", count: max(0, width - text.count)) + text }
        let title = Metric.allCases.map(\.title.count).max() ?? 0
        let lines = rows.map { row in
            let limit = row.metric.limit.map { "limit \(DropRecord.short($0.middle)) / \(DropRecord.short($0.worst))" } ?? ""
            return [
                row.metric.title + String(repeating: " ", count: title - row.metric.title.count),
                cell(DropRecord.short(row.middle), 8), cell(DropRecord.short(row.worst), 8), cell("\(row.drops)", 6), "  \(limit) \(row.verdict?.rawValue ?? "")",
            ].joined()
        }
        let head = String(repeating: " ", count: title) + cell("middle", 8) + cell("worst", 8) + cell("drops", 6)
        let problems = conditions.problems.isEmpty ? [] : ["The limits are not judged: \(conditions.problems.joined(separator: ", "))."]
        let isPartUnknown = conditions.way == DragWay.library.rawValue && !rows.contains { $0.metric == .plainWork }
        let part = isPartUnknown ? ["The library's part of the work is not judged: no moves were made without it."] : []
        let target = "On target: \(onTarget) of \(drops)\(leftOut == 0 ? "" : ", \(leftOut) more left out")"
        return ([conditions.text] + problems + part + [target, head] + lines).joined(separator: "\n")
    }
}
