import AppKit
import Observation
import SwiftUI
import Testing
@testable import LazyReorder

private typealias Move = LazyReorderMove<Int, Int>

/// What one view of the app was handed of the drag.
private struct Told: Equatable, CustomStringConvertible {
    var isTargeted = false, acceptsHeldItem = false
    static let nothing = Told()
    static let takes = Told(acceptsHeldItem: true)
    static let isHereAndTakes = Told(isTargeted: true, acceptsHeldItem: true)
    static let isHereAndRefuses = Told(isTargeted: true)
    var description: String { "\(isTargeted ? "targeted" : "-") \(acceptsHeldItem ? "accepts" : "-")" }
}

/// Each time a view of the app was evaluated, with what it read, and what it was handed last.
private final class Reactions {
    var evaluations: [(name: String, told: Told)] = []
    var last: [String: Told] = [:]
    var onEvaluate: (String, Told) -> Void = { _, _ in }

    func note(_ name: String, _ told: Told) {
        evaluations.append((name, told))
        onEvaluate(name, told)
        last[name] = told
    }

    var names: Set<String> { Set(evaluations.map(\.name)) }
    func wasTargeted(_ name: String) -> Bool { evaluations.contains { $0.name == name && $0.told.isTargeted } }
}

/// Counts the passes in which the list was laid out before the main run loop slept, as the system draws then, and how
/// many there had been when the line or the background of the library last changed.
private final class Passes {
    private(set) var count = 0
    private(set) var countAtPlace = 0
    private var observer: CFRunLoopObserver?
    private weak var list: HiddenWindowList?

    init(of list: HiddenWindowList) {
        self.list = list
        observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 1_999_999) { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.list?.view.layoutSubtreeIfNeeded()
                self?.count += 1
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        watchThePlace()
    }

    private func watchThePlace() {
        withObservationTracking { _ = (list?.state.line, list?.state.highlight) } onChange: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.observer != nil else { return }
                self.countAtPlace = self.count
                self.watchThePlace()
            }
        }
    }

    func stop() {
        CFRunLoopObserverInvalidate(observer)
        observer = nil
    }
}

/// What the app's own rule reads.
@Observable private final class Rules {
    var isFull = false
    @ObservationIgnored var askedGroupIDs: [Int] = []
}

/// What the app changes for its lists alone: nothing around them is evaluated for it.
@Observable private final class LateGroups {
    /// The groups whose rows the app has not shown yet.
    var unbuiltGroupIDs: Set<Int>
    /// Counted up, so that every list is evaluated again.
    var revision = 0
    init(_ unbuiltGroupIDs: Set<Int>) { self.unbuiltGroupIDs = unbuiltGroupIDs }
}

private struct UnlessLate<Content: View>: View {
    let lateGroups: LateGroups?, groupID: Int
    let content: (_ revision: Int) -> Content

    var body: some View {
        if lateGroups?.unbuiltGroupIDs.contains(groupID) != true { content(lateGroups?.revision ?? 0) }
    }
}

/// How the app animates a reaction.
private enum Animating: CaseIterable { case none, value, onChange, task, transition }

/// Green where the item is and is taken, red where it is refused, else nothing.
private struct Paint: View {
    let told: Told
    var animating = Animating.none
    @State private var shown = Told.nothing

    var body: some View {
        switch animating {
        case .none: fill(told)
        case .value: fill(told).animation(.linear(duration: 2), value: told.isTargeted)
        case .onChange: fill(shown).onChange(of: told) { withAnimation(.linear(duration: 2)) { shown = told } }
        case .task: fill(shown).task(id: told.isTargeted) { withAnimation(.linear(duration: 2)) { shown = told } }
        case .transition:
            ZStack {
                if told.isTargeted { fill(told).transition(.opacity) }
            }
            .animation(.linear(duration: 2), value: told.isTargeted)
        }
    }

    private func fill(_ told: Told) -> some View {
        Rectangle().fill(told.isTargeted ? told.acceptsHeldItem ? Color(red: 0, green: 1, blue: 0) : Color(red: 1, green: 0, blue: 0) : Color.clear)
    }
}

/// Five lists side by side, 60 wide each, one group in each, with a heading of 36 and rows of 40: group 0 with three
/// rows from 36, the empty group 1, group 2, which refuses every item, group 3, closed, and group 4, closed, whose heading
/// takes no drop. A reader of the app is behind each list, and one in what the empty group shows.
private struct Columns: View {
    let model: ListModel, state: DragState<Int, Int>, reactions: Reactions
    /// Of which groups anything is read.
    var readGroupIDs: Set<Int> = [0, 1, 2, 3, 4]
    var rules: Rules?
    var isToldOfDrags = false
    var animating = Animating.none
    /// The reader of each group is around its list, not behind it.
    var isAroundList = false
    var readerDelay: Duration?
    var opensGroupAfter: Duration?
    var lateGroups: LateGroups?

    static func model() -> ListModel {
        ListModel([[0, 1, 2], [], [200], [300], [400]].enumerated().map { ItemGroup(id: $0, items: $1.map { Item(id: $0) }) })
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(model.groups) { group in
                if isAroundList {
                    LazyReorderGroupReader(of: group.id) { state in
                        let _ = note("column \(group.id)", Told(isTargeted: state.isTargeted, acceptsHeldItem: state.acceptsHeldItem))
                        list(group)
                    }
                } else if readGroupIDs.contains(group.id) {
                    list(group).background {
                        LazyReorderGroupReader(of: group.id) { state in
                            let told = Told(isTargeted: state.isTargeted, acceptsHeldItem: state.acceptsHeldItem)
                            let _ = note("column \(group.id)", told)
                            Paint(told: told, animating: animating)
                        }
                    }
                } else {
                    list(group)
                }
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) },
            allowsMove: rules.map { rules in { _, move in rules.askedGroupIDs.append(move.destination.groupID); return !rules.isFull } },
            preview: nil, state: state, onDragChange: isToldOfDrags ? { model.noteDragChange($0) } : nil
        ))
        .tint(Color(red: 0, green: 0, blue: 1))
    }

    private func note(_ name: String, _ told: Told) {
        if let readerDelay, reactions.last[name]?.isTargeted != told.isTargeted { usleep(useconds_t(readerDelay.components.attoseconds / 1_000_000_000_000)) }
        reactions.note(name, told)
    }

    private func list(_ group: ItemGroup) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if readGroupIDs.contains(group.id), !isAroundList {
                    LazyReorderHeading(of: group.id) { heading in
                        let _ = note("heading \(group.id)", Told(isTargeted: heading.isTargeted, acceptsHeldItem: heading.acceptsHeldItem))
                        Color.clear.frame(height: 36)
                    }
                    .lazyReorderHeadingBehavior(opensGroupAfter: opensGroupAfter, acceptsDrop: group.id != 4)
                } else {
                    LazyReorderHeading(of: group.id) { Color.clear.frame(height: 36) }
                        .lazyReorderHeadingBehavior(opensGroupAfter: opensGroupAfter, acceptsDrop: group.id != 4)
                }
                UnlessLate(lateGroups: lateGroups, groupID: group.id) { revision in
                    LazyReorderForEach(
                        group.items, in: group.id, isOpen: group.id >= 3 ? false : nil, canDrag: { _ in revision >= 0 },
                        acceptsDrop: group.id == 2 ? { _ in false } : nil
                    ) {
                        TestRow(item: $0, model: model)
                    } empty: {
                        if readGroupIDs.contains(group.id) {
                            LazyReorderGroupReader(of: group.id) { state in
                                let _ = note("empty \(group.id)", Told(isTargeted: state.isTargeted, acceptsHeldItem: state.acceptsHeldItem))
                                Color.clear.frame(height: 32)
                            }
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
    }
}

/// A point of `Columns` where item 0, taken at `press`, is held.
private enum Point {
    static let press = CGPoint(x: 30, y: 56)
    static let group0 = CGPoint(x: 30, y: 130)
    static let empty1 = CGPoint(x: 90, y: 52)
    static let refusing2 = CGPoint(x: 150, y: 56)
    static let heading3 = CGPoint(x: 210, y: 18)
    static let heading4 = CGPoint(x: 270, y: 18)
    static let outside = CGPoint(x: -40, y: 100)
}

/// What everyone is told while the item is at rest, over no group.
private let atRest: [String: Told] = [
    "column 0": .takes, "column 1": .takes, "column 2": .nothing, "column 3": .takes, "column 4": .nothing, "empty 1": .takes,
    "heading 0": .nothing, "heading 1": .nothing, "heading 2": .nothing, "heading 3": .takes, "heading 4": .nothing,
]

private func expected(_ changes: [String: Told]) -> [String: Told] { atRest.merging(changes) { $1 } }

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    @Suite(.serialized) struct ReactionTests {
        private func makeList(_ reactions: Reactions, _ configure: (inout Columns) -> Void = { _ in }, model: ListModel = Columns.model()) -> HiddenWindowList {
            let list = HiddenWindowList(model) { model, state in
                var columns = Columns(model: model, state: state, reactions: reactions)
                configure(&columns)
                return columns
            }
            list.wait("the headings are there") { list.state.headings.headingFrames.count == model.groups.count }
            return list
        }

        /// Item 0 of group 0, at 36 to 76, is held at this point.
        private func hold(_ point: CGPoint, in list: HiddenWindowList) { list.hold(from: Point.press, at: point) }

        /// Held there, and everyone has been told.
        private func holdAndWait(_ point: CGPoint, in list: HiddenWindowList) async throws {
            hold(point, in: list)
            try await list.runDelayedWork()
        }

        // MARK: When it is told

        /// The line and the picture of a new place are drawn before a view of the app is evaluated for it: a slow one holds
        /// back neither, also while the pointer moves every 8 ms. Drawn: a whole pass of layout, after which the main run
        /// loop goes to sleep, lies in between.
        @Test func aSlowReaderNeverHoldsBackTheLine() async throws {
            let reactions = Reactions()
            let list = makeList(reactions) { $0.readerDelay = .milliseconds(30) }
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            let passes = Passes(of: list)
            defer { passes.stop() }
            var held: [String] = [], changes = 0
            reactions.onEvaluate = { [weak reactions] name, told in
                guard reactions?.last[name]?.isTargeted != told.isTargeted else { return }
                changes += 1
                if passes.count == passes.countAtPlace { held.append("\(name) \(told)") }
            }
            let points = [Point.group0, Point.empty1, CGPoint(x: 30, y: 90), Point.refusing2, Point.heading3]
            var next = 0
            let timer = Timer(timeInterval: 0.008, repeats: true) { [weak list] _ in
                MainActor.assumeIsolated {
                    next += 1
                    list?.state.drag(from: Point.press, to: points[next % points.count], takesPicture: true)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            try await Task.sleep(for: .milliseconds(2500))
            timer.invalidate()
            #expect(changes >= 20 && held.isEmpty, "\(held.count) of \(changes) were evaluated before the line was drawn: \(held.prefix(4))")
        }

        @Test func aPlaceIsToldOnceAFrameAndOnlyTheNewest() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            reactions.evaluations = []
            for point in [Point.empty1, Point.refusing2, Point.heading3] {
                hold(point, in: list)
                list.turn()
            }
            try await list.runDelayedWork()
            #expect(!reactions.wasTargeted("column 1") && !reactions.wasTargeted("column 2"), "\(reactions.evaluations)")
            #expect(reactions.last["column 3"] == .isHereAndTakes && reactions.evaluations.filter { $0.name == "column 3" }.count == 1, "\(reactions.evaluations)")
        }

        @Test func aPlaceThatWasLeftIsNeverTold() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            #expect(reactions.last["column 0"] == .isHereAndTakes)
            reactions.evaluations = []
            hold(Point.refusing2, in: list)
            list.turn()
            try await holdAndWait(Point.group0, in: list)
            #expect(reactions.evaluations.isEmpty, "\(reactions.evaluations)")
        }

        // MARK: What is told

        /// A group with rows, an empty one, a closed one, one in another list, one that refuses, and none.
        @Test func theValuesSayWhereTheItemIsAndWhetherItWouldBeTaken() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            let places: [(point: CGPoint, told: [String: Told])] = [
                (Point.group0, expected(["column 0": .isHereAndTakes])),
                (Point.empty1, expected(["column 1": .isHereAndTakes, "empty 1": .isHereAndTakes])),
                (Point.refusing2, expected(["column 2": .isHereAndRefuses])),
                (Point.heading3, expected(["column 3": .isHereAndTakes, "heading 3": .isHereAndTakes])),
                (Point.heading4, expected(["column 4": .isHereAndRefuses, "heading 4": .isHereAndRefuses])),
                (Point.outside, atRest),
                (Point.group0, expected(["column 0": .isHereAndTakes])),
            ]
            for (point, told) in places {
                try await holdAndWait(point, in: list)
                for (name, value) in told.sorted(by: { $0.key < $1.key }) where reactions.last[name] != nil {
                    #expect(reactions.last[name] == value, "\(name) at \(point)")
                }
                #expect(Set(told.keys) == Set(reactions.last.keys))
            }
            list.state.cancel()
            try await list.runDelayedWork()
            #expect(reactions.last.values.allSatisfy { $0 == .nothing }, "\(reactions.last)")
        }

        @Test func aRefusingGroupIsTargetedAndTakesNothing() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            try await holdAndWait(Point.refusing2, in: list)
            #expect(reactions.last["column 2"] == .isHereAndRefuses && list.state.line == nil && list.state.highlight == nil)
            try await holdAndWait(Point.heading4, in: list)
            #expect(reactions.last["heading 4"] == .isHereAndRefuses && reactions.last["column 4"] == .isHereAndRefuses && list.state.highlight == nil)
            list.drop(Point.heading4)
            try await list.runDelayedWork()
            #expect(list.model.moves.isEmpty && reactions.last["heading 4"] == .nothing && reactions.last["column 4"] == .nothing)
        }

        // MARK: What is evaluated

        @Test func onlyTheReadersOfAChangedValueAreEvaluated() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            reactions.evaluations = []
            try await holdAndWait(Point.empty1, in: list)
            #expect(reactions.names == ["column 0", "column 1", "empty 1"], "\(reactions.evaluations)")
            reactions.evaluations = []
            try await holdAndWait(Point.heading3, in: list)
            #expect(reactions.names == ["column 1", "empty 1", "column 3", "heading 3"], "\(reactions.evaluations)")
        }

        @Test func aMoveWithinAPlaceEvaluatesNoReader() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            #expect(reactions.last["column 0"] == .isHereAndTakes)
            reactions.evaluations = []
            list.model.evaluatedItemIDs = []
            for step in 0..<12 {
                hold(CGPoint(x: 20 + CGFloat(step), y: 122 + CGFloat(step)), in: list)
                try await Task.sleep(for: .milliseconds(10))
                list.turn()
            }
            try await list.runDelayedWork()
            #expect(reactions.evaluations.isEmpty && list.model.evaluatedItemIDs.isEmpty, "\(reactions.evaluations) \(list.model.evaluatedItemIDs)")
        }

        @Test func aReaderOnTheListEvaluatesNoRowAndIsSeen() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            #expect(list.colors(inPixelColumn: 5)[300] == .green)
            list.model.evaluatedItemIDs = []
            try await holdAndWait(Point.refusing2, in: list)
            #expect(list.colors(inPixelColumn: 125)[300] == .red && list.colors(inPixelColumn: 5)[300] != .green)
            try await holdAndWait(Point.group0, in: list)
            #expect(list.model.evaluatedItemIDs.isEmpty, "\(list.model.evaluatedItemIDs)")
        }

        @Test func onlyGroupsThatAreReadAreAskedAndOnce() async throws {
            let reactions = Reactions(), rules = Rules()
            let list = makeList(reactions) { ($0.readGroupIDs, $0.rules) = ([1, 3], rules) }
            defer { list.close() }
            /// The questions about the end of a group that the pointer is not in.
            func askedOfOthers() -> [Int] { rules.askedGroupIDs.filter { $0 != 0 }.sorted() }
            try await holdAndWait(Point.group0, in: list)
            #expect(askedOfOthers() == [1, 3] && reactions.last["column 1"] == .takes, "\(rules.askedGroupIDs)")
            for point in [CGPoint(x: 30, y: 90), CGPoint(x: 40, y: 92), CGPoint(x: 30, y: 150), Point.group0] { try await holdAndWait(point, in: list) }
            #expect(askedOfOthers() == [1, 3], "\(rules.askedGroupIDs)")
            rules.isFull = true
            try await list.runDelayedWork()
            try await list.runDelayedWork()
            #expect(askedOfOthers() == [1, 1, 3, 3] && reactions.last["column 1"] == .nothing && reactions.last["column 3"] == .nothing, "\(rules.askedGroupIDs) \(reactions.last)")
        }

        /// Its rows come after the readers, as of a group off screen: the pointer stays where it is.
        @Test func aGroupWhoseRowsAreBuiltLaterIsToldToTakeTheItem() async throws {
            let reactions = Reactions(), lateGroups = LateGroups([3])
            // With no group that has a rule of its own, no answer is kept that the new rows would outdate.
            let list = makeList(reactions) { ($0.readGroupIDs, $0.lateGroups) = ([0, 1, 3, 4], lateGroups) }
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            #expect(reactions.last["column 3"] == .nothing)
            lateGroups.unbuiltGroupIDs = []
            try await list.waitForDelayedWork("group 3 is told to take the item") { reactions.last["column 3"] == .takes }
            #expect(reactions.last["column 3"] == .takes)
        }

        @Test func aMoveWithinAPlaceTellsNothingWhileTheDragHoldsAGroupOpen() async throws {
            let reactions = Reactions(), list = makeList(reactions) { $0.opensGroupAfter = .milliseconds(20) }
            defer { list.close() }
            try await holdAndWait(Point.heading3, in: list)
            try await list.waitForDelayedWork("group 3 opens") { list.state.groupsOpenedByDrag[3] != nil }
            // The lower half of its one row, at 36 to 76.
            try await holdAndWait(CGPoint(x: 210, y: 60), in: list)
            #expect(reactions.last["column 3"] == .isHereAndTakes && list.state.groupsOpenedByDrag[3] != nil)
            let tellingCount = list.state.tellingCount
            for step in 1...6 { try await holdAndWait(CGPoint(x: 210 + CGFloat(step), y: 60 + CGFloat(step)), in: list) }
            #expect(list.state.tellingCount == tellingCount)
        }

        /// The questions about the ends of groups are let go of while a list is evaluated: it must not come to depend on
        /// anything by that.
        @Test func theEndOfADragEvaluatesNoListForTheQuestionsAboutEnds() async throws {
            let reactions = Reactions(), rules = Rules(), lateGroups = LateGroups([])
            let list = makeList(reactions) { ($0.rules, $0.lateGroups) = (rules, lateGroups) }
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            #expect(rules.askedGroupIDs.contains(3), "the end of a group was asked about")
            func evaluations() -> [Int] { (0...4).map { list.state.groupRecords[$0]?.updateCount ?? 0 } }
            let atFirst = evaluations()
            // The lists alone are evaluated while those answers are kept.
            lateGroups.revision = 1
            try await list.runDelayedWork()
            let before = evaluations()
            #expect(zip(before, atFirst).allSatisfy { $0 > $1 }, "\(atFirst) \(before)")
            list.state.cancel()
            try await list.runDelayedWork()
            let after = evaluations()
            #expect(after == before)
        }

        @Test func withoutAReaderNothingIsToldOrAsked() async throws {
            let reactions = Reactions(), rules = Rules()
            let list = makeList(reactions) { ($0.readGroupIDs, $0.rules) = ([], rules) }
            defer { list.close() }
            for point in [Point.group0, Point.heading3, Point.group0] { try await holdAndWait(point, in: list) }
            #expect(Set(rules.askedGroupIDs) == [0, 3] && rules.askedGroupIDs.filter { $0 == 3 }.count == 1, "\(rules.askedGroupIDs)")
            #expect(list.state.tellingCount == 0)
        }

        // MARK: The end

        /// How a drag ends.
        enum End: CaseIterable { case drop, dropWithoutMove, cancel, dropOutside, heldItemDeleted }

        /// With the first picture after the end nothing of a reaction is seen, also one the app animates and that is on its
        /// way, in the group the item is in and in one it has just left.
        @Test(arguments: End.allCases, [false, true]) func everyWayADragEndsTakesTheReactionAwayInTheFirstPicture(end: End, hasJustLeft: Bool) async throws {
            var seen: [String] = []
            for animating in Animating.allCases {
                let reactions = Reactions(), list = makeList(reactions) { $0.animating = animating }
                defer { list.close() }
                // The very colors, so that a fade shows too.
                func shown() -> [NSColor?] {
                    let picture = list.renderedImage()
                    return [5, 65].map { picture.colorAt(x: $0, y: 300) }
                }
                let rest = shown()
                try await holdAndWait(Point.group0, in: list)
                try await Task.sleep(for: .milliseconds(150))
                if animating == .none { #expect(list.colors(inPixelColumn: 5)[300] == .green, "no reaction was seen") }
                if hasJustLeft {
                    try await holdAndWait(Point.empty1, in: list)
                    try await Task.sleep(for: .milliseconds(30))
                }
                switch end {
                case .drop: list.drop(hasJustLeft ? Point.empty1 : Point.group0)
                case .dropWithoutMove: list.drop(Point.refusing2)
                case .cancel: list.state.cancel()
                case .dropOutside: list.drop(Point.outside)
                case .heldItemDeleted: list.model.groups[0].items.removeFirst()
                }
                list.turn()
                for frame in 0..<8 {
                    let now = shown()
                    if now != rest { seen.append("\(animating), frame \(frame): \(now)") }
                    try await Task.sleep(for: .milliseconds(10))
                    list.turn()
                }
                #expect(list.state.heldItemID == nil && reactions.last.values.allSatisfy { !$0.isTargeted && !$0.acceptsHeldItem }, "\(animating): \(reactions.last)")
            }
            #expect(seen.isEmpty, "\(seen)")
        }

        /// The list the item came from is taken away, so the drag ends, while a reader in another one shows it.
        @Test func aListTakenAwayWhileHeldTakesTheReactionAwayInTheFirstPicture() async throws {
            var seen: [String] = []
            for animating in Animating.allCases {
                let reactions = Reactions(), list = makeList(reactions) { $0.animating = animating }
                defer { list.close() }
                // Below all rows, in every list, also once the other lists are wider.
                func shown() -> [NSColor?] {
                    let picture = list.renderedImage()
                    return [5, 40, 80, 160, 230].map { picture.colorAt(x: $0, y: 300) }
                }
                let rest = shown()
                try await holdAndWait(Point.empty1, in: list)
                try await Task.sleep(for: .milliseconds(150))
                if animating == .none { #expect(list.colors(inPixelColumn: 65)[300] == .green, "no reaction was seen") }
                list.model.groups.removeFirst()
                list.turn()
                for frame in 0..<8 {
                    let now = shown()
                    if now != rest { seen.append("\(animating), frame \(frame): \(now)") }
                    try await Task.sleep(for: .milliseconds(10))
                    list.turn()
                }
                #expect(list.state.heldItemID == nil, "\(animating)")
            }
            #expect(seen.isEmpty, "\(seen)")
        }

        @Test func aListInAReaderIsNotBuiltAnewAtTheEnd() async throws {
            let reactions = Reactions(), list = makeList(reactions) { $0.isAroundList = true }
            defer { list.close() }
            let record = try #require(list.state.rowRecords[2])
            for point in [Point.group0, Point.empty1, Point.group0] { try await holdAndWait(point, in: list) }
            #expect(reactions.wasTargeted("column 1"))
            list.drop(Point.empty1)
            try await list.runDelayedWork()
            #expect(list.state.rowRecords[2] === record && reactions.last["column 0"] == .nothing)
        }

        @Test func aDropBeforeTheTellingLandsAtTheLine() async throws {
            let reactions = Reactions(), list = makeList(reactions)
            defer { list.close() }
            try await holdAndWait(Point.group0, in: list)
            #expect(reactions.last["column 0"] == .isHereAndTakes)
            hold(Point.empty1, in: list)
            list.drop(Point.empty1)
            try await list.runDelayedWork()
            #expect(list.model.moves.first?.destination.groupID == 1 && !reactions.wasTargeted("column 1"), "\(reactions.evaluations)")
            #expect(reactions.last.values.allSatisfy { $0 == .nothing }, "\(reactions.last)")
        }

        // MARK: While the place changes under a pointer that stands still

        @Test func theValuesFollowAListThatScrolls() async throws {
            let reactions = Reactions()
            let list = HiddenWindowList(Self.tall()) { TallList(model: $0, state: $1, reactions: reactions, isPinned: false) }
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 40, y: 300))
            try await list.runDelayedWork()
            #expect(reactions.last["group 0"]?.isTargeted == true && reactions.last["group 1"]?.isTargeted == false)
            list.scroll(to: 400)
            list.waitUntilStill()
            try await list.runDelayedWork()
            #expect(reactions.last["group 0"]?.isTargeted == false && reactions.last["group 1"]?.isTargeted == true, "\(reactions.last)")
        }

        @Test func theValuesFollowARowThatGrows() async throws {
            let reactions = Reactions()
            let list = HiddenWindowList(Self.tall()) { TallList(model: $0, state: $1, reactions: reactions, isPinned: false) }
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 40, y: 390))
            try await list.runDelayedWork()
            // The heading of group 1 is at 356, its rows from 392.
            list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 40, y: 395))
            try await list.runDelayedWork()
            #expect(reactions.last["group 1"]?.isTargeted == true)
            list.model.groups[0].items[0].height = 80
            list.waitUntilStill()
            try await list.runDelayedWork()
            #expect(reactions.last["group 0"]?.isTargeted == true && reactions.last["group 1"]?.isTargeted == false, "\(reactions.last)")
        }

        @Test func theValuesAreRightWithAHeadingThatStaysInView() async throws {
            let reactions = Reactions()
            let list = HiddenWindowList(Self.tall()) { TallList(model: $0, state: $1, reactions: reactions, isPinned: true) }
            defer { list.close() }
            list.scroll(to: 120)
            list.waitUntilStill()
            // On the heading of group 0, which lies over its rows: the line is below it.
            list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 40, y: 18))
            try await list.runDelayedWork()
            #expect(reactions.last["group 0"]?.isTargeted == true && reactions.last["group 1"]?.isTargeted == false, "\(reactions.last)")
            #expect(reactions.last["heading 0"] == .nothing, "an open group takes nothing by its heading: \(reactions.last)")
        }

        /// Two groups, of 8 rows and of 20: the heading of the second one is at 356.
        private static func tall() -> ListModel {
            ListModel([ItemGroup(id: 0, items: (0..<8).map { Item(id: $0) }), ItemGroup(id: 1, items: (100..<120).map { Item(id: $0) })])
        }
    }
}

/// One list with its headings, and a reader for each group above it, in a bar of 0 height.
private struct TallList: View {
    let model: ListModel, state: DragState<Int, Int>, reactions: Reactions, isPinned: Bool

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: isPinned ? .sectionHeaders : []) {
                ForEach(model.groups) { group in
                    Section {
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    } header: {
                        LazyReorderHeading(of: group.id) { heading in
                            let _ = reactions.note("heading \(group.id)", Told(isTargeted: heading.isTargeted, acceptsHeldItem: heading.acceptsHeldItem))
                            Color.white.frame(height: 36)
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .overlay(alignment: .bottom) {
            HStack {
                ForEach(model.groups) { group in
                    LazyReorderGroupReader(of: group.id) { state in
                        let _ = reactions.note("group \(group.id)", Told(isTargeted: state.isTargeted, acceptsHeldItem: state.acceptsHeldItem))
                        Color.clear.frame(width: 1, height: 1)
                    }
                }
            }
            .allowsHitTesting(false)
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state
        ))
    }
}
