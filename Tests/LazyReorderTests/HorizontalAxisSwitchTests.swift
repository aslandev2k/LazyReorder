import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private let green = Color(red: 0, green: 1, blue: 0), red = Color(red: 1, green: 0, blue: 0)

/// The ways an app writes the code of a list that runs downward in a narrow window and across in a wide one.
private enum LayoutCode: CaseIterable {
    /// One scroll view and one stack, which is no lazy one, that change their axis. The rows are kept.
    case anyLayout
    /// A lazy list in each branch of an `if`, and the container says the axis.
    case branches
    /// The same, with the axis on the list of the branch that runs across.
    case branchesWithOwnAxis
    /// A container in each branch, each with a drag of its own.
    case containerInEachBranch
}

private nonisolated let itemCount = 4

/// What the app can change, and the drags of its containers: one, but for a container in each branch.
@Observable private final class SwitchingLayout {
    var isWide = false
    /// How many changes of the axis are over, with their animations.
    @ObservationIgnored var endedChanges = 0
    @ObservationIgnored var states = [DragState<Int, Int>()]
    /// For a container that is built now.
    @ObservationIgnored var newState: DragState<Int, Int> { states[states.count - 1] }
}

/// A row 40 high and as wide as the list, or a card 60 wide and 100 high. Item 1 is red.
private struct SwitchCell: View {
    let item: Item
    let switching: SwitchingLayout

    var body: some View {
        (item.id == 1 ? red : Color.white)
            .frame(width: switching.isWide ? 60 : nil, height: switching.isWide ? 100 : 40)
    }
}

private struct SwitchPage: View {
    let layoutCode: LayoutCode
    let model: ListModel
    let switching: SwitchingLayout

    var body: some View {
        page.tint(green)
    }

    @ViewBuilder private var page: some View {
        switch layoutCode {
        case .anyLayout:
            let layout = switching.isWide ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 0))
            atTheTop(ScrollView(switching.isWide ? .horizontal : .vertical) { layout { items } }.scrollIndicators(.never), isWide: switching.isWide)
                .modifier(container(switching.newState, listAxis: switching.isWide ? .horizontal : .vertical))
        case .branches:
            atTheTop(Group { if switching.isWide { across } else { downward } }, isWide: switching.isWide)
                .modifier(container(switching.newState, listAxis: switching.isWide ? .horizontal : .vertical))
        case .branchesWithOwnAxis:
            atTheTop(Group { if switching.isWide { across.lazyReorderListAxis(.horizontal) } else { downward } }, isWide: switching.isWide)
                .modifier(container(switching.newState, listAxis: .vertical))
        case .containerInEachBranch:
            if switching.isWide {
                atTheTop(across, isWide: true).modifier(container(switching.newState, listAxis: .horizontal))
            } else {
                atTheTop(downward, isWide: false).modifier(container(switching.newState, listAxis: .vertical))
            }
        }
    }

    private var items: some View {
        LazyReorderForEach(model.groups[0].items, in: 0) { SwitchCell(item: $0, switching: switching) }
    }

    private var across: some View {
        ScrollView(.horizontal) { LazyHStack(spacing: 8) { items } }.scrollIndicators(.never)
    }

    private var downward: some View {
        ScrollView { LazyVStack(spacing: 0) { items } }.scrollIndicators(.never)
    }

    /// Cards 100 high at the top of the window; rows fill it.
    private func atTheTop(_ list: some View, isWide: Bool) -> some View {
        list.frame(height: isWide ? 100 : 400).frame(maxHeight: .infinity, alignment: .top)
    }

    private func container(_ state: DragState<Int, Int>, listAxis: Axis) -> ReorderContainer<Item, Int, EmptyView> {
        ReorderContainer(
            groupIDs: [0], listAxis: listAxis, showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil,
            state: state, onDragChange: { model.noteDragChange($0) }
        )
    }
}

/// The page in a window of 300 by 400 that lies beside every screen, with mouse events.
private struct MouseDrivenSwitch {
    let layoutCode: LayoutCode
    let model = ListModel([ItemGroup(id: 0, items: (0..<itemCount).map { Item(id: $0) })])
    let switching = SwitchingLayout()
    private let window: EventWindow, host: NSHostingView<SwitchPage>

    init(_ layoutCode: LayoutCode) async throws {
        self.layoutCode = layoutCode
        host = NSHostingView(rootView: SwitchPage(layoutCode: layoutCode, model: model, switching: switching))
        host.sizingOptions = []
        window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        try await waitUntilStill()
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    /// Of the container that is there: one that has gone has no window any more.
    var state: DragState<Int, Int> { switching.states.last { $0.overlay?.window != nil } ?? switching.states[0] }
    var order: [Int] { model.groups[0].items.map(\.id) }

    private struct SwitchSnapshot: Equatable { let drags: [DragSnapshot], moves: Int, told: Int }

    private func snapshot() -> SwitchSnapshot {
        SwitchSnapshot(drags: switching.states.map { DragSnapshot($0) }, moves: model.moves.count, told: model.toldDrags.count)
    }

    func waitUntilStill() async throws {
        try await sleepUntil(
            "the rows are there", stillTurns: 5, snapshot: snapshot,
            condition: { state.overlay?.window != nil && state.rowRecords.count == itemCount && state.rowRecords.values.allSatisfy { $0.row != nil } }, turn: host.layoutSubtreeIfNeeded
        )
    }

    /// For what is not the rows.
    func wait(_ what: Comment, until condition: () -> Bool) async throws {
        try await sleepUntil(what, stillTurns: 3, snapshot: snapshot, condition: condition, turn: host.layoutSubtreeIfNeeded)
    }

    /// To the other axis. A container in a new branch has a drag of its own.
    func change(animation: Animation? = nil) {
        if layoutCode == .containerInEachBranch { switching.states.append(DragState()) }
        withAnimation(animation, completionCriteria: .removed) { switching.isWide.toggle() } completion: { [switching] in switching.endedChanges += 1 }
    }

    /// Where the row or card at an index is drawn.
    func place(_ index: Int) -> CGRect {
        switching.isWide ? CGRect(x: CGFloat(index) * 68, y: 0, width: 60, height: 100) : CGRect(x: 0, y: CGFloat(index) * 40, width: 300, height: 40)
    }

    /// Where the library keeps each row, as it is drawn, in the order of the items.
    var keptPlaces: [CGRect?] { order.map { id in state.rowRecords[id]?.row.map { $0.list.listDirection.fromListSpace($0.frame) } } }

    func send(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
        NSApplication.shared.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )).withItsButton())
        try await wait("the event is taken") { true }
    }

    func hold(from start: CGPoint, at point: CGPoint) async throws {
        try await send(.leftMouseDown, start)
        try await send(.leftMouseDragged, point)
        try await send(.leftMouseDragged, point)
    }

    /// In the half of a place after which an item goes: the lower one downward, the right one across.
    private func afterHalf(_ index: Int) -> CGPoint {
        let place = place(index)
        return switching.isWide ? CGPoint(x: place.minX + 50, y: 50) : CGPoint(x: 150, y: place.minY + 30)
    }

    /// Takes the item at an index and drops it after the one at another: the line there, then the order.
    func dropItem(at index: Int, after other: Int, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        var expected = order
        let item = expected[index], beside = expected[other]
        expected.remove(at: index)
        expected.insert(item, at: expected.firstIndex(of: beside)! + 1)
        let start = CGPoint(x: place(index).midX, y: place(index).midY), point = afterHalf(other)
        try await hold(from: start, at: point)
        #expect(state.heldItemID == item, "\(item) is held", sourceLocation: sourceLocation)
        let line = switching.isWide
            ? CGRect(x: other == itemCount - 1 ? place(other).maxX - 1 : place(other).maxX + 3, y: 0, width: 2, height: 100)
            : CGRect(x: 0, y: place(other).maxY - 1, width: 300, height: 2)
        #expect(state.drawnLine == line, "\(String(describing: state.drawnLine)), not \(line)", sourceLocation: sourceLocation)
        try await send(.leftMouseUp, point)
        try await wait("the order is \(expected)") { order == expected }
        try await waitUntilStill()
    }

    /// What is painted red at the left of the window, from its top.
    var redRows: [Int] {
        let picture = HiddenWindowList.renderedImage(of: host)
        return (0..<400).filter { HiddenWindowList.color(x: switching.isWide ? Int(place(order.firstIndex(of: 1)!).midX) : 10, y: $0, of: picture) == .red }
    }

    var hasDimmedOrGreenPixels: Bool {
        let picture = HiddenWindowList.renderedImage(of: host)
        return (0..<300).contains { x in (0..<400).contains { y in [.green, .dimmedRed].contains(HiddenWindowList.color(x: x, y: y, of: picture)) } }
    }

    /// Every row where it is drawn, every item can be taken there, and it can be dropped.
    func checkEveryRow(sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let places = order.indices.map(place)
        #expect(keptPlaces == places, "\(keptPlaces), drawn at \(places)", sourceLocation: sourceLocation)
        let redPlace = place(order.firstIndex(of: 1)!)
        #expect(redRows == Array(Int(redPlace.minY) ..< Int(redPlace.maxY)), "\(redRows), drawn at \(redPlace)", sourceLocation: sourceLocation)
        for index in order.indices {
            let item = order[index], start = CGPoint(x: place(index).midX, y: place(index).midY)
            try await hold(from: start, at: CGPoint(x: start.x + 8, y: start.y + 8))
            #expect(state.heldItemID == item, "\(item) is taken", sourceLocation: sourceLocation)
            // Beside its own place, so nothing moves.
            try await send(.leftMouseUp, start)
            try await waitUntilStill()
        }
        // The first item goes after the last one.
        try await dropItem(at: 0, after: itemCount - 1, sourceLocation: sourceLocation)
    }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    struct HorizontalAxisSwitchTests {
        @Test(arguments: LayoutCode.allCases) fileprivate func everyItemIsPickedUpAfterEachSwitch(layoutCode: LayoutCode) async throws {
            let list = try await MouseDrivenSwitch(layoutCode)
            defer { list.close() }
            try await list.checkEveryRow()
            // Across, and downward again.
            for _ in 0..<2 {
                list.change()
                try await list.waitUntilStill()
                try await list.checkEveryRow()
            }
        }

        @Test(arguments: LayoutCode.allCases, [false, true]) fileprivate func aHeldItemIsLetGoWithNoMoveAtASwitch(layoutCode: LayoutCode, isWide: Bool) async throws {
            let list = try await MouseDrivenSwitch(layoutCode)
            defer { list.close() }
            if isWide {
                list.change()
                try await list.waitUntilStill()
            }
            let start = CGPoint(x: list.place(1).midX, y: list.place(1).midY)
            let point = isWide ? CGPoint(x: 190, y: 50) : CGPoint(x: 150, y: 110)
            try await list.hold(from: start, at: point)
            let old = list.state
            #expect(old.heldItemID == 1 && old.line != nil)
            list.change()
            try await list.wait("the item is let go") { old.heldItemID == nil && list.model.toldBeginsAndEnds.count == 2 }
            try await list.waitUntilStill()
            #expect(old.line == nil && old.overlay?.shownPictureLayer == nil && list.model.moves.isEmpty)
            #expect(list.state.line == nil && list.state.heldItemID == nil && !list.hasDimmedOrGreenPixels, "nothing of the drag is seen")
            #expect(list.model.toldBeginsAndEnds == [.began, .cancelled], "\(list.model.toldBeginsAndEnds)")
            try await list.send(.leftMouseDragged, point)
            try await list.send(.leftMouseUp, point)
            #expect(list.model.moves.isEmpty && list.model.toldBeginsAndEnds.count == 2 && !list.hasDimmedOrGreenPixels)
            try await list.dropItem(at: 0, after: itemCount - 1)
        }

        /// The app animates the change and takes it back while the views of both are there.
        @Test(arguments: LayoutCode.allCases, [false, true]) fileprivate func aSwitchBackDuringTheAnimationLeavesEveryRowInItsPlace(layoutCode: LayoutCode, isWide: Bool) async throws {
            let list = try await MouseDrivenSwitch(layoutCode)
            defer { list.close() }
            if isWide {
                list.change()
                try await list.waitUntilStill()
            }
            let before = list.keptPlaces
            list.change(animation: .linear(duration: 1))
            // Without waiting for them to stand still: the animation has to run on.
            try await sleepUntil("the rows of the other layout have told their places", snapshot: { 0 }, condition: { list.keptPlaces != before && !list.keptPlaces.contains(nil) })
            #expect(list.switching.endedChanges == (isWide ? 1 : 0), "the animation still runs")
            list.change(animation: .linear(duration: 1))
            // The views on their way out are gone by then.
            try await list.wait("both animations have ended") { list.switching.endedChanges == (isWide ? 3 : 2) }
            try await list.waitUntilStill()
            try await list.checkEveryRow()
        }

        /// Cards on their way out are told of their places once more.
        @Test(arguments: LayoutCode.allCases, [false, true]) fileprivate func aSwitchIsNotToldAsItemsSideBySide(layoutCode: LayoutCode, isAnimated: Bool) async throws {
            let list = try await MouseDrivenSwitch(layoutCode)
            defer { list.close() }
            for change in 1...2 {
                list.change(animation: isAnimated ? .linear(duration: 0.2) : nil)
                try await list.wait("the change has ended") { list.switching.endedChanges == change }
                try await list.waitUntilStill()
            }
            // What was seen side by side on the way is looked at once more before anything is said.
            for state in list.switching.states {
                await state.itemsSideBySideCheck?.value
                #expect(!state.hasWarnedOfItemsSideBySide)
            }
        }
    }
}
