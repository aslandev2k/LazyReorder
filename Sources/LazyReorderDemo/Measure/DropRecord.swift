/// The numbers of one drop, and two that only a whole run has: `workWithoutLibrary` and `libraryWork`.
/// Those with a limit are lines of STANDARDS.md.
nonisolated enum Metric: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case heldWork, dropWork, workWithoutLibrary = "plainWork", libraryWork, lateFrames, longestStop, allStill, pulseOver, itemStill, heldFrames, oldPlaceFrames, missingFrames, twiceFrames, unseenFrames, repeatedFrames
    case moveAt, moveWork, evaluatedRows, builtRows, keptRows

    var title: String {
        switch self {
        case .heldWork: "Most work in one turn, held (ms)"
        case .dropWork: "Most work in one turn, 0.5 s after (ms)"
        case .workWithoutLibrary: "SwiftUI's own part, the same moves without the library (ms)"
        case .libraryWork: "The library's part, the rest of it (ms)"
        case .lateFrames: "Late frames of the main thread, 0.5 s after"
        case .longestStop: "Longest stop of the main thread, 0.5 s after (ms)"
        case .allStill: "Until everything but a pulse stands still (ms)"
        case .pulseOver: "Until the pulse is over (ms)"
        case .itemStill: "Until the item stands still (ms)"
        case .heldFrames: "Frames before the first one with the new order"
        case .oldPlaceFrames: "Frames with the item in its old place"
        case .missingFrames: "Frames without the item"
        case .twiceFrames: "Frames with the item twice"
        case .unseenFrames: "Frames the recorder has not seen"
        case .repeatedFrames: "Frames the display repeated, not counted in 4.3"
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
        case .pulseOver: (700, 700)
        case .oldPlaceFrames, .missingFrames, .twiceFrames: (0, 0)
        case .dropWork, .workWithoutLibrary, .longestStop, .itemStill, .heldFrames, .unseenFrames, .repeatedFrames, .moveAt, .moveWork, .evaluatedRows, .builtRows, .keptRows: nil
        }
    }

    /// Whether a drop says something of this number.
    ///
    /// A pulse changes the picture for longer than the rest may, so with it nobody sees whether the rest stands still:
    /// only a drop with the pulse turned off tells that. A frame with the item in a wrong place counts in every
    /// drop. All else comes from the drops with the pulse, as people have them, if the run has any.
    func isCounted(byDropWithPulse hasPulse: Bool, inRunWithPulse isPulsing: Bool) -> Bool {
        needsEveryFrame || isProven(byDropWithPulse: hasPulse, inRunWithPulse: isPulsing)
    }

    /// Whether a drop in which nothing is wrong helps to prove that the limit is met.
    func isProven(byDropWithPulse hasPulse: Bool, inRunWithPulse isPulsing: Bool) -> Bool {
        self == .allStill ? !hasPulse : hasPulse || !isPulsing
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
    ///   - wantedIndex: the place in the group the drag aimed at. None for a drag by hand.
    ///   - isShown: whether the last picture shows the item in its place. None: not known.
    init(moveCount: Int, wantedIndex: Int?, landedIndex: Int, isOrderRight: Bool = true, isShown: Bool? = nil) {
        if moveCount == 0 { self = .noMove }
        else if moveCount > 1 { self = .movedTimes(moveCount) }
        else if let wantedIndex, wantedIndex != landedIndex { self = .wrongGap(landed: landedIndex) }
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
        var captureTimes: [Double]
        /// When the display went on showing the picture before, see `DropFrames.repeatedFrameTimes`. What it showed is known.
        var repeatedFrameTimes: [Double] = []
        /// When the recording ended.
        var recordingEnd: Double
        /// Where the marked item was before it was pressed. Empty when another item is dragged.
        var rangesBeforePress: [PixelRange]
        /// Where the item belongs now, if known.
        var place: PixelRange?
        var turns: [Turn]
        var ticks: [Tick]
        var moves: [MoveCall]
        var builtRows: Int
        var keptRows: Int
        /// When a row was evaluated.
        var evaluations: [Double]
        /// Whether a drop shows a pulse.
        var hasPulse = false
        /// The first items of the group after the drop, and those there should be, if known.
        var order: [Int]
        var expectedOrder: [Int]?
        /// Why this drop says nothing, if it does not.
        var flaw: String?
        /// The drag was meant to end with no move: it is right when none ran and the item is where it was.
        var isCancel = false
    }

    struct TurnNote: Codable, Equatable, Sendable {
        /// Milliseconds from the release to the start of the turn. Below zero: before it.
        let startMs: Double
        let lengthMs: Double
        let workMs: Double

        /// The keys of the file a run writes stay as they are, whatever the names here.
        private enum CodingKeys: String, CodingKey {
            case startMs = "ms"
            case lengthMs = "length"
            case workMs = "work"
        }
    }

    let number: Int
    let hasPulse: Bool
    let isCancel: Bool
    let wantedIndex: Int?
    let landedIndex: Int
    let outcome: DropOutcome
    /// Why this drop is left out of the summary. None: it counts. With `noPulse` it can break a limit, but prove none.
    let flaw: String?
    /// The first items of the group after the drop.
    let order: [Int]
    let moves: [MoveCall]
    let frames: [FrameNote]
    let turns: [TurnNote]
    /// Milliseconds from the release to each tick of the display.
    let ticks: [Double]
    /// Milliseconds from the release to each time the screen was looked at.
    let captureTimes: [Double]
    /// Milliseconds from the release to each frame nobody looked at.
    let unseenFrameTimes: [Double]
    /// Milliseconds from the release to each frame in which the display went on showing the picture before.
    let repeatedFrameTimes: [Double]
    /// The stretches in which the main thread was late for a frame.
    let stalls: [TurnNote]
    let values: [Metric: Double]

    /// The keys of the file a run writes stay as they are, whatever the names here.
    private enum CodingKeys: String, CodingKey {
        case number, hasPulse, isCancel, outcome, flaw, order, frames, turns, ticks, values
        case wantedIndex = "wanted"
        case landedIndex = "landed"
        case moves = "calls"
        case unseenFrameTimes, repeatedFrameTimes
        case captureTimes = "looks"
        case stalls = "stops"
    }

    /// - Parameters:
    ///   - wantedIndex: the place in the group the drag aimed at.
    ///   - landedIndex: the place in the group the item has after the drop.
    init(number: Int, wantedIndex: Int?, landedIndex: Int, raw: Raw) {
        let release = raw.release, end = raw.release + DropFrames.observedSeconds
        let shown = DropFrames(frames: raw.frames, release: release, rangesBeforePress: raw.rangesBeforePress, place: raw.place)
        let late = MainThreadStalls.find(turns: raw.turns, ticks: raw.ticks, from: release, to: end, until: raw.recordingEnd, period: raw.framePeriod)
        self.number = number
        hasPulse = raw.hasPulse
        isCancel = raw.isCancel
        self.wantedIndex = wantedIndex
        self.landedIndex = landedIndex
        outcome = raw.isCancel && !raw.moves.isEmpty ? .movedTimes(raw.moves.count) : DropOutcome(
            moveCount: raw.isCancel ? 1 : raw.moves.count, wantedIndex: wantedIndex, landedIndex: landedIndex,
            isOrderRight: raw.expectedOrder.map { $0 == raw.order } ?? true, isShown: raw.rangesBeforePress.isEmpty ? nil : shown.isInPlace
        )
        // Something changed long after the item stood still, and later than anything but a pulse may.
        let isPulseSeen = raw.hasPulse && shown.allStill > shown.itemStill + (Metric.allStill.limit?.worst ?? 0)
        flaw = raw.flaw ?? (
            raw.ticks.isEmpty ? "the display never called" : raw.captureTimes.isEmpty ? "the screen was never seen"
                // Without a move there is none to see.
                : raw.hasPulse && !isPulseSeen && !raw.moves.isEmpty ? Self.noPulse : nil
        )
        order = raw.order
        moves = raw.moves
        frames = shown.notes
        turns = raw.turns.filter { $0.end > raw.pressed && $0.start < end }.map {
            TurnNote(startMs: ($0.start - release) * 1000, lengthMs: ($0.end - $0.start) * 1000, workMs: $0.workSeconds * 1000)
        }
        ticks = raw.ticks.map(\.frameStart).filter { $0 >= release && $0 <= end }.map { ($0 - release) * 1000 }
        captureTimes = raw.captureTimes.filter { $0 >= release - 0.1 && $0 <= end }.map { ($0 - release) * 1000 }
        let unseen = DropFrames.unseenTimes(captureTimes: (raw.captureTimes + raw.repeatedFrameTimes).sorted(), from: release, to: end, period: raw.framePeriod)
        unseenFrameTimes = unseen.map { ($0 - release) * 1000 }
        repeatedFrameTimes = raw.repeatedFrameTimes.filter { $0 >= release && $0 <= end }.map { ($0 - release) * 1000 }
        stalls = late.map { TurnNote(startMs: ($0.lowerBound - release) * 1000, lengthMs: ($0.upperBound - $0.lowerBound) * 1000, workMs: Turn.mostWorkSeconds(in: raw.turns, from: $0.lowerBound, to: $0.upperBound) * 1000) }

        var values: [Metric: Double] = [
            .heldWork: Turn.mostWorkSeconds(in: raw.turns, from: raw.pressed, to: release) * 1000,
            .dropWork: Turn.mostWorkSeconds(in: raw.turns, from: release, to: end) * 1000,
            .lateFrames: Double(late.count),
            .longestStop: (late.map { $0.upperBound - $0.lowerBound }.max() ?? 0) * 1000,
            .unseenFrames: Double(unseenFrameTimes.count),
            .repeatedFrames: Double(repeatedFrameTimes.count),
            .evaluatedRows: Double(raw.evaluations.count { $0 >= release }),
            .builtRows: Double(raw.builtRows),
            .keptRows: Double(raw.keptRows),
        ]
        // With a pulse all stands still when it is gone: that says nothing of the items.
        if !raw.hasPulse {
            values[.allStill] = shown.allStill
        } else if isPulseSeen || shown.allStill > (Metric.pulseOver.limit?.worst ?? 0) {
            // Whatever still changes after the pulse's limit breaks it.
            values[.pulseOver] = shown.allStill
        }
        if !raw.rangesBeforePress.isEmpty {
            values[.itemStill] = shown.itemStill
            values[.heldFrames] = Double(shown.count(.held))
            values[.oldPlaceFrames] = Double(shown.count(.old))
            values[.missingFrames] = Double(shown.count(.missing))
            values[.twiceFrames] = Double(shown.count(.twice))
        }
        // It never got there: the time is at least as long as it was waited for, not none.
        if outcome == .notShown {
            for metric in [Metric.allStill, .itemStill] { values[metric] = values[metric].map { max($0, (raw.recordingEnd - release) * 1000) } }
        }
        if let call = raw.moves.first {
            values[.moveAt] = (call.time - release) * 1000
            values[.moveWork] = raw.moves.reduce(0) { $0 + $1.workSeconds } * 1000
        }
        self.values = values
    }

    /// The flaw of a drop that should have shown a pulse.
    static let noPulse = "no pulse was seen"

    /// Whether the summary counts it. A drop that held the main thread for so long that its pulse was not seen
    /// must not get away with it.
    var isCounted: Bool { flaw == nil || flaw == Self.noPulse }

    var sawEveryFrame: Bool { values[.unseenFrames] == 0 }

    /// One line for one drop.
    var line: String {
        let moveTexts = moves.map { call in "\(call.item) before \(call.before.map(String.init) ?? "the end") of group \(call.group)\(call.didChangeOrder ? "" : ", nothing changed")" }
        let numbers = [Metric.itemStill, .allStill, .pulseOver, .dropWork, .heldWork, .lateFrames].compactMap { metric in
            values[metric].map { "\(metric.rawValue) \(Self.short($0))" }
        }
        let aim = wantedIndex.map { " to \($0)" } ?? ""
        let left = flaw.map { " | \($0 == Self.noPulse ? "proves nothing" : "left out"): \($0)" } ?? ""
        func frames(_ what: String, _ times: [Double]) -> String { times.isEmpty ? "" : " | \(what) at \(times.prefix(5).map(Self.short).joined(separator: ", ")) ms\(times.count > 5 ? " and \(times.count - 5) more" : "")" }
        let gaps = frames("not seen: frames", unseenFrameTimes) + frames("repeated by the display: frames", repeatedFrameTimes)
        return "\(isCancel ? "cancel" : "drop") \(number)\(aim): \(outcome.text) | move: \(moveTexts.isEmpty ? "none" : moveTexts.joined(separator: "; ")) | \(numbers.joined(separator: ", "))\(gaps)\(left)"
    }

    static func short(_ value: Double) -> String {
        let tenths = (value * 10).rounded() / 10
        return tenths == tenths.rounded() ? String(Int(tenths)) : String(tenths)
    }
}

/// What a run was made with. STANDARDS.md asks for a release build, 120 frames a second and 20 drops.
nonisolated struct RunConditions: Codable, Equatable, Sendable {
    var provider: String
    var items: Int
    var heights: String
    /// How the mouse was moved.
    var mouse: String
    var isReleaseBuild: Bool
    var framesPerSecond: Int
    /// Whether Reduce Motion is on: then the library shows no pulse.
    var isMotionReduced = false
    /// Whether a strip that changes at every frame kept the display at its full rate, see `FrameRateStrip`.
    var hasFrameRateStrip = false
    /// Whether a second recorder looked at the whole screen meanwhile, see `LateChanges`.
    var hasWholeScreen = false
    /// `true` when the picture at the pointer has a shadow, a scale and an opacity around it. `nil` when not, and
    /// then the file a run writes has no key for it.
    var hasDecoratedPicture: Bool?
    /// `true` when each row was dragged by a handle, else `nil`, as above.
    var hasHandles: Bool?
    /// `true` when each drop went to the other list, else `nil`, as above.
    var goesToOtherList: Bool?
    /// `true` when the lists were horizontal, else `nil`, as above.
    var hasHorizontalLists: Bool?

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
            + (isReleaseBuild ? [] : ["a debug build"])
            + (framesPerSecond == 120 ? [] : ["a display of \(framesPerSecond) frames a second, not 120"])
            + (items >= 10_000 ? [] : ["fewer than 10,000 items"])
            + (isMotionReduced ? ["Reduce Motion is on"] : [])
    }

    var text: String {
        "\(provider), \(items) items, heights \(heights), mouse \(mouse), \(isReleaseBuild ? "release" : "debug") build, \(framesPerSecond) frames a second\(hasFrameRateStrip ? ", kept there by a strip at the edge" : "")\(hasWholeScreen ? ", the whole screen recorded too" : "")\(hasDecoratedPicture == true ? ", a decorated picture" : "")\(hasHandles == true ? ", dragged by a handle" : "")\(goesToOtherList == true ? ", each drop to the other list" : "")\(hasHorizontalLists == true ? ", horizontal lists" : "")"
    }

    /// The keys of the file a run writes stay as they are, whatever the names here.
    private enum CodingKeys: String, CodingKey {
        case items, heights, mouse, framesPerSecond, isMotionReduced, hasWholeScreen, hasDecoratedPicture, hasHandles, goesToOtherList, hasHorizontalLists
        case provider = "way"
        case isReleaseBuild = "isRelease"
        case hasFrameRateStrip = "hasBeat"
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
    /// Those of them with a pulse.
    let pulsingDrops: Int
    let onTarget: Int
    let leftOut: Int
    /// Those of `drops` that should have shown a pulse and did not.
    let withoutPulse: Int
    let rows: [Row]

    /// - Parameter workWithoutLibraryMs: the most work in one turn of each move made without the library in the same run, in
    ///   milliseconds. None: the library's part of the work is not known, so it is not judged.
    init(_ records: [DropRecord], conditions: RunConditions, workWithoutLibraryMs: [Double] = []) {
        let counted = records.filter(\.isCounted)
        self.conditions = conditions
        drops = counted.count
        leftOut = records.count - counted.count
        // The numbers of a miss count, so that none is hidden, but only drops that landed prove something.
        func landed(_ records: [DropRecord]) -> Int { records.count { $0.outcome == .landed } }
        onTarget = landed(counted)
        pulsingDrops = counted.count { $0.hasPulse }
        withoutPulse = counted.count { $0.flaw == DropRecord.noPulse }
        // The drops without a pulse never stand in for those with one, also when none was seen.
        let isPulsing = records.contains { $0.hasPulse }
        let lowerMiddleWithoutLibrary = Self.lowerMiddle(workWithoutLibraryMs)
        rows = Metric.allCases.compactMap { metric in
            let counted = counted.filter {
                // A cancel has no move to run: its frames say what they should.
                (!metric.needsMove || !$0.moves.isEmpty || $0.isCancel) && metric.isCounted(byDropWithPulse: $0.hasPulse, inRunWithPulse: isPulsing)
            }
            let proving = counted.filter { $0.flaw == nil && metric.isProven(byDropWithPulse: $0.hasPulse, inRunWithPulse: isPulsing) }
            func values(_ records: [DropRecord]) -> [Double] {
                switch metric {
                case .workWithoutLibrary: workWithoutLibraryMs
                // Below zero it stays as it is: cut to zero it would hide that the two can't be compared.
                case .libraryWork: lowerMiddleWithoutLibrary.map { withoutLibrary in records.compactMap { $0.values[.dropWork].map { $0 - withoutLibrary } } } ?? []
                default: records.compactMap { $0.values[metric] }
                }
            }
            let all = values(counted)
            // The worse one of the two: drops that prove nothing must not make it look better. SwiftUI's own part is
            // the same value that is taken off, so that the three rows add up.
            let middles = metric == .workWithoutLibrary ? [lowerMiddleWithoutLibrary] : [all, values(proving)].map(Self.middle)
            guard let middle = middles.compactMap(\.self).max(), let worst = all.max() else { return nil }
            var verdict: Verdict?
            if let limit = metric.limit, conditions.problems.isEmpty {
                // What breaks the limit counts in every drop. To prove that nothing does, enough of them must be fully seen.
                let sawAll = !metric.needsEveryFrame || proving.count { $0.sawEveryFrame && $0.outcome == .landed } >= RunConditions.neededDrops
                // What is taken off must be as sure as what it is taken off from.
                let hasWithoutLibrary = metric != .libraryWork || workWithoutLibraryMs.count >= RunConditions.neededDrops
                if middle > limit.middle || worst > limit.worst { verdict = .missed }
                else { verdict = landed(proving) >= RunConditions.neededDrops && sawAll && hasWithoutLibrary ? .met : .notProven }
            }
            return Row(metric: metric, drops: all.count, middle: middle, worst: worst, verdict: verdict)
        }
    }

    /// Whether a run must do one more drop. One the user's hand got into is left out, and another one done for it.
    /// Another one is also done for a drop with a frame or a pulse that was not seen, but that one still counts.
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
        let isPartUnknown = conditions.provider == ReorderProvider.library.rawValue && !rows.contains { $0.metric == .workWithoutLibrary }
        let part = isPartUnknown ? ["The library's part of the work is not judged: no moves were made without it."] : []
        let target = "On target: \(onTarget) of \(drops)\(leftOut == 0 ? "" : ", \(leftOut) more left out")"
        let missing = withoutPulse == 0 ? [] : ["No pulse was seen after \(withoutPulse) drops that should have shown one: they count where they break a limit, and prove nothing."]
        let pulse = missing + (pulsingDrops == 0 ? [] : [
            "Until everything but a pulse stands still: from the \(drops - pulsingDrops) drops with the pulse turned off, as it changes the picture for longer than the limit.",
            "Frames with the item in its old place, without it or twice: counted in all drops, but only those with the pulse prove that there is none. Every other number of a drop: from the \(pulsingDrops) with the pulse.",
        ])
        return ([conditions.text] + problems + part + pulse + [target, head] + lines).joined(separator: "\n")
    }
}
