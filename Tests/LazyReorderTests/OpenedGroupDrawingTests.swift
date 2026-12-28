import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What each view was last evaluated with.
private final class LastEvaluated {
    var isTargeted: [String: Bool] = [:]
    var itemCount: [String: Int] = [:]
    var heldItemID: [String: Int?] = [:]
}

@Observable private final class AppState {
    /// The groups the app has open.
    var openGroups: Set<Int> = [0, 2]
    /// What the app keeps of the drag it is told of. Several views read it.
    var heldItemID: Int?
    var opensGroupAfter: Duration? = .milliseconds(30)
    var closesGroup = LazyReorderGroupClosing.whenDragEnds
    @ObservationIgnored var drawsOwnLine = false
    /// What the app keeps, with an animation, of a group that the drag has open.
    var isUnfolded = false
    /// Called from the `onChange` of the app's own line, of a row reader and of a heading.
    @ObservationIgnored var onLineChanged: () -> Void = {}
    @ObservationIgnored var onRowTargeted: (Bool) -> Void = { _ in }
    @ObservationIgnored var onGroupOpened: (Bool) -> Void = { _ in }
}

/// Three groups, of which the drag opens the second. Of everything that changes with a drag there is more than one reader,
/// and a view that comes and goes with it: only then can a value be lost.
private struct ListWithReaders: View {
    let model: ListModel, state: DragState<Int, Int>, app: AppState, seen: LastEvaluated

    var body: some View {
        let list = ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(0..<3) { group in
                    LazyReorderHeading(of: group) { heading in
                        let _ = seen.isTargeted["heading \(group)"] = heading.isTargeted
                        let _ = seen.itemCount["heading \(group)"] = model.groups[group].items.count
                        let _ = seen.heldItemID["heading \(group)"] = app.heldItemID
                        // Its height says too whether it knows that its group is open.
                        Color.blue.frame(height: heading.isOpenedByDrag ? 40 : 36)
                            .overlay { if model.groups[group].items.count == 3 { Color.white.frame(height: 4) } }
                            .overlay { if group == 1, app.isUnfolded { Color.white.frame(height: 4) } }
                            .onChange(of: heading.isOpenedByDrag) { app.onGroupOpened($1) }
                    }
                    .background { reader(group, "background") }
                    .overlay { reader(group, "overlay") }
                    GroupRows(model: model, group: group, app: app)
                }
            }
        }
        .scrollIndicators(.never)
        Group {
            if app.drawsOwnLine {
                list.modifier(ReorderContainerWithDropLine(state: state, dropLine: { line in Color.green.frame(height: 6).onChange(of: line.groupID) { app.onLineChanged() } }) { container(state: $0) })
            } else {
                list.modifier(container(state: state))
            }
        }
        .lazyReorderHeadingBehavior(opensGroupAfter: app.opensGroupAfter, closesGroup: app.closesGroup)
    }

    private func reader(_ group: Int, _ place: String) -> some View {
        LazyReorderGroupReader(of: group) { state in
            let _ = seen.isTargeted["\(place) \(group)"] = state.isTargeted
            let _ = seen.heldItemID["\(place) \(group)"] = app.heldItemID
            Color.clear
        }
    }

    private func container(state: DragState<Int, Int>) -> ReorderContainer<Item, Int, EmptyView> {
        ReorderContainer(
            groupIDs: [0, 1, 2], showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state,
            onDragChange: { model.noteDragChange($0) }, appDrawsLine: app.drawsOwnLine
        )
    }
}

private struct GroupRows: View {
    let model: ListModel, group: Int, app: AppState

    var body: some View {
        LazyReorderForEach(model.groups[group].items, in: group, isOpen: app.openGroups.contains(group)) { item in
            TestRow(item: item, model: model)
                .overlay { LazyReorderRowReader { row in
                        Color.clear.onChange(of: row.isNearestToPointer) { app.onRowTargeted($1) }
                        if row.dropLineEdge != nil { Color.green.frame(height: 4) }
                    } }
        }
    }
}

/// SwiftUI can lose a value that is written while an earlier change still waits to be taken in: the first of its readers is
/// evaluated before the value is there, and is not told again, see `DragState.applyWaitingChanges`. What is checked here is what the views were evaluated with
/// and where they stand, never only what the library holds.
///
/// A heading is 36 high, 40 while its group is open for the drag, and a row 40. So with group 1 closed its heading is at
/// 156, that of group 2 at 192, and the rows of that from 228 on.
@Suite(.serialized) struct OpenedGroupDrawingTests {
    private func makeList(_ app: AppState, _ seen: LastEvaluated) -> HiddenWindowList {
        let groups = (0..<3).map { group in ItemGroup(id: group, items: (0..<3).map { Item(id: group * 100 + $0) }) }
        let list = HiddenWindowList(ListModel(groups)) { ListWithReaders(model: $0, state: $1, app: app, seen: seen) }
        list.wait("the headings are there") { list.state.headings.headingFrames.count == 3 }
        return list
    }

    /// Item 0, at 36 to 76, is held at this height until the views are told.
    private func hold(at y: CGFloat, in list: HiddenWindowList) async throws {
        list.hold(from: CGPoint(x: 40, y: 56), at: CGPoint(x: 40, y: y))
        list.waitUntilStill(2)
        try await list.runDelayedWork()
    }

    private func headingTop(_ group: Int, in list: HiddenWindowList) -> CGFloat? {
        list.state.headings.records.values.first { $0.groupID == group }?.heading?.frame.minY
    }

    private func itemsInOrder(_ list: HiddenWindowList) -> [Int] {
        list.state.rowRecords.compactMap { id, record in record.row.map { (id, $0.frame.minY) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// What is drawn otherwise than the app and the library have it, now that no drag is on. `nil`: nothing.
    private func whatIsLeft(in list: HiddenWindowList, _ app: AppState, _ seen: LastEvaluated) -> String? {
        let model = list.model
        let shown = (0..<3).filter(app.openGroups.contains).flatMap { model.groups[$0].items.map(\.id) }
        var left: [String] = []
        if itemsInOrder(list) != shown { left.append("rows \(itemsInOrder(list)), not \(shown)") }
        var top: CGFloat = 0
        for group in 0..<3 {
            if headingTop(group, in: list) != top { left.append("heading \(group) at \(headingTop(group, in: list) ?? -1), not \(top)") }
            top += 36 + (app.openGroups.contains(group) ? CGFloat(model.groups[group].items.count) * 40 : 0)
        }
        left += seen.isTargeted.filter(\.value).map { "\($0.key) still targeted" }.sorted()
        left += seen.itemCount.filter { $0.value != model.groups[Int($0.key.suffix(1)) ?? 0].items.count }.map { "\($0.key) counts \($0.value)" }.sorted()
        left += seen.heldItemID.filter { $0.value != app.heldItemID }.map { "\($0.key) has \(String(describing: $0.value)) as held" }.sorted()
        return left.isEmpty ? nil : left.joined(separator: ", ")
    }

    private func finish(_ list: HiddenWindowList) async throws {
        list.turn()
        list.waitUntilStill()
        try await list.runDelayedWork()
    }

    enum End: CaseIterable { case cancel, dropOutside, dropInAnotherGroup }

    /// 34 times for each end, so about 100 in a row.
    @Test(arguments: End.allCases) func aGroupOpenedByTheDragIsDrawnClosedAfterIt(end: End) async throws {
        var wrong: [String] = []
        for _ in 0..<34 {
            let app = AppState(), seen = LastEvaluated(), list = makeList(app, seen)
            defer { list.close() }
            // Over a row first: what that has shown is built anew at the end.
            try await hold(at: 110, in: list)
            try await hold(at: 174, in: list)
            try await list.waitForDelayedWork("group 1 opens") { list.state.rowRecords[100]?.row != nil && headingTop(2, in: list) == 316 }
            // The lower half of the first row of group 2, which is at 352 to 392.
            if end == .dropInAnotherGroup {
                try await hold(at: 380, in: list)
                list.wait("the line is there") { list.state.line != nil }
            }
            switch end {
            case .cancel: list.state.cancel()
            case .dropOutside: list.drop(CGPoint(x: -50, y: 100))
            case .dropInAnotherGroup: list.drop(CGPoint(x: 40, y: 380))
            }
            try await finish(list)
            #expect(list.model.moves.count == (end == .dropInAnotherGroup ? 1 : 0))
            if let left = whatIsLeft(in: list, app, seen) { wrong.append(left) }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 34: \(wrong.first ?? "")")
    }

    /// The app ends the drag in what it is told, as when it opens a window: that is the turn in which the views were told.
    @Test func nothingStaysTargetedWhenTheAppEndsTheDragAsItIsTold() async throws {
        let app = AppState(), seen = LastEvaluated(), list = makeList(app, seen)
        defer { list.close() }
        app.opensGroupAfter = nil
        try await hold(at: 110, in: list)
        try await list.waitForDelayedWork("the views are told") { seen.isTargeted["overlay 0"] == true }
        list.model.onDragChange = { [weak list] drag in if drag.event == .targetChanged { list?.state.cancel() } }
        try await hold(at: 260, in: list)
        try await list.waitForDelayedWork("the app has ended it") { list.state.heldItemID == nil }
        try await finish(list)
        #expect(whatIsLeft(in: list, app, seen) == nil)
    }

    /// The pointer leaves the opened group for a row: the line of the app comes in the turn in which the group closes. And
    /// back on the heading that opens at once, the line goes in the turn in which it opens.
    @Test func aGroupOpensAndClosesInTheTurnInWhichTheLineOfTheAppChanges() async throws {
        let app = AppState(), seen = LastEvaluated()
        app.drawsOwnLine = true
        app.opensGroupAfter = .zero
        app.closesGroup = .whenPointerLeaves
        let list = makeList(app, seen)
        defer { list.close() }
        try await hold(at: 110, in: list)
        #expect(list.state.dropLineState != nil)
        try await hold(at: 174, in: list)
        #expect(list.state.headings.status(of: 1).isOpenedByDrag && list.state.rowRecords[100]?.row != nil && headingTop(2, in: list) == 316)
        try await hold(at: 110, in: list)
        #expect(!list.state.headings.status(of: 1).isOpenedByDrag && list.state.rowRecords[100]?.row == nil && headingTop(2, in: list) == 192)
        list.state.cancel()
    }

    /// The first thing a view of the app shows of the drag makes the app end it, before the app itself was told of it.
    @Test func theAppIsToldOfTheEndAfterTheBeginWhenItsOwnViewEndsTheDrag() async throws {
        let app = AppState(), seen = LastEvaluated(), list = makeList(app, seen)
        defer { list.close() }
        app.onRowTargeted = { [weak list] in if $0 { list?.state.cancel() } }
        try await hold(at: 110, in: list)
        try await list.waitForDelayedWork("the drag is over") { list.state.heldItemID == nil }
        try await finish(list)
        #expect(list.model.toldDrags.map(\.event) == [.began, .cancelled])
        #expect(whatIsLeft(in: list, app, seen) == nil)
    }

    /// The button goes up in the turn in which the line of the app went to another group, and what that line does then ends
    /// the drag, as by a window it opens: a drag that was let go is not cancelled, and the app is told of the drop.
    @Test(arguments: [false, true]) func aDropIsNotCancelledByAViewThatIsToldAsItEnds(opensGroup: Bool) async throws {
        let app = AppState(), seen = LastEvaluated()
        app.drawsOwnLine = true
        app.opensGroupAfter = opensGroup ? .milliseconds(30) : nil
        let list = makeList(app, seen)
        defer { list.close() }
        if opensGroup {
            try await hold(at: 174, in: list)
            try await list.waitForDelayedWork("group 1 opens") { list.state.rowRecords[100]?.row != nil }
        }
        try await hold(at: 110, in: list)
        try await list.waitForDelayedWork("the app is told") { !list.model.toldDrags.isEmpty }
        var cancelCount = 0
        app.onLineChanged = { [weak list] in
            cancelCount += 1
            list?.state.cancel()
        }
        let point = CGPoint(x: 40, y: opensGroup ? 380 : 260)
        list.hold(from: CGPoint(x: 40, y: 56), at: point)
        #expect(cancelCount == 0 && list.state.heldItemID == 0)
        list.drop(point)
        try await finish(list)
        #expect(cancelCount > 0 && list.state.heldItemID == nil)
        #expect(list.model.moves.count == 1 && list.model.toldBeginsAndEnds == [.began, .dropped], "\(list.model.toldDrags.map(\.event))")
        #expect(whatIsLeft(in: list, app, seen) == nil)
        // The next drag starts as any.
        app.onLineChanged = {}
        try await hold(at: 110, in: list)
        #expect(list.state.heldItemID != nil && list.state.line != nil)
        list.state.cancel()
    }

    /// The app follows the opened group with an animation of its own, which it takes back as the drag ends: right before
    /// its move.
    @Test func aMoveRightAfterAnAnimationOfTheAppReachesAllItsViews() async throws {
        var wrong: [String] = []
        for _ in 0..<8 {
            let app = AppState(), seen = LastEvaluated(), list = makeList(app, seen)
            defer { list.close() }
            app.onGroupOpened = { [weak app] isOpened in withAnimation { app?.isUnfolded = isOpened } }
            try await hold(at: 110, in: list)
            try await hold(at: 174, in: list)
            try await list.waitForDelayedWork("group 1 opens") { app.isUnfolded && list.state.rowRecords[100]?.row != nil }
            try await hold(at: 380, in: list)
            list.drop(CGPoint(x: 40, y: 380))
            try await finish(list)
            #expect(list.model.moves.count == 1 && !app.isUnfolded)
            if let left = whatIsLeft(in: list, app, seen) { wrong.append(left) }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 8: \(wrong)")
    }

    struct Animated: Sendable, CustomTestStringConvertible {
        let opensGroup, animatesWhatItKeeps: Bool
        var testDescription: String { "\(opensGroup ? "a group is opened" : "no group is opened"), \(animatesWhatItKeeps ? "all is animated" : "only the move is")" }
    }

    /// The app animates its move, and also what it keeps of the drag, or writes that with no animation.
    @Test(arguments: [false, true].flatMap { opens in [false, true].map { Animated(opensGroup: opens, animatesWhatItKeeps: $0) } })
    func whatTheAppWritesInAnAnimationReachesAllItsViews(_ animated: Animated) async throws {
        var wrong: [String] = []
        for _ in 0..<12 {
            let app = AppState(), seen = LastEvaluated(), list = makeList(app, seen)
            defer { list.close() }
            app.opensGroupAfter = animated.opensGroup ? .milliseconds(30) : nil
            list.model.onMove = { model, move in withAnimation { _ = move.apply(to: &model.groups, items: \.items) } }
            list.model.onDragChange = { [weak app] drag in
                let held = drag.event.isEnd ? nil : drag.itemID
                if animated.animatesWhatItKeeps { withAnimation { app?.heldItemID = held } } else { app?.heldItemID = held }
            }
            try await hold(at: 110, in: list)
            try await list.waitForDelayedWork("the app is told") { app.heldItemID == 0 }
            let late = seen.heldItemID.filter { $0.value != 0 }.map(\.key).sorted()
            if !late.isEmpty { wrong.append("not told what is held: \(late)") }
            if animated.opensGroup {
                try await hold(at: 174, in: list)
                try await list.waitForDelayedWork("group 1 opens") { list.state.rowRecords[100]?.row != nil }
            }
            let y: CGFloat = animated.opensGroup ? 380 : 260
            try await hold(at: y, in: list)
            list.drop(CGPoint(x: 40, y: y))
            try await finish(list)
            #expect(list.model.moves.count == 1)
            if let left = whatIsLeft(in: list, app, seen) { wrong.append(left) }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of up to 24: \(wrong)")
    }

    /// The app animates all it does as the drag ends, and in its move it opens the group for good, or does not: from the
    /// release on every frame is the last one.
    @Test(arguments: [false, true]) func noFrameOfTheEndIsAnimated(opensGroupInItsMove: Bool) async throws {
        let app = AppState(), seen = LastEvaluated(), list = makeList(app, seen)
        defer { list.close() }
        var frames: [[Int: CGFloat]] = []
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, _ in
            MainActor.assumeIsolated {
                var tops: [Int: CGFloat] = [:]
                for (id, record) in list.state.rowRecords { if let row = record.row { tops[id] = row.frame.minY } }
                for group in 0..<3 { tops[-1 - group] = headingTop(group, in: list) }
                frames.append(tops)
            }
        }
        func watch(_ time: Duration) async throws {
            let end = ContinuousClock.now + time
            while ContinuousClock.now < end {
                try await Task.sleep(for: .milliseconds(8))
                list.turn()
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        defer { CFRunLoopObserverInvalidate(observer) }
        // That an animation would be seen: the app opens the group and closes it, with no drag.
        for isOpen in [true, false] {
            frames = []
            withAnimation(.linear(duration: 0.2)) { if isOpen { app.openGroups.insert(1) } else { app.openGroups.remove(1) } }
            try await watch(.milliseconds(350))
            #expect(Set(frames.compactMap { $0[-3] }).count > 2, "the heading below goes there in steps")
        }
        list.model.onMove = { model, move in
            withAnimation(.linear(duration: 0.2)) {
                _ = move.apply(to: &model.groups, items: \.items)
                if opensGroupInItsMove { app.openGroups.insert(1) }
            }
        }
        list.model.onDragChange = { [weak app] drag in withAnimation(.linear(duration: 0.2)) { app?.heldItemID = drag.event.isEnd ? nil : drag.itemID } }
        try await hold(at: 110, in: list)
        try await hold(at: 174, in: list)
        try await list.waitForDelayedWork("group 1 opens") { list.state.rowRecords[100]?.row != nil && headingTop(2, in: list) == 316 }
        // Into group 1 where that stays open, else into the group below it.
        let y: CGFloat = opensGroupInItsMove ? 225 : 380
        try await hold(at: y, in: list)
        let row = list.state.rowRecords[100]
        frames = []
        list.drop(CGPoint(x: 40, y: y))
        try await watch(.milliseconds(350))
        let last = try #require(frames.last)
        #expect(frames.count > 10 && frames.allSatisfy { $0 == last }, "\(frames.filter { $0 != last }.count) of \(frames.count) frames differ, the first: \(frames.first ?? [:]), the last: \(last)")
        #expect((list.state.rowRecords[100] === row) == opensGroupInItsMove, "the rows of a group that stays open are the same ones")
        // With it open the list goes on below the window.
        if !opensGroupInItsMove { #expect(whatIsLeft(in: list, app, seen) == nil) }
    }
}

extension LazyReorderDragEvent {
    fileprivate var isEnd: Bool { self == .dropped || self == .droppedWithoutMove || self == .cancelled }
}
