import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What the app shows around the container. It changes it while an item is held, and the mouse stands still.
@Observable private final class Surround {
    /// Above the container, and left of it.
    var banner: CGFloat = 0
    var side: CGFloat = 0
    /// What the app does in an `onChange`, and in the action of an `onGeometryChange`, once something is above the container.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored var onGeometry: (() -> Void)?
}

private struct Shifted: ViewModifier {
    let surround: Surround

    func body(content: Content) -> some View {
        content.padding(.top, surround.banner).padding(.leading, surround.side)
            .onChange(of: surround.banner > 0) { if $1 { surround.onChange?() } }
            .onGeometryChange(for: Bool.self) { $0.size.height > 400 } action: { if $0 { surround.onGeometry?() } }
    }
}

private enum ContainerSetup: CaseIterable {
    /// The container has a size of its own, or it takes what is left of the window.
    case fixed, filling
    /// In a list of the app's own.
    case scrolled
    /// Shown at half its size.
    case scaled
    /// A picture of the app's own.
    case ownPicture
    /// At the lower edge of the window, and in its middle: the window may get higher.
    case atBottom, centered
    /// In a hosting view that the app places itself, in a window that has more in it.
    case hosted
    /// The same, with a plain view of AppKit around the hosting view.
    case wrapped
    /// Two lists side by side: one group on the left, an empty one and another one on the right.
    case twoLists
}

/// A list of 160 and one of 120, 20 apart. No headings: the rows of the left one start at its top, and on the right an empty
/// group of 40 comes before the rows.
private struct TwoListsWithEmptyGroup: View {
    let model: ListModel
    let state: DragState<Int, Int>

    var body: some View {
        HStack(spacing: 20) {
            list(model.groups.prefix(1)).frame(width: 160)
            list(model.groups.dropFirst()).frame(width: 120)
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); $0.apply(to: &model.groups, items: \.items) }, preview: nil, state: state
        ))
        .tint(Color(red: 0, green: 1, blue: 0))
    }

    private func list(_ groups: ArraySlice<ItemGroup>) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(groups) { group in
                    LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) } empty: { Color.white.frame(height: 40) }
                }
            }
        }
        .scrollIndicators(.never)
    }
}

/// Twenty groups of 500 rows of 40, under a heading of 36, in a container of 300 by 400 at the top left of a window of
/// 400 by 520 that lies beside every screen. It is driven by mouse events, so the release is where SwiftUI says.
private final class MouseDrivenMovedList {
    static let size = CGSize(width: 400, height: 520)
    let model: ListModel
    let state = DragState<Int, Int>()
    let surround = Surround()
    let setup: ContainerSetup
    let window: NSWindow
    let view: NSView
    private(set) var mouse = CGPoint.zero
    private var onScreen = CGPoint.zero

    init(_ setup: ContainerSetup = .fixed, direction: LayoutDirection = .leftToRight, side: CGFloat = 0) async throws {
        self.setup = setup
        model = setup == .twoLists ? ListModel([ItemGroup(id: 0, items: (0..<10).map { Item(id: $0) }), ItemGroup(id: 1, items: []), ItemGroup(id: 2, items: (100..<110).map { Item(id: $0) })]) : ListModel.twentyGroupsOf500()
        surround.side = side
        window = EventWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: Self.size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let model = model, state = state, surround = surround
        let list = TestList<EmptyView>(model: model, state: state, preview: nil)
        let content: AnyView = switch setup {
        case .fixed: AnyView(list.frame(width: 300, height: 400).modifier(Shifted(surround: surround)))
        case .filling: AnyView(list.frame(width: 300).modifier(Shifted(surround: surround)))
        case .scrolled:
            AnyView(ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    list.frame(width: 300, height: 400).modifier(Shifted(surround: surround))
                    Color.clear.frame(height: 600)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }.scrollIndicators(.never))
        case .scaled: AnyView(list.frame(width: 300, height: 400).scaleEffect(0.5, anchor: .topLeading).modifier(Shifted(surround: surround)))
        case .ownPicture:
            AnyView(TestList(model: model, state: state, preview: { _ in Color.blue }).frame(width: 300, height: 400).modifier(Shifted(surround: surround)))
        case .atBottom, .centered, .hosted, .wrapped: AnyView(list.frame(width: 300, height: 400).modifier(Shifted(surround: surround)))
        case .twoLists: AnyView(TwoListsWithEmptyGroup(model: model, state: state).frame(width: 300, height: 400).modifier(Shifted(surround: surround)))
        }
        let place: Alignment = setup == .atBottom ? .bottomLeading : setup == .centered ? .leading : .topLeading
        let host = NSHostingView(rootView: content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place).environment(\.layoutDirection, direction))
        host.sizingOptions = []
        view = host
        if setup == .hosted || setup == .wrapped {
            let all = NSView(frame: CGRect(origin: .zero, size: Self.size))
            host.frame = all.bounds
            if setup == .wrapped {
                let between = NSView(frame: all.bounds)
                between.addSubview(host)
                all.addSubview(between)
            } else {
                all.addSubview(host)
            }
            window.contentView = all
        } else {
            window.contentView = host
        }
        window.orderFrontRegardless()
        try await wait("the rows are there") { state.rowRecords[5]?.row != nil && state.overlay?.window != nil }
        #expect(window.screen == nil)
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    func wait(_ what: Comment, until isSo: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(2)
        while !isSo(), .now < end { view.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(4)) }
        #expect(isSo(), what)
    }

    /// Turns of 8 ms, for what is done while something is on its way: how many is part of what is tested. To wait until
    /// it is over, ``waitUntilStill(_:sourceLocation:until:)``.
    func runTurns(_ count: Int) async throws {
        for _ in 0..<count { view.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(8)) }
    }

    /// Waits until what was done to the container is over and the library has followed: both stand still then, and for
    /// longer than the steps of an animation are apart.
    func waitUntilStill(_ what: Comment = "the container did not stand still", sourceLocation: SourceLocation = #_sourceLocation, until isSo: () -> Bool = { true }) async throws {
        struct ContainerSnapshot: Equatable { let drag: DragSnapshot, origin: CGPoint, scale: CGFloat, moves: Int }
        try await sleepUntil(
            what, stillTurns: 5, sourceLocation: sourceLocation, snapshot: { ContainerSnapshot(drag: DragSnapshot(state), origin: container.origin, scale: container.scale, moves: model.moves.count) },
            condition: isSo, turn: view.layoutSubtreeIfNeeded
        )
    }

    /// An event, with no turn after it.
    /// - Parameter point: from the top left corner of the window.
    func send(_ type: NSEvent.EventType, _ point: CGPoint) throws {
        mouse = point
        let location = CGPoint(x: point.x, y: window.frame.height - point.y)
        onScreen = window.convertPoint(toScreen: location)
        try post(type, location)
    }

    /// A movement that ends where the mouse stands on the screen, whatever became of the window.
    func sendDragAtSameScreenPoint() throws {
        let location = window.convertPoint(fromScreen: onScreen)
        mouse = CGPoint(x: location.x, y: window.frame.height - location.y)
        try post(.leftMouseDragged, location)
    }

    /// Lets go where the mouse stands on the screen, whatever became of the window.
    func releaseMouse() throws { try post(.leftMouseUp, window.convertPoint(fromScreen: onScreen)) }

    private func post(_ type: NSEvent.EventType, _ location: CGPoint) throws {
        window.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )))
    }

    /// The window gets higher at its top: it keeps its lower left corner.
    func grow(by height: CGFloat) {
        var frame = window.frame
        frame.size.height += height
        window.setFrame(frame, display: true)
        #expect(window.frame == frame && window.screen == nil)
    }

    /// Takes the item under `start` and holds it at `point`.
    func hold(_ point: CGPoint, from start: CGPoint) async throws {
        for (type, at) in [(NSEvent.EventType.leftMouseDown, start), (.leftMouseDragged, CGPoint(x: start.x, y: start.y - 10)), (.leftMouseDragged, point), (.leftMouseDragged, point)] {
            try send(type, at)
            try await runTurns(3)
        }
        try await wait("the item is held") { state.heldItemID != nil && (state.line != nil || state.highlight != nil) }
    }

    /// Where the container is drawn, from the top left corner of the window, and how large a point of it is.
    var container: (origin: CGPoint, scale: CGFloat) {
        let stage = state.overlay!, inWindow = stage.convert(stage.bounds, to: nil)
        return (CGPoint(x: inWindow.minX, y: window.frame.height - inWindow.maxY), inWindow.width / stage.bounds.width)
    }

    /// The mouse in the container, as the container is drawn now.
    var mouseInContainer: CGPoint {
        let stage = state.overlay!, seen = window.convertToScreen(stage.convert(stage.bounds, to: nil)), scale = container.scale
        return CGPoint(x: (onScreen.x - seen.minX) / scale, y: (seen.maxY - onScreen.y) / scale)
    }

    /// The item before which the line stands: the rows of the first group are under a heading of 36, each 40 high.
    var itemBelowLine: Int? { state.line.map { Int(($0.midY - 36) / 40 + 0.5) } }

    /// Whether the line is between the two rows that the mouse is nearest to, by the container as it is drawn now.
    var isLineAtTheMouse: Bool { state.line.map { abs($0.midY - mouseInContainer.y) <= 21 } ?? false }

    /// The middle of the green line in the window, as it is drawn.
    var drawnLine: CGFloat? {
        let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(Self.size.width), pixelsHigh: Int(Self.size.height), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        picture.size = Self.size
        view.cacheDisplay(in: view.bounds, to: picture)
        let column = Int(container.origin.x + 100 * container.scale)
        let green = (0..<picture.pixelsHigh).filter { y in
            picture.colorAt(x: column, y: y).map { $0.greenComponent > 0.6 && $0.redComponent < 0.6 && $0.blueComponent < 0.6 && $0.alphaComponent > 0.6 } ?? false
        }
        return green.first.map { CGFloat($0 + green.last! + 1) / 2 }
    }

    /// Where the stage's picture is held, from its upper left corner: the point that is under the mouse.
    var grabPoint: CGPoint? {
        guard let stage = state.overlay, let layer = stage.shownPictureLayer else { return nil }
        let seen = window.convertToScreen(stage.convert(layer.frame, to: nil))
        return CGPoint(x: onScreen.x - seen.minX, y: seen.maxY - onScreen.y)
    }

    /// The upper left corner of the stage's picture, in the window.
    var heldPictureOrigin: CGPoint? {
        guard let stage = state.overlay, let layer = stage.shownPictureLayer else { return nil }
        let inWindow = stage.convert(layer.frame, to: nil)
        return CGPoint(x: inWindow.minX, y: window.frame.height - inWindow.maxY)
    }
}

/// The rule for a point that stays where it is while its view goes elsewhere.
@Suite struct DrawnPlacePointTests {
    private let place = DrawnPlace(frame: CGRect(x: 10, y: 20, width: 300, height: 400), size: CGSize(width: 300, height: 400))

    @Test func aPlaceInTheWindowIsCountedFromTheContainer() {
        #expect(place.convertFromWindow(CGRect(x: 50, y: 92, width: 100, height: 40)) == CGRect(x: 40, y: 72, width: 100, height: 40))
    }

    @Test func aViewThatIsShiftedTakesThePointTheOtherWay() {
        let next = place.moved(to: CGPoint(x: 40, y: 0))
        #expect(next.frame == CGRect(x: 40, y: 0, width: 300, height: 400) && next.size == place.size)
        #expect(place.point(CGPoint(x: 50, y: 150), stayingAsItGoesTo: next) == CGPoint(x: 20, y: 170))
        #expect(place.point(CGPoint(x: 50, y: 150), stayingAsItGoesTo: place) == CGPoint(x: 50, y: 150))
    }

    /// Both are half as large as their points. The point is at (35, 95) in the space.
    @Test func aViewThatIsScaledCountsInItsOwnPoints() {
        let small = DrawnPlace(frame: CGRect(x: 10, y: 20, width: 150, height: 200), size: CGSize(width: 300, height: 400))
        #expect(small.point(CGPoint(x: 50, y: 150), stayingAsItGoesTo: small.moved(to: CGPoint(x: 0, y: 40))) == CGPoint(x: 70, y: 110))
    }

    /// The point is at (60, 170) in the space, and then in a view that starts at (20, 40), twice as large as its points.
    @Test func aViewThatGetsAnotherScaleHasThePointWhereItWas() {
        let large = DrawnPlace(frame: CGRect(x: 20, y: 40, width: 600, height: 800), size: CGSize(width: 300, height: 400))
        #expect(place.point(CGPoint(x: 50, y: 150), stayingAsItGoesTo: large) == CGPoint(x: 20, y: 65))
        #expect(large.point(CGPoint(x: 20, y: 65), stayingAsItGoesTo: place) == CGPoint(x: 50, y: 150))
    }
}

extension HiddenWindowListTests {
    /// The app moves the container while an item is held, and the mouse stands still.
    @Suite struct MovedContainerTests {
        /// Item 5 stands at 236 to 275 of the container, taken 14 below its top.
        private let pointInItem5 = CGPoint(x: 40, y: 250), point = CGPoint(x: 40, y: 150)

        private func change(_ list: MouseDrivenMovedList, to banner: CGFloat, isAnimated: Bool) {
            withAnimation(isAnimated ? .linear(duration: 0.3) : nil) { list.surround.banner = banner }
        }

        /// Released in the turn of the change, a few turns later, in the middle of the animation and after it.
        @Test(arguments: [0, 1, 6, 14, 50], [false, true]) func theItemLandsWhereTheLineStandsAtTheRelease(turns: Int, isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            #expect(list.itemBelowLine == 3)
            change(list, to: 60, isAnimated: isAnimated)
            try await list.runTurns(turns)
            // In the very turn of the change nothing of it is drawn yet: the line and the drop are both of before.
            let line = try #require(list.itemBelowLine)
            if turns > 0 {
                #expect(list.isLineAtTheMouse, "the line at \(list.state.line as Any), the mouse at \(list.mouseInContainer)")
                let drawn = try #require(list.drawnLine)
                #expect(abs(drawn - point.y) <= 21, "drawn at \(drawn)")
            }
            try list.send(.leftMouseUp, point)
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [line], "\(turns) turns after, the line before \(line)")
            if turns == 50 { #expect(line == 1) }
        }

        /// Released in the turn of the change with the views already laid out: the line and the drop agree there, too.
        @Test(arguments: [false, true]) func aReleaseRightAfterTheViewsAreLaidOutLandsAtTheLine(isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            change(list, to: 60, isAnimated: isAnimated)
            list.view.layoutSubtreeIfNeeded()
            let line = try #require(list.itemBelowLine)
            try list.send(.leftMouseUp, point)
            let after = list.itemBelowLine
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [line], "the line before \(line), after the release \(after as Any)")
        }

        /// At each step of the animation the line and the picture are where the mouse is.
        @Test func theLineAndPictureFollowTheMouseDuringTheAnimation() async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            var between: Set<Int> = [], worst: CGFloat = 0
            change(list, to: 60, isAnimated: true)
            let start = CACurrentMediaTime()
            while CACurrentMediaTime() < start + 0.6 {
                try await list.runTurns(1)
                let top = list.container.origin.y
                if top > 1, top < 59 { between.insert(Int(top)) }
                #expect(list.isLineAtTheMouse, "at \(top): the line at \(list.state.line as Any), the mouse at \(list.mouseInContainer)")
                let pictureOrigin = try #require(list.heldPictureOrigin)
                // Taken 40 from the left and 14 below the top.
                worst = max(worst, abs(pictureOrigin.x - (point.x - 40)), abs(pictureOrigin.y - (point.y - 14)))
            }
            // A limit on real time: a very busy machine can see fewer than three steps.
            #expect(between.count >= 3 && list.container.origin.y == 60, "the animation was seen, \(between)")
            #expect(worst <= 2, "the picture is \(worst) points off")
            #expect(list.itemBelowLine == 1 && list.model.moves.isEmpty)
        }

        /// The banner goes away again, and the container goes up under the mouse.
        @Test(arguments: [false, true]) func theLineFollowsAContainerThatGoesUp(isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            change(list, to: 60, isAnimated: false)
            try await list.waitUntilStill { list.container.origin.y == 60 }
            try await list.hold(point, from: CGPoint(x: 40, y: 310))
            #expect(list.itemBelowLine == 1)
            change(list, to: 0, isAnimated: isAnimated)
            try await list.waitUntilStill { list.container.origin.y == 0 }
            #expect(list.itemBelowLine == 3 && list.isLineAtTheMouse)
            #expect(isAt(list.heldPictureOrigin, CGPoint(x: point.x - 40, y: point.y - 14)), "\(list.heldPictureOrigin as Any), \(list.state.pointer), \(list.container)")
            try list.send(.leftMouseUp, point)
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [3])
        }

        /// A movement in the very turn of the change counts from the new place once, not twice.
        @Test func aMovementInTheTurnOfTheChangeIsCountedOnce() async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            change(list, to: 60, isAnimated: false)
            try list.send(.leftMouseDragged, CGPoint(x: 40, y: 230))
            try await list.waitUntilStill()
            #expect(list.itemBelowLine == 3 && list.isLineAtTheMouse, "the line at \(list.state.line as Any), the mouse at \(list.mouseInContainer)")
            #expect(isAt(list.heldPictureOrigin, CGPoint(x: 0, y: 216)))
        }

        /// A container that takes what is left of the window gets lower as it goes down, one in a list of the app's own
        /// goes with that, and one that is shown smaller counts its own points.
        @Test(arguments: [ContainerSetup.filling, .scrolled, .scaled], [false, true])
        fileprivate func theLineFollowsOtherKindsOfContainers(setup: ContainerSetup, isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList(setup)
            defer { list.close() }
            let scale: CGFloat = setup == .scaled ? 0.5 : 1
            let point = CGPoint(x: 40 * scale, y: 150 * scale)
            try await list.hold(point, from: CGPoint(x: 40 * scale, y: 250 * scale))
            #expect(list.itemBelowLine == 3)
            change(list, to: 60 * scale, isAnimated: isAnimated)
            try await list.waitUntilStill { list.container.origin.y == 60 * scale }
            #expect(list.container.origin.y == 60 * scale && list.container.scale == scale)
            #expect(list.itemBelowLine == 1 && list.isLineAtTheMouse, "the line at \(list.state.line as Any), the mouse at \(list.mouseInContainer)")
            try list.send(.leftMouseUp, point)
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [1])
        }

        /// The app scrolls a list that the container is in.
        @Test func aListAroundTheContainerIsScrolled() async throws {
            let list = try await MouseDrivenMovedList(.scrolled)
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
            let outer = try #require(firstScrollView(in: list.view))
            // Four rows: the line was before item 3.
            outer.contentView.scroll(to: CGPoint(x: 0, y: 160))
            outer.reflectScrolledClipView(outer.contentView)
            try await list.waitUntilStill { list.container.origin.y == -160 }
            #expect(list.container.origin.y == -160)
            #expect(list.itemBelowLine == 7 && list.isLineAtTheMouse, "the line at \(list.state.line as Any), the mouse at \(list.mouseInContainer)")
            try list.send(.leftMouseUp, point)
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [7])
        }

        /// The container goes away from under the pointer: no line, and the release there cancels.
        @Test(arguments: [false, true]) func aContainerMovedFromUnderThePointerTakesNothing(isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            change(list, to: 200, isAnimated: isAnimated)
            // The window is too low for all of that, so where the container ends up is not asked.
            try await list.waitUntilStill("no line, with the container gone from under the pointer") { list.state.line == nil }
            #expect(list.state.line == nil && list.state.heldItemID == 5)
            let pictureOrigin = try #require(list.heldPictureOrigin)
            #expect(isAt(pictureOrigin, CGPoint(x: point.x - 40, y: point.y - 14)), "\(pictureOrigin), \(list.state.pointer), \(list.container)")
            try list.send(.leftMouseUp, point)
            try await list.waitUntilStill { list.state.heldItemID == nil }
            #expect(list.model.moves.isEmpty && list.state.heldItemID == nil && list.state.line == nil && list.heldPictureOrigin == nil)
        }

        /// Squeezed to nothing, and back: the pointer is where it was.
        @Test func aContainerThatIsSqueezedToNothingComesBack() async throws {
            let list = try await MouseDrivenMovedList(.filling)
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            list.surround.banner = MouseDrivenMovedList.size.height
            try await list.waitUntilStill { list.state.line == nil }
            #expect(list.state.line == nil && list.state.heldItemID == 5)
            // The mouse moves meanwhile.
            try list.send(.leftMouseDragged, CGPoint(x: 40, y: 190))
            try await list.runTurns(3)
            list.surround.banner = 60
            try await list.waitUntilStill { list.container.origin.y == 60 }
            #expect(isAt(list.state.pointer, CGPoint(x: 40, y: 130)), "\(list.state.pointer), the mouse at \(list.mouseInContainer)")
            #expect(list.itemBelowLine == 2 && list.isLineAtTheMouse, "the line at \(list.state.line as Any), the mouse at \(list.mouseInContainer)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [2])
        }

        /// The window gets higher at its top, so its upper left corner moves on the screen. At the lower edge the lists then
        /// stand still on the screen, at the top they go up with that edge, and in the middle by half as much.
        @Test(arguments: [(ContainerSetup.atBottom, 0.0), (.fixed, 60), (.centered, 30)], [1, 10])
        fileprivate func aWindowThatGetsHigherKeepsThePointerUnderTheMouse(layout: (ContainerSetup, Double), turns: Int) async throws {
            let (setup, shift) = layout
            let list = try await MouseDrivenMovedList(setup)
            defer { list.close() }
            let top = list.container.origin.y
            try await list.hold(CGPoint(x: 40, y: top + 150), from: CGPoint(x: 40, y: top + 250))
            #expect(list.itemBelowLine == 3)
            let held = try #require(list.grabPoint)
            list.grow(by: 60)
            try await list.runTurns(turns)
            #expect(list.mouseInContainer == CGPoint(x: 40, y: 150 + shift), "\(list.mouseInContainer)")
            #expect(isAt(list.state.pointer, list.mouseInContainer), "the library has \(list.state.pointer), the mouse is at \(list.mouseInContainer)")
            #expect(list.grabPoint == held, "the picture is held at \(list.grabPoint as Any), not \(held)")
            let wanted = shift == 0 ? 3 : 4
            #expect(list.itemBelowLine == wanted && list.isLineAtTheMouse, "the line before \(list.itemBelowLine as Any), not \(wanted)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [wanted])
        }

        /// Released in the very turn in which the window got higher: the line and the drop agree there, too.
        @Test(arguments: [ContainerSetup.atBottom, .fixed, .centered, .filling]) fileprivate func aReleaseInTheTurnOfTheNewSizeLandsAtTheLine(setup: ContainerSetup) async throws {
            let list = try await MouseDrivenMovedList(setup)
            defer { list.close() }
            let top = list.container.origin.y
            try await list.hold(CGPoint(x: 40, y: top + 150), from: CGPoint(x: 40, y: top + 250))
            list.grow(by: 60)
            let line = try #require(list.itemBelowLine)
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [line], "the line before \(line)")
        }

        /// The mouse moves in the very turn in which the window got higher, and then stands still: no way counts twice.
        @Test(arguments: [ContainerSetup.atBottom, .fixed, .centered, .filling]) fileprivate func aMovementInTheTurnOfTheNewSizeIsCountedOnce(setup: ContainerSetup) async throws {
            let list = try await MouseDrivenMovedList(setup)
            defer { list.close() }
            let top = list.container.origin.y
            try await list.hold(CGPoint(x: 40, y: top + 150), from: CGPoint(x: 40, y: top + 250))
            list.grow(by: 60)
            // The same place on the screen, and then 20 down.
            try list.sendDragAtSameScreenPoint()
            try list.send(.leftMouseDragged, CGPoint(x: list.mouse.x, y: list.mouse.y + 20))
            try await list.waitUntilStill()
            #expect(isAt(list.state.pointer, list.mouseInContainer), "the library has \(list.state.pointer), the mouse is at \(list.mouseInContainer)")
            #expect(list.isLineAtTheMouse, "the line at \(list.state.line as Any), the mouse at \(list.mouseInContainer)")
        }

        /// A hosting view that the app pins to the upper edge of its window goes up with that edge. SwiftUI tells nothing of
        /// that: its place in the window is the same. It has a height of its own, or gets higher with the window.
        @Test(arguments: [false, true]) func aHostingViewThatIsPinnedToTheTopGoesUpWithTheWindow(getsHigher: Bool) async throws {
            let list = try await MouseDrivenMovedList(.hosted)
            defer { list.close() }
            let all = try #require(list.window.contentView), host = list.view
            host.translatesAutoresizingMaskIntoConstraints = false
            let height = getsHigher ? host.bottomAnchor.constraint(equalTo: all.bottomAnchor) : host.heightAnchor.constraint(equalToConstant: MouseDrivenMovedList.size.height)
            NSLayoutConstraint.activate([
                host.topAnchor.constraint(equalTo: all.topAnchor), host.leadingAnchor.constraint(equalTo: all.leadingAnchor),
                host.widthAnchor.constraint(equalToConstant: MouseDrivenMovedList.size.width), height,
            ])
            try await list.waitUntilStill()
            try await list.hold(point, from: pointInItem5)
            let held = try #require(list.grabPoint)
            list.grow(by: 60)
            try await list.waitUntilStill()
            #expect(list.mouseInContainer == CGPoint(x: 40, y: 210), "\(list.mouseInContainer)")
            #expect(isAt(list.state.pointer, list.mouseInContainer), "the library has \(list.state.pointer), the mouse is at \(list.mouseInContainer)")
            #expect(list.grabPoint == held, "the picture is held at \(list.grabPoint as Any), not \(held)")
            #expect(list.itemBelowLine == 4, "the line before \(list.itemBelowLine as Any)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [4])
        }

        /// The app moves the hosting view inside its window, as for something of AppKit above it.
        @Test(arguments: [1, 10]) func theHostingViewIsMovedInItsWindow(turns: Int) async throws {
            let list = try await MouseDrivenMovedList(.hosted)
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            let held = try #require(list.grabPoint)
            list.view.setFrameOrigin(CGPoint(x: 0, y: -60))
            try await list.runTurns(turns)
            #expect(list.mouseInContainer == CGPoint(x: 40, y: 90), "\(list.mouseInContainer)")
            #expect(isAt(list.state.pointer, list.mouseInContainer), "the library has \(list.state.pointer), the mouse is at \(list.mouseInContainer)")
            #expect(list.grabPoint == held, "the picture is held at \(list.grabPoint as Any), not \(held)")
            #expect(list.itemBelowLine == 1, "the line before \(list.itemBelowLine as Any)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [1])
        }

        /// The app gets the window higher from inside its own update: in an `onChange`, or in the action of an
        /// `onGeometryChange`.
        @Test(arguments: [false, true], [false, true]) func aResizeFromInsideTheAppsUpdate(isInGeometryAction: Bool, isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            var times = 0
            let grow = {
                times += 1
                if times == 1 { list.grow(by: 60) }
            }
            if isInGeometryAction { list.surround.onGeometry = grow } else { list.surround.onChange = grow }
            change(list, to: 30, isAnimated: isAnimated)
            try await list.waitUntilStill { times > 0 }
            #expect(times > 0 && list.window.frame.height == 580)
            // The container went 30 down in the window, and the upper edge of the window 60 up on the screen.
            #expect(list.mouseInContainer == CGPoint(x: 40, y: 180), "\(list.mouseInContainer)")
            #expect(abs(list.state.pointer.y - 180) < 0.01 && list.state.pointer.x == 40, "the library has \(list.state.pointer)")
            #expect(list.isLineAtTheMouse, "the line at \(list.state.line as Any)")
            let line = try #require(list.itemBelowLine)
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [line], "the line before \(line)")
        }

        /// The window gets higher in an animation of AppKit: at each of its steps the pointer is under the mouse.
        @Test(arguments: [ContainerSetup.atBottom, .fixed, .centered]) fileprivate func aWindowThatGetsHigherInAnAnimation(setup: ContainerSetup) async throws {
            let list = try await MouseDrivenMovedList(setup)
            defer { list.close() }
            let top = list.container.origin.y
            try await list.hold(CGPoint(x: 40, y: top + 150), from: CGPoint(x: 40, y: top + 250))
            var heights: [CGFloat] = [], off: [String] = []
            // Added after the library's own, so it is told after it.
            let told = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: list.window, queue: nil) { _ in
                MainActor.assumeIsolated {
                    heights.append(list.window.frame.height)
                    let has = list.state.pointer, mouse = list.mouseInContainer
                    if abs(has.x - mouse.x) > 0.01 || abs(has.y - mouse.y) > 0.01 { off.append("at \(list.window.frame.height): \(has), not \(mouse)") }
                }
            }
            defer { NotificationCenter.default.removeObserver(told) }
            var frame = list.window.frame
            frame.size.height += 60
            list.window.setFrame(frame, display: true, animate: true)
            // A limit on real time: a very busy machine can see fewer than three steps.
            #expect(heights.count >= 3 && heights.last == 580, "the steps were seen: \(heights)")
            #expect(off.isEmpty, "\(off)")
            try await list.waitUntilStill()
            #expect(isAt(list.state.pointer, list.mouseInContainer) && list.isLineAtTheMouse, "\(list.state.pointer), the mouse at \(list.mouseInContainer)")
            let line = try #require(list.itemBelowLine)
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [line], "the line before \(line)")
        }

        /// The app moves a view of AppKit that is around the hosting view.
        @Test(arguments: [1, 10]) func aViewAroundTheHostingViewIsMoved(turns: Int) async throws {
            let list = try await MouseDrivenMovedList(.wrapped)
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            let held = try #require(list.grabPoint)
            list.view.superview?.setFrameOrigin(CGPoint(x: 0, y: -60))
            try await list.runTurns(turns)
            #expect(list.mouseInContainer == CGPoint(x: 40, y: 90), "\(list.mouseInContainer)")
            #expect(isAt(list.state.pointer, list.mouseInContainer), "the library has \(list.state.pointer), the mouse is at \(list.mouseInContainer)")
            #expect(list.grabPoint == held, "the picture is held at \(list.grabPoint as Any), not \(held)")
            #expect(list.itemBelowLine == 1, "the line before \(list.itemBelowLine as Any)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [1])
        }

        /// The mouse moves while the container is on its way, and then stands still: no way counts twice.
        @Test(arguments: [1, 6, 14]) func aMovementWhileTheContainerIsOnItsWayCountsOnce(after: Int) async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            change(list, to: 60, isAnimated: true)
            try await list.runTurns(after)
            try list.send(.leftMouseDragged, CGPoint(x: 40, y: 170))
            try await list.runTurns(3)
            try list.send(.leftMouseDragged, CGPoint(x: 40, y: 190))
            try await list.waitUntilStill { list.container.origin.y == 60 }
            #expect(list.container.origin.y == 60)
            // Within a hundredth: the places of an animation add up with what is left of each sum.
            #expect(abs(list.state.pointer.y - 130) < 0.01 && list.state.pointer.x == 40 && abs(list.mouseInContainer.y - 130) < 0.01, "\(list.state.pointer)")
            #expect(isAt(list.heldPictureOrigin, CGPoint(x: 0, y: 176)), "\(list.heldPictureOrigin as Any)")
            #expect(list.itemBelowLine == 2 && list.drawnLine == 176, "the line before \(list.itemBelowLine as Any), drawn at \(list.drawnLine as Any)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.nextItemID) == [2])
        }

        /// The move brings the pointer near the lower edge, and takes it away from there again.
        @Test func theListScrollsWhenTheMoveBringsAnEdgeToThePointer() async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            let nearLowerEdge = CGPoint(x: 40, y: 330)
            try await list.hold(nearLowerEdge, from: pointInItem5)
            let edges = try #require(list.state.overlay).edgeScroller
            #expect(!edges.isRunning)
            // Up by 60: the pointer is then 10 points from the lower edge.
            list.surround.banner = -60
            try await list.wait("it can scroll") { edges.isRunning }
            list.surround.banner = 0
            try await list.wait("the move took the edge away") {
                edges.step(seconds: 1 / 120)
                return !edges.isRunning
            }
            try list.send(.leftMouseUp, nearLowerEdge)
        }

        /// The container shifts in every frame while the pointer is held at the lower edge: the list goes on, and faster.
        @Test func theListScrollsOnAndFasterWhileTheContainerShifts() async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            let atLowerEdge = CGPoint(x: 40, y: 390)
            try await list.hold(atLowerEdge, from: pointInItem5)
            let edges = try #require(list.state.overlay).edgeScroller
            func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
            let scrollView = try #require(firstScrollView(in: list.view))
            var scrollOffsets: [CGFloat] = [scrollView.contentView.bounds.minY], stops = 0
            for step in 0..<60 {
                list.surround.banner = step % 2 == 0 ? 8 : 0
                try await list.runTurns(1)
                if !edges.isRunning { stops += 1 }
                edges.step(seconds: 1 / 120)
                scrollOffsets.append(scrollView.contentView.bounds.minY)
            }
            let distances = zip(scrollOffsets.dropFirst(), scrollOffsets).map { $0 - $1 }, first = distances[0..<10].reduce(0, +), last = distances.suffix(10).reduce(0, +)
            #expect(stops == 0 && distances.allSatisfy { $0 >= 0 }, "stopped \(stops) times, \(distances)")
            #expect(first > 0 && last > 3 * first, "\(first) in the first 10 steps, \(last) in the last 10")
            try await list.waitUntilStill()
            #expect(isAt(list.state.pointer, list.mouseInContainer) && list.isLineAtTheMouse, "\(list.state.pointer), the mouse at \(list.mouseInContainer)")
            try list.releaseMouse()
        }

        /// From a row of the right list to its empty group, as the container goes down under the mouse.
        @Test(arguments: [false, true]) func theBackgroundOfAnEmptyGroupComesUnderTheMouse(isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList(.twoLists)
            defer { list.close() }
            try await list.hold(CGPoint(x: 240, y: 90), from: CGPoint(x: 40, y: 220))
            #expect(list.state.highlight == nil && list.state.line?.midY == 80 && list.state.line?.minX == 180, "\(list.state.line as Any)")
            change(list, to: 60, isAnimated: isAnimated)
            try await list.waitUntilStill { list.state.highlight != nil }
            #expect(list.state.highlight == CGRect(x: 180, y: 0, width: 120, height: 40) && list.state.line == nil, "\(list.state.highlight as Any), \(list.state.line as Any)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.groupID) == [1])
        }

        /// The container goes to the right, and the other list comes under the mouse.
        @Test(arguments: [false, true]) func theOtherListComesUnderTheMouse(isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList(.twoLists)
            defer { list.close() }
            try await list.hold(CGPoint(x: 240, y: 90), from: CGPoint(x: 40, y: 220))
            withAnimation(isAnimated ? .linear(duration: 0.3) : nil) { list.surround.side = 100 }
            try await list.waitUntilStill { list.state.line?.minX == 0 }
            #expect(isAt(list.state.pointer, CGPoint(x: 140, y: 90)), "\(list.state.pointer)")
            #expect(list.state.line?.midY == 80 && list.state.line?.minX == 0, "\(list.state.line as Any)")
            #expect(isAt(list.grabPoint, CGPoint(x: 40, y: 20)), "\(list.grabPoint as Any)")
            try list.releaseMouse()
            try await list.wait("the drop is told") { !list.model.moves.isEmpty }
            #expect(list.model.moves.map(\.destination.groupID) == [0] && list.model.moves.map(\.destination.nextItemID) == [2])
        }

        /// The container goes sideways, also where text runs from right to left.
        @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft]) func thePictureStaysAtTheMouseWhenTheContainerGoesSideways(direction: LayoutDirection) async throws {
            let list = try await MouseDrivenMovedList(direction: direction, side: 50)
            defer { list.close() }
            let left = list.container.origin.x
            let point = CGPoint(x: left + 40, y: 150)
            try await list.hold(point, from: CGPoint(x: left + 40, y: 250))
            let before = try #require(list.heldPictureOrigin)
            list.surround.side = 0
            try await list.waitUntilStill { list.container.origin.x != left }
            #expect(list.container.origin.x != left)
            #expect(isAt(list.heldPictureOrigin, before), "\(list.heldPictureOrigin as Any), before \(before)")
            #expect((list.state.line != nil) == (0..<300).contains(list.mouseInContainer.x), "\(list.mouseInContainer)")
        }

        @Test func aPictureOfTheAppsOwnFollows() async throws {
            let list = try await MouseDrivenMovedList(.ownPicture)
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            /// Its last row of pixels, right of the text: the line may lie over the upper ones, and is at most 20 from the mouse.
            func blue() -> Int? {
                let picture = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int(MouseDrivenMovedList.size.width), pixelsHigh: Int(MouseDrivenMovedList.size.height), bitsPerSample: 8, samplesPerPixel: 4,
                    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
                )!
                picture.size = MouseDrivenMovedList.size
                list.view.cacheDisplay(in: list.view.bounds, to: picture)
                return (0..<picture.pixelsHigh).last { y in picture.colorAt(x: 250, y: y).map { $0.blueComponent > 0.7 && $0.redComponent < 0.4 && $0.alphaComponent > 0.8 } ?? false }
            }
            #expect(blue() == 175)
            change(list, to: 60, isAnimated: true)
            let start = CACurrentMediaTime()
            var top = list.container.origin.y, samples: [(off: Int, step: CGFloat)] = []
            while CACurrentMediaTime() < start + 0.6 {
                try await list.runTurns(1)
                let now = list.container.origin.y
                samples.append((try #require(blue()) - 175, abs(now - top)))
                top = now
            }
            // SwiftUI draws it, so it can be behind by the last step of the animation, which is longer on a busy Mac.
            #expect(samples.allSatisfy { CGFloat(abs($0.off)) <= $0.step + 1 }, "\(samples)")
            #expect(top == 60 && samples.last?.off == 0, "\(samples)")
            #expect(isAt(list.state.pointer, CGPoint(x: 40, y: 90)))
        }

        /// With nothing held the container's place is noted and that is all.
        @Test(arguments: [false, true]) func withNothingHeldNoRowIsEvaluated(isAnimated: Bool) async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.waitUntilStill()
            list.model.rowEvaluationCount = 0
            list.state.rowEvaluationCount = 0
            list.state.rowFrameUpdateCount = 0
            change(list, to: 60, isAnimated: isAnimated)
            try await list.waitUntilStill { list.container.origin.y == 60 }
            #expect(list.container.origin.y == 60)
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 0, "\(list.model.rowEvaluationCount), \(list.state.rowEvaluationCount)")
            // Outside of a split view a row is told where it is in the container, which is where it was.
            #expect(list.state.rowFrameUpdateCount == 0, "\(list.state.rowFrameUpdateCount)")
            #expect(list.state.line == nil && list.state.heldPicture == nil && list.state.pointer == .zero)
        }

        /// Nor while an item is held: only its own row, which is dimmed already.
        @Test func withAnItemHeldNoRowIsEvaluatedByTheMove() async throws {
            let list = try await MouseDrivenMovedList()
            defer { list.close() }
            try await list.hold(point, from: pointInItem5)
            list.model.rowEvaluationCount = 0
            list.state.rowEvaluationCount = 0
            change(list, to: 60, isAnimated: true)
            try await list.waitUntilStill { list.container.origin.y == 60 }
            #expect(list.itemBelowLine == 1)
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 0, "\(list.model.rowEvaluationCount), \(list.state.rowEvaluationCount)")
        }
    }
}

/// An animation can end with a step of less than 0.001 points. The library leaves that one out, and nobody can see it.
private func isAt(_ point: CGPoint?, _ wanted: CGPoint) -> Bool {
    point.map { abs($0.x - wanted.x) < 0.01 && abs($0.y - wanted.y) < 0.01 } ?? false
}
