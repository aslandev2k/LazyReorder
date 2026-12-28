import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private typealias Drag = LazyReorderDrag<Int, Int>

/// What the app sets and keeps, beside the list.
@Observable private final class AppSettings {
    var isEnabled = true
    var isDisabled = false
    /// What the app keeps of the drag, for a view of its own.
    var lastDrag: Drag?
    /// Locked with no word to the list: it sees it when it asks.
    @ObservationIgnored var quietlyLockedItemIDs: Set<Int> = []
    @ObservationIgnored var hasList = true
}

/// Laid out as `TestList`, with what an app can set around it.
private struct AppList: View {
    let model: ListModel, state: DragState<Int, Int>, settings: AppSettings

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(group.items, in: group.id, canDrag: { !$0.isLocked && !settings.quietlyLockedItemIDs.contains($0.id) }) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), isEnabled: settings.isEnabled, showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) },
            preview: nil, state: state, onDragChange: { settings.lastDrag = $0; model.noteDragChange($0) }
        ))
        .disabled(settings.isDisabled)
        .background { LastDragText(settings: settings) }
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

/// The only one that reads what the app keeps of the drag.
private struct LastDragText: View {
    let settings: AppSettings

    var body: some View { Text(settings.lastDrag.map { "\($0.itemID)" } ?? "") }
}

/// Two lists side by side, 150 wide each. In the first one, under headings of 36: group 0 with three rows from 36, the
/// empty group 1 from 192, and group 2, which refuses every item, from 260. In the second one: group 3 with two rows
/// from 36, and the closed groups 4 and 5, with their headings at 116 and 152. The heading of group 5 takes no drop.
private struct Board: View {
    let model: ListModel, state: DragState<Int, Int>

    static func model() -> ListModel {
        ListModel([[0, 1, 2], [], [200], [300, 301], [400], [500]].enumerated().map { ItemGroup(id: $0, items: $1.map { Item(id: $0) }) })
    }

    var body: some View {
        HStack(spacing: 0) {
            list(Array(model.groups.prefix(3)))
            list(Array(model.groups.dropFirst(3)))
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state,
            onDragChange: { model.noteDragChange($0) }
        ))
    }

    private func list(_ groups: [ItemGroup]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(groups) { group in
                    LazyReorderHeading(of: group.id) { Color.blue.frame(height: 36) }
                        .lazyReorderHeadingBehavior(opensGroupAfter: nil, acceptsDrop: group.id != 5)
                    LazyReorderForEach(group.items, in: group.id, isOpen: group.id >= 4 ? false : nil, acceptsDrop: group.id == 2 ? { _ in false } : nil) {
                        TestRow(item: $0, model: model)
                    }
                }
            }
        }
        .scrollIndicators(.never)
    }
}

/// A bar above the list says that an item is held: in the view that holds the list, which costs most.
private struct BarList: View {
    let model: ListModel, state: DragState<Int, Int>
    @State private var isDragging = false

    var body: some View {
        VStack(spacing: 0) {
            (isDragging ? Color(red: 0, green: 1, blue: 0) : Color.white).frame(height: 20)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.groups) { group in
                        Color.white.frame(height: 36)
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    }
                }
            }
            .scrollIndicators(.never)
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state,
                onDragChange: { isDragging = $0.isInProgress; model.noteDragChange($0) }
            ))
        }
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

/// The only owner of the state is the container that is shown first.
private final class StateHandOut {
    private var state: DragState<Int, Int>? = DragState()
    weak var handedOut: DragState<Int, Int>?

    init() { handedOut = state }

    func take() -> DragState<Int, Int> {
        defer { state = nil }
        return state ?? DragState()
    }
}

@Observable private final class Shown {
    var isShown = true
    var identity = 0
}

private struct RemovableList: View {
    let model: ListModel, shown: Shown, handOut: StateHandOut

    var body: some View {
        if shown.isShown {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.groups) { group in
                        Color.white.frame(height: 36)
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0) }, preview: nil, state: handOut.take(),
                onDragChange: { model.noteDragChange($0) }
            ))
            .id(shown.identity)
        } else {
            Color.white
        }
    }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    @Suite(.serialized) struct DragChangeTests {
        // MARK: What there is to tell, from plain values

        private static func place(_ index: Int) -> LazyReorderPlace<Int, Int> {
            LazyReorderPlace(groupID: 0, insertionOffset: index, ownIndex: index, itemCount: 3, itemIDAt: { $0 })
        }

        private static func told(after lastTold: Drag?, over groupID: Int?, isTaken: Bool) -> Drag? {
            Drag.dragToTell(after: lastTold, itemID: 1, source: place(1), targeted: TargetedGroup(groupID: groupID, acceptsHeldItem: isTaken))
        }

        @Test func onlyAnotherGroupOrAnswerIsToldAfterTheBegin() throws {
            let begin = try #require(Self.told(after: nil, over: 0, isTaken: true))
            #expect(begin.event == .began && begin.targetedGroupID == 0 && begin.targetedGroupIDBeforeChange == nil && begin.targetAcceptsHeldItem)
            #expect(Self.told(after: begin, over: 0, isTaken: true) == nil)
            let refused = try #require(Self.told(after: begin, over: 0, isTaken: false))
            #expect(refused.event == .targetChanged && refused.targetedGroupID == 0 && refused.targetedGroupIDBeforeChange == 0 && !refused.targetAcceptsHeldItem)
            let none = try #require(Self.told(after: refused, over: nil, isTaken: false))
            #expect(none.event == .targetChanged && none.targetedGroupID == nil && none.targetedGroupIDBeforeChange == 0 && none.isInProgress)
        }

        @Test func theEndIsOverNoGroup() throws {
            let begin = try #require(Self.told(after: nil, over: 2, isTaken: true))
            for event in [LazyReorderDragEvent.dropped, .droppedWithoutMove, .cancelled] {
                let end = begin.ended(event, source: Self.place(1), completedMove: nil)
                #expect(end.event == event && !end.isInProgress && end.targetedGroupID == nil && end.targetedGroupIDBeforeChange == 2 && !end.targetAcceptsHeldItem)
            }
        }

        // MARK: In a list

        private func boardList() -> HiddenWindowList {
            let list = HiddenWindowList(Board.model()) { Board(model: $0, state: $1) }
            list.wait("the headings are there") { list.state.headings.headingFrames.count == 6 }
            return list
        }

        /// Item 1 of group 0, at 76 to 116 of the board, is held at this point.
        private func hold(_ point: CGPoint, in list: HiddenWindowList) { list.hold(from: CGPoint(x: 40, y: 96), at: point) }

        private func waitUntilTold(_ count: Int, in list: HiddenWindowList) async throws {
            try await list.waitForDelayedWork("told \(count) times") { list.model.toldDrags.count >= count }
            try #require(list.model.toldDrags.count == count)
        }

        @Test func beginTargetAndEndAreToldInOrder() async throws {
            let list = boardList()
            defer { list.close() }
            var movesWhenTold: [Int] = []
            list.model.onDragChange = { [model = list.model] _ in movesWhenTold.append(model.moves.count) }
            hold(CGPoint(x: 40, y: 100), in: list)
            try await waitUntilTold(1, in: list)
            let begin = list.model.toldDrags[0]
            #expect(begin.event == .began && begin.itemID == 1 && begin.isInProgress && begin.completedMove == nil)
            #expect(begin.source.groupID == 0 && begin.source.indexInGroup == 1 && begin.source.previousItemID == 0 && begin.source.nextItemID == 2)
            #expect(begin.targetedGroupID == 0 && begin.targetedGroupIDBeforeChange == nil && begin.targetAcceptsHeldItem)
            hold(CGPoint(x: 200, y: 50), in: list)
            try await waitUntilTold(2, in: list)
            let change = list.model.toldDrags[1]
            #expect(change.event == .targetChanged && change.targetedGroupID == 3 && change.targetedGroupIDBeforeChange == 0 && change.source == begin.source)
            list.drop(CGPoint(x: 200, y: 50))
            // With the move, in the same turn.
            #expect(list.model.toldDrags.count == 3)
            let end = try #require(list.model.toldDrags.last)
            #expect(end.event == .dropped && !end.isInProgress && end.completedMove == list.model.moves.first && end.completedMove?.destination.groupID == 3)
            #expect(end.targetedGroupID == nil && end.targetedGroupIDBeforeChange == 3 && !end.targetAcceptsHeldItem && end.source == begin.source)
            #expect(movesWhenTold == [0, 0, 1], "the end after the move")
        }

        /// An empty or closed group, one in the other list, one that refuses, and none.
        @Test func theGroupUnderThePointerIsToldWhereverItIs() async throws {
            let list = boardList()
            defer { list.close() }
            let places: [(point: CGPoint, groupID: Int?, isTaken: Bool)] = [
                (CGPoint(x: 40, y: 100), 0, true), (CGPoint(x: 40, y: 208), 1, true), (CGPoint(x: 40, y: 280), 2, false), (CGPoint(x: 200, y: 50), 3, true),
                (CGPoint(x: 200, y: 134), 4, true), (CGPoint(x: 200, y: 170), 5, false), (CGPoint(x: -50, y: 100), nil, false),
            ]
            for (number, place) in places.enumerated() {
                hold(place.point, in: list)
                try await waitUntilTold(number + 1, in: list)
                let drag = try #require(list.model.toldDrags.last)
                #expect(drag.targetedGroupID == place.groupID && drag.targetAcceptsHeldItem == place.isTaken, "at \(place.point): \(drag)")
                #expect(drag.targetedGroupIDBeforeChange == (number > 0 ? places[number - 1].groupID : nil))
            }
            list.state.cancel()
        }

        @Test func aPointerMoveWithinAGroupTellsNothing() async throws {
            let list = boardList()
            defer { list.close() }
            hold(CGPoint(x: 40, y: 100), in: list)
            try await waitUntilTold(1, in: list)
            for y in [50, 70, 110, 140, 150] as [CGFloat] {
                hold(CGPoint(x: 40, y: y), in: list)
                try await list.runDelayedWork()
            }
            #expect(list.model.toldDrags.count == 1)
            hold(CGPoint(x: 40, y: 208), in: list)
            try await waitUntilTold(2, in: list)
            list.state.cancel()
        }

        /// At most once a frame, and then only the newest: nothing when that is what was told last.
        @Test func groupsCrossedInOneFrameTellOnlyTheLast() async throws {
            let list = boardList()
            defer { list.close() }
            hold(CGPoint(x: 40, y: 100), in: list)
            try await waitUntilTold(1, in: list)
            for point in [CGPoint(x: 40, y: 208), CGPoint(x: 40, y: 280), CGPoint(x: 200, y: 50)] { hold(point, in: list) }
            try await waitUntilTold(2, in: list)
            #expect(list.model.toldDrags[1].targetedGroupID == 3 && list.model.toldDrags[1].targetedGroupIDBeforeChange == 0)
            for point in [CGPoint(x: 40, y: 208), CGPoint(x: 200, y: 50)] { hold(point, in: list) }
            try await list.runDelayedWork()
            #expect(list.model.toldDrags.count == 2)
            list.state.cancel()
        }

        /// A refusing group and a heading that takes no drop.
        @Test(arguments: [CGPoint(x: 40, y: 280), CGPoint(x: 200, y: 170)])
        func aDropWhereTheItemIsNotTakenIsToldAsNoMove(point: CGPoint) async throws {
            let list = boardList()
            defer { list.close() }
            hold(point, in: list)
            try await waitUntilTold(1, in: list)
            list.drop(point)
            #expect(list.model.toldBeginsAndEnds == [.began, .droppedWithoutMove] && list.model.moves.isEmpty)
        }

        /// Shorter than the frame after which the begin is told.
        /// - Parameter isLineShown: whether the pointer moved twice, so that the row was dimmed.
        @Test(arguments: [true, false], [true, false]) func aQuickDropTellsBothAroundTheMove(isLineShown: Bool, isMoved: Bool) throws {
            let list = boardList()
            defer { list.close() }
            var movesWhenTold: [Int] = []
            list.model.onDragChange = { [model = list.model] _ in movesWhenTold.append(model.moves.count) }
            let end = isMoved ? CGPoint(x: 200, y: 50) : CGPoint(x: 40, y: 100)
            for _ in 0..<(isLineShown ? 2 : 1) { list.state.drag(from: CGPoint(x: 40, y: 96), to: end, takesPicture: true) }
            #expect(list.model.toldDrags.isEmpty)
            list.drop(end)
            #expect(list.model.toldDrags.map(\.event) == [.began, isMoved ? .dropped : .droppedWithoutMove])
            #expect(movesWhenTold == [0, isMoved ? 1 : 0])
            #expect(list.model.toldDrags.first?.targetedGroupID == (isMoved ? 3 : 0) && list.model.toldDrags.first?.source.indexInGroup == 1)
        }

        @Test func aDragWhoseItemIsGoneBeforeItWasToldTellsNothing() async throws {
            let list = boardList()
            defer { list.close() }
            hold(CGPoint(x: 40, y: 140), in: list)
            list.model.groups[0].items.removeAll { $0.id == 1 }
            list.turn()
            list.drop(CGPoint(x: 40, y: 140))
            try await list.runDelayedWork()
            #expect(list.model.toldDrags.isEmpty && list.model.moves.isEmpty && list.state.heldItemID == nil)
        }

        @Test func theSourceFollowsTheData() async throws {
            let list = boardList()
            defer { list.close() }
            hold(CGPoint(x: 40, y: 100), in: list)
            try await waitUntilTold(1, in: list)
            list.model.groups[0].items.insert(Item(id: 9), at: 0)
            list.waitUntilStill()
            // The empty group, further down now.
            hold(CGPoint(x: 40, y: 248), in: list)
            try await waitUntilTold(2, in: list)
            let source = list.model.toldDrags[1].source
            #expect(list.model.toldDrags[1].targetedGroupID == 1 && source.indexInGroup == 2 && source.previousItemID == 0 && source.nextItemID == 2)
            list.state.cancel()
            #expect(list.model.toldDrags.last?.source == source)
        }

        // MARK: Every way a drag ends

        private static func appList(_ model: ListModel, _ settings: AppSettings) async throws -> MouseDrivenCancelList {
            try await MouseDrivenCancelList(model) { AppList(model: model, state: $0, settings: settings) }
        }

        enum End: CaseIterable {
            case drop, refusedMove, ownPlace, outside, esc, escRightBeforeRelease, windowLosesKeyboard, appLosesKeyboard, windowCloses, listTakenOut
            case draggingTurnedOff, disabled, itemDeleted, itemLocked, itemLockedSeenAtRelease, groupDeleted

            var event: LazyReorderDragEvent {
                switch self {
                case .drop, .refusedMove: .dropped
                case .ownPlace: .droppedWithoutMove
                default: .cancelled
                }
            }
        }

        @Test(arguments: End.allCases) func everyWayADragEndsIsToldOnce(end: End) async throws {
            let model = ListModel.twentyGroupsOf500(), settings = AppSettings()
            if end == .refusedMove { model.onMove = { _, _ in } }
            let list = try await Self.appList(model, settings)
            defer { list.close() }
            try await list.hold()
            #expect(model.toldBeginsAndEnds == [.began])
            switch end {
            case .drop, .refusedMove: try await list.mouse(.leftMouseUp, 81)
            case .ownPlace:
                try await list.mouse(.leftMouseDragged, 250)
                try await list.mouse(.leftMouseUp, 250)
            case .outside:
                try await list.mouse(.leftMouseDragged, 120, x: -40)
                try await list.mouse(.leftMouseUp, 120, x: -40)
            case .esc: try list.press(MouseDrivenCancelList.escapeKeyCode)
            case .escRightBeforeRelease:
                let watch = try #require(list.state.overlay?.cancelWatch)
                watch.hasKeyboard = { _ in true }
                watch.isEscapeDown = { true }
                try await list.mouse(.leftMouseUp, 81)
            case .windowLosesKeyboard: NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: list.window)
            case .appLosesKeyboard: NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApplication.shared)
            case .windowCloses: list.window.close()
            case .listTakenOut:
                list.window.contentView = nil
                try await list.wait("let go") { list.state.heldItemID == nil }
                list.window.contentView = list.view
            case .draggingTurnedOff: settings.isEnabled = false
            case .disabled: settings.isDisabled = true
            case .itemDeleted: model.groups[0].items.removeAll { $0.id == 5 }
            case .itemLocked: model.groups[0].items[5].isLocked = true
            case .itemLockedSeenAtRelease:
                settings.quietlyLockedItemIDs = [5]
                try await list.mouse(.leftMouseUp, 81)
            case .groupDeleted: model.groups.removeFirst()
            }
            try await list.wait("the end is told") { model.toldDrags.last?.isInProgress == false }
            // Whatever is still to come of the press: its release, also when nothing is held any more.
            try await list.mouse(.leftMouseUp, 81)
            #expect(model.toldBeginsAndEnds == [.began, end.event], "\(model.toldDrags.map(\.event))")
            let last = try #require(model.toldDrags.last), first = try #require(model.toldDrags.first)
            #expect(last.itemID == 5 && last.source.groupID == 0 && last.source.indexInGroup == 5 && first.source == last.source)
            #expect(last.targetedGroupID == nil && (last.completedMove != nil) == (end.event == .dropped))
            #expect(last.completedMove == model.moves.first && model.moves.count == (end.event == .dropped ? 1 : 0))
        }

        /// The container and SwiftUI's gesture with it may be gone for good. The drag is told to the state here, so the
        /// gesture, which would let go too, hears nothing of it.
        @Test(arguments: [true, false]) func aContainerThatIsGoneTellsTheEnd(isRemoved: Bool) async throws {
            let model = ListModel.twentyGroupsOf500(), shown = Shown(), handOut = StateHandOut()
            let list = HiddenWindowList(model) { model, _ in RemovableList(model: model, shown: shown, handOut: handOut) }
            defer { list.close() }
            list.wait("the list has its window") { handOut.handedOut?.rowRecords[5]?.row != nil && handOut.handedOut?.overlay?.window != nil }
            for _ in 0..<2 { handOut.handedOut?.drag(from: CGPoint(x: 40, y: 250), to: CGPoint(x: 40, y: 100), takesPicture: true) }
            try await list.waitForDelayedWork("the begin is told") { model.toldBeginsAndEnds == [.began] }
            // Gone, or another one in its place.
            if isRemoved { shown.isShown = false } else { shown.identity = 1 }
            try await list.waitForDelayedWork("the end is told") { model.toldDrags.last?.isInProgress == false }
            #expect(model.toldBeginsAndEnds == [.began, .cancelled] && model.moves.isEmpty)
        }

        @Test func aClickTellsNothing() async throws {
            let list = try await MouseDrivenCancelList()
            defer { list.close() }
            try await list.mouse(.leftMouseDown, 250)
            try await list.mouse(.leftMouseUp, 250)
            // A shaky one.
            try await list.mouse(.leftMouseDown, 250)
            try await list.mouse(.leftMouseDragged, 248)
            try await list.mouse(.leftMouseUp, 248)
            #expect(list.model.toldDrags.isEmpty)
            try await list.hold()
            #expect(list.model.toldBeginsAndEnds == [.began], "it does listen")
            try await list.mouse(.leftMouseUp, 81)
        }

        // MARK: What the app does as it is told

        enum FromInside: CaseIterable { case opensAWindow, deletesTheItem, turnsDraggingOff }

        @Test(arguments: FromInside.allCases) func anAppThatEndsTheDragFromInsideIsToldOnce(act: FromInside) async throws {
            let model = ListModel.twentyGroupsOf500(), settings = AppSettings()
            let list = try await Self.appList(model, settings)
            defer { list.close() }
            model.onDragChange = { [window = list.window] drag in
                guard drag.event == .began else { return }
                switch act {
                // What a window that opens does to this one.
                case .opensAWindow: NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
                case .deletesTheItem: model.groups[0].items.removeAll { $0.id == 5 }
                case .turnsDraggingOff: settings.isEnabled = false
                }
            }
            try await list.mouse(.leftMouseDown, 250)
            for y in [240, 120, 81] as [CGFloat] { try await list.mouse(.leftMouseDragged, y) }
            try await list.wait("let go") { list.state.heldItemID == nil }
            try await list.mouse(.leftMouseUp, 81)
            #expect(model.toldDrags.map(\.event) == [.began, .cancelled] && model.moves.isEmpty && list.isDragCleared)
        }

        @Test func whatTheAppChangesAsItHearsTheEndEndsNothingAgain() async throws {
            let model = ListModel.twentyGroupsOf500(), settings = AppSettings()
            let list = try await Self.appList(model, settings)
            defer { list.close() }
            model.onDragChange = { [window = list.window] drag in
                guard !drag.isInProgress else { return }
                settings.isEnabled = false
                model.groups[0].items.removeAll { $0.id == 5 }
                NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
            }
            try await list.hold()
            try await list.mouse(.leftMouseUp, 81)
            #expect(model.toldBeginsAndEnds == [.began, .dropped] && model.moves.count == 1)
        }

        // MARK: What it costs

        /// What the app keeps of the drag is read by a view of its own: no row is built again for it.
        @Test func aListenerEvaluatesNoRow() async throws {
            let settings = AppSettings()
            let list = HiddenWindowList(.twentyGroupsOf500()) { AppList(model: $0, state: $1, settings: settings) }
            defer { list.close() }
            list.model.rowEvaluationCount = 0
            list.state.rowEvaluationCount = 0
            list.hold(from: CGPoint(x: 40, y: 250), at: CGPoint(x: 40, y: 250))
            try await list.waitForDelayedWork("the begin is told") { list.model.toldDrags.count == 1 }
            list.hold(from: CGPoint(x: 40, y: 250), at: CGPoint(x: -40, y: 100))
            try await list.waitForDelayedWork("over no group") { list.model.toldDrags.count == 2 }
            list.state.cancel()
            list.waitUntilStill()
            #expect(list.model.toldDrags.map(\.event) == [.began, .targetChanged, .cancelled] && settings.lastDrag?.event == .cancelled)
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 2, "the held row's wrapper, to dim it and back")
        }

        enum PictureEnd: CaseIterable { case drop, ownPlace, cancel }

        /// What the app shows of the drag is off in the same picture in which the item is in its place.
        @Test(arguments: PictureEnd.allCases) func theFirstPictureAfterTheEndHasTheAppsState(end: PictureEnd) async throws {
            let list = HiddenWindowList(.twentyGroupsOf500()) { BarList(model: $0, state: $1) }
            defer { list.close() }
            // Points are measured in the list, under the bar of 20: item 5 is at 236 to 276 there, and item 1 at 76 to 116.
            let start = CGPoint(x: 40, y: 250), point = end == .ownPlace ? CGPoint(x: 40, y: 252) : CGPoint(x: 40, y: 90)
            list.hold(from: start, at: point)
            try await list.waitForDelayedWork("the bar is on") { list.colors(inPixelColumn: 10)[10] == .green }
            if end == .cancel { list.state.cancel() } else { list.drop(point) }
            list.turn()
            // In the picture, with the bar.
            let top = end == .drop ? 96 : 256
            #expect(list.colors(inPixelColumn: 10)[10] == .other, "the bar")
            #expect(list.pixelRows(of: .red) == top...top + 39 && list.pixelRows(of: .green) == nil)
        }
    }
}
