import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private let green = Color(red: 0, green: 1, blue: 0), red = Color(red: 1, green: 0, blue: 0)

/// A card 60 wide and as high as its item. Item 1 is red, the others are white.
private struct LayoutCard: View {
    let item: Item

    var body: some View { (item.id == 1 ? red : Color.white).frame(width: 60, height: item.height) }
}

private struct StripSettings {
    var alignment = VerticalAlignment.center
    /// `nil`: as high as its cards, at the top of the window.
    var height: CGFloat? = 100
    var usesLibrary = true
    var direction = LayoutDirection.leftToRight
}

/// A horizontal list across the window, halfway down or at the top, with 8 between its cards.
private struct Strip<Card: View>: View {
    let model: ListModel, state: DragState<Int, Int>
    let settings: StripSettings
    let card: (Item) -> Card

    var body: some View {
        let list = ScrollView(.horizontal) {
            LazyHStack(alignment: settings.alignment, spacing: 8) {
                if settings.usesLibrary {
                    LazyReorderForEach(model.groups[0].items, in: 0, row: card)
                } else {
                    ForEach(model.groups[0].items, content: card)
                }
            }
        }
        .scrollIndicators(.never)
        .fixedSize(horizontal: false, vertical: settings.height == nil)
        .frame(height: settings.height)
        .frame(maxHeight: .infinity, alignment: settings.height == nil ? .top : .center)
        Group {
            if settings.usesLibrary {
                list.modifier(StripContainer(model: model, state: state))
            } else {
                list
            }
        }
        .tint(green)
        .environment(\.layoutDirection, settings.direction)
    }
}

private struct StripContainer: ViewModifier {
    let model: ListModel, state: DragState<Int, Int>

    func body(content: Content) -> some View {
        content.modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: [0], listAxis: .horizontal, showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state
        ))
    }
}

/// What is shown, one pixel for a point, whatever the size of the view.
private func picture(of view: NSView) -> NSBitmapImageRep {
    let picture = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width), pixelsHigh: Int(view.bounds.height), bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    picture.size = view.bounds.size
    view.cacheDisplay(in: view.bounds, to: picture)
    return picture
}

private func columns(of paint: HiddenWindowList.PixelColor, atHeight y: Int, in picture: NSBitmapImageRep) -> [Int] {
    (0..<picture.pixelsWide).filter { HiddenWindowList.color(x: $0, y: y, of: picture) == paint }
}

private func rows(of paint: HiddenWindowList.PixelColor, atX x: Int, in picture: NSBitmapImageRep) -> [Int] {
    (0..<picture.pixelsHigh).filter { HiddenWindowList.color(x: x, y: $0, of: picture) == paint }
}

private func scrollViews(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }

/// A view in a window of 300 by 400 that lies beside every screen, with mouse events.
private struct MouseDrivenLayout {
    let model: ListModel
    let window: MouseDrivenWindow
    var state: DragState<Int, Int> { window.state }

    /// - Parameter heights: of the items, whose ids count from 0.
    init(heights: [CGFloat], @ViewBuilder content: (ListModel, DragState<Int, Int>) -> some View) async throws {
        let model = ListModel([ItemGroup(id: 0, items: heights.enumerated().map { Item(id: $0, height: $1) })])
        let state = DragState<Int, Int>()
        self.model = model
        window = MouseDrivenWindow(state) { content(model, state) }
        try await window.waitUntilStill()
    }

    init(heights: [CGFloat], settings: StripSettings = StripSettings()) async throws {
        try await self.init(heights: heights) { Strip(model: $0, state: $1, settings: settings) { LayoutCard(item: $0) } }
    }

    var itemIDs: [Int] { model.groups[0].items.map(\.id) }
    var nextItemIDs: [Int?] { model.moves.map(\.destination.nextItemID) }
    var listHeight: CGFloat { scrollViews(in: window.host).first?.frame.height ?? 0 }
    var shownPicture: NSBitmapImageRep { picture(of: window.host) }

    func hold(from start: CGPoint, at point: CGPoint) async throws {
        try await window.send(.leftMouseDown, start)
        try await window.send(.leftMouseDragged, point)
        try await window.send(.leftMouseDragged, point)
    }

    func move(to point: CGPoint) async throws { try await window.send(.leftMouseDragged, point) }
    func release(at point: CGPoint) async throws { try await window.send(.leftMouseUp, point) }

    private func turn() {
        window.host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
        window.host.layoutSubtreeIfNeeded()
    }

    private func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.host.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )).withItsButton()
    }

    /// Lets go, and gives the first picture with the new order.
    func firstPictureAfterRelease(at point: CGPoint) throws -> NSBitmapImageRep {
        let moveCount = model.moves.count
        NSApplication.shared.sendEvent(try event(.leftMouseUp, point))
        turnUntil("the app is told of the move", snapshot: { model.moves.count }, condition: { model.moves.count > moveCount }, turn: turn)
        return shownPicture
    }

    /// Moves the pointer with no button down. AppKit tells the view of it, by its tracking area.
    func hover(at point: CGPoint) throws {
        let area = try #require(window.host.trackingAreas.first)
        window.host.mouseEntered(with: try #require(NSEvent.enterExitEvent(
            with: .mouseEntered, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.host.window?.windowNumber ?? 0, context: nil, eventNumber: 0, trackingNumber: Int(bitPattern: Unmanaged.passUnretained(area).toOpaque()), userData: nil
        )))
        window.host.mouseMoved(with: try event(.mouseMoved, point))
    }

    func resize(toWidth width: CGFloat, fromLeft: Bool) async throws {
        let shown = try #require(window.host.window)
        if fromLeft {
            var frame = shown.frame
            frame.origin.x -= width - frame.width
            frame.size.width = width
            shown.setFrame(frame, display: true)
        } else {
            shown.setContentSize(CGSize(width: width, height: 400))
        }
        try await sleepUntil(
            "the window is \(width) wide", stillTurns: 5, snapshot: { DragSnapshot(state) },
            condition: { window.host.bounds.width == width && state.containerBounds?.width == width }, turn: window.host.layoutSubtreeIfNeeded
        )
    }

    func close() { window.close() }
}

/// How a card in a split view is found: where its list is seen, and where it starts.
private final class SplitStripWindow {
    let model = ListModel([ItemGroup(id: 0, items: (0..<40).map { Item(id: $0) })])
    let state = DragState<Int, Int>()
    private let window: NSWindow, host: NSHostingView<AnyView>

    init() {
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 400), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let model = model, state = state
        host = NSHostingView(rootView: AnyView(
            NavigationSplitView { Text("side") } detail: {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) { LazyReorderForEach(model.groups[0].items, in: 0) { LayoutCard(item: $0) } }
                }
                .scrollIndicators(.never)
                .frame(height: 100)
                .toolbar { Button("One") {} }
            }
            .modifier(StripContainer(model: model, state: state))
        ))
        host.sizingOptions = []
        host.sceneBridgingOptions = [.all]
        window.contentView = host
        wait("the list is there") { !scrollViews(in: host).isEmpty && state.overlay != nil && state.rowRecords.count > 5 }
    }

    func close() {
        #expect(!window.isVisible)
        window.contentView = nil
    }

    private func turn() {
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
    }

    func wait(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool = { true }) {
        struct SplitStripSnapshot: Equatable { let drag: DragSnapshot, offset: CGFloat }
        turnUntil(what, stillTurns: 20, sourceLocation: sourceLocation, snapshot: { SplitStripSnapshot(drag: DragSnapshot(state), offset: offset) }, condition: condition, turn: turn)
    }

    var list: NSScrollView { scrollViews(in: host).first! }
    var offset: CGFloat { scrollViews(in: host).first?.contentView.bounds.minX ?? 0 }
    /// Where the list stands at its start: its sidebar lies over what is left of it.
    var startOffset: CGFloat { -list.contentInsets.left }
    var endOffset: CGFloat { (list.documentView?.frame.width ?? 0) - list.contentView.bounds.width + list.contentInsets.right }

    /// Where the list is seen beside the sidebar, in the container.
    var visibleArea: CGRect {
        let all = state.overlay!.convert(list.contentView.bounds, from: list.contentView), inset = list.contentInsets
        return CGRect(x: all.minX + inset.left, y: all.minY + inset.top, width: all.width - inset.left - inset.right, height: all.height - inset.top - inset.bottom)
    }

    /// Where the card of an item is, by AppKit alone: cards of 60 with 8 between them from the start of what the list holds.
    func card(_ id: Int) -> CGRect {
        let index = model.groups[0].items.firstIndex { $0.id == id }!
        let left = state.overlay!.convert(CGPoint(x: CGFloat(index) * 68, y: 0), from: list.documentView).x
        return CGRect(x: left, y: visibleArea.minY, width: 60, height: visibleArea.height)
    }

    func scroll(to x: CGFloat) {
        list.contentView.scroll(to: CGPoint(x: x, y: list.contentView.bounds.minY))
        list.reflectScrolledClipView(list.contentView)
        wait("the list is scrolled") { abs(offset - x) < 0.6 }
    }

    /// Two movements to the same point: with the second one the row is dimmed and the line there.
    func hold(from start: CGPoint, at end: CGPoint) {
        for _ in 0..<2 { state.drag(from: start, to: end, takesPicture: true) }
    }

    func drop(at point: CGPoint) {
        state.drop(at: point) { self.model.moves.append($0); $0.apply(to: &self.model.groups, items: \.items) }
        state.dragEnded(pressNumber: state.pressNumber)
    }

    func cancelDrag() {
        state.cancel()
        state.dragEnded(pressNumber: state.pressNumber)
    }

    /// The steps of a list that scrolls by itself: no display calls for them here.
    func runEdgeScroll() {
        for _ in 0..<2_000 where state.overlay?.edgeScroller.isRunning == true {
            state.overlay?.edgeScroller.step(seconds: 1 / 60)
            turn()
        }
    }
}

/// A card with a part to take it by, a field, a button, a click of its own and a menu: from its top, 30, 30 and 40 high.
private struct ControlCard: View {
    let item: Item
    let told: CardTaps

    var body: some View {
        VStack(spacing: 0) {
            (item.id == 1 ? red : Color.gray.opacity(0.2)).frame(height: 30)
            TextField("", text: .constant("abc")).frame(width: 50, height: 30)
            Button { told.ids.append(item.id) } label: { Color.gray.frame(width: 50, height: 40) }.buttonStyle(.plain)
        }
        .frame(width: 60, height: 100)
        .contentShape(.rect)
        .onTapGesture {}
        .contextMenu { Button("Menu of \(item.id)") {} }
    }
}

/// Tabs 30 high that do not scroll, the items of group 0, above a list of rows 40 high, those of group 1.
private struct StripAboveList: View {
    let model: ListModel, state: DragState<Int, Int>

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) { LazyReorderForEach(model.groups[0].items, in: 0) { LayoutCard(item: $0) } }
                .frame(maxWidth: .infinity, alignment: .leading)
                .lazyReorderListAxis(.horizontal)
            ScrollView {
                LazyVStack(spacing: 0) { LazyReorderForEach(model.groups[1].items, in: 1) { Color.white.frame(height: $0.height) } }
            }
            .scrollIndicators(.never)
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: [0, 1], showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state
        ))
    }
}

/// A card that says when the pointer comes over it.
private struct HoverCard: View {
    let item: Item
    let told: Clicked

    var body: some View {
        LayoutCard(item: item)
            .background(Color.gray.opacity(0.1))
            .onHover { told.hovers.append("\($0 ? "over" : "left") \(item.id)") }
    }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    struct HorizontalLayoutTests {
        /// Card 3 is 40 high between cards of 100 and 60. In a stack 100 high it stands at its top, in its middle or at
        /// its bottom. Red card 1 is held.
        @Test(arguments: [(VerticalAlignment.top, 150.0), (.center, 180.0), (.bottom, 210.0)])
        func theLineIsAsHighAsTheCardItIsAt(alignment: VerticalAlignment, top: CGFloat) async throws {
            let list = try await MouseDrivenLayout(heights: [100, 100, 100, 40, 60, 100], settings: StripSettings(alignment: alignment))
            defer { list.close() }
            let higherTop: CGFloat = alignment == .top ? 150 : alignment == .center ? 170 : 190
            try await list.hold(from: CGPoint(x: 98, y: 200), at: CGPoint(x: 250, y: 200))
            // After the low card, then before the higher one: the same gap.
            for (x, line) in [(250.0, CGRect(x: 267, y: top, width: 2, height: 40)), (280, CGRect(x: 267, y: higherTop, width: 2, height: 60))] {
                try await list.move(to: CGPoint(x: x, y: 200))
                #expect(list.state.drawnLine == line, "at \(x)")
                let painted = rows(of: .green, atX: 267, in: list.shownPicture)
                // Its round ends may be pale.
                #expect((Int(line.minY)...Int(line.minY) + 1).contains(painted.first ?? -1) && (Int(line.maxY) - 2...Int(line.maxY) - 1).contains(painted.last ?? -1), "\(painted) at \(x)")
            }
        }

        /// The pointer is in the room that the low card leaves in its stack, over or under it.
        @Test(arguments: [(VerticalAlignment.top, 230.0), (.center, 165.0), (.center, 235.0), (.bottom, 170.0)], [(220.0, 3), (250.0, 4)])
        func aCardIsDroppedAboveAndBelowALowCard(place: (alignment: VerticalAlignment, y: CGFloat), side: (x: CGFloat, nextItemID: Int)) async throws {
            let list = try await MouseDrivenLayout(heights: [100, 100, 100, 40, 60, 100], settings: StripSettings(alignment: place.alignment))
            defer { list.close() }
            let point = CGPoint(x: side.x, y: place.y)
            try await list.hold(from: CGPoint(x: 98, y: 200), at: point)
            #expect(list.state.drawnLine?.height == (side.nextItemID == 3 ? 40 : 40) && list.state.line != nil, "\(String(describing: list.state.drawnLine))")
            try await list.release(at: point)
            #expect(list.nextItemIDs == [side.nextItemID])
        }

        /// Whatever the height of the first card and of the highest, the list is as high as without the library, before and
        /// in the first picture after a drop that puts another card first.
        @Test(arguments: [[100, 40, 60, 40, 40], [40, 100, 60, 40, 40], [60, 40, 40, 100, 40]] as [[CGFloat]])
        func aListAsHighAsItsCardsIsAsHighAsWithoutTheLibrary(heights: [CGFloat]) async throws {
            let list = try await MouseDrivenLayout(heights: heights, settings: StripSettings(height: nil))
            defer { list.close() }
            let plain = try await PlainStrip(heights: heights)
            defer { plain.close() }
            // SwiftUI takes it from the first card.
            #expect(list.listHeight == plain.listHeight && list.listHeight == heights[0], "\(list.listHeight), without \(plain.listHeight)")
            // The first card goes after the third one.
            let y = list.listHeight / 2, point = CGPoint(x: 185, y: y)
            try await list.hold(from: CGPoint(x: 30, y: y), at: point)
            let picture = try list.firstPictureAfterRelease(at: point)
            #expect(list.itemIDs == [1, 2, 0, 3, 4])
            let listHeight = list.listHeight, redRows = rows(of: .red, atX: 30, in: picture)
            try await plain.apply(try #require(list.model.moves.last))
            #expect(listHeight == plain.listHeight, "\(listHeight), without \(plain.listHeight)")
            #expect(!redRows.isEmpty && redRows == rows(of: .red, atX: 30, in: plain.shownPicture), "\(redRows)")
        }

        /// Cards 40 high in a list as high as its cards. Card 1 is held beside card 3 while one of 100 comes, at the start
        /// or further on, and goes again.
        @Test(arguments: [0, 2]) func theLineFollowsWhenTheHighestCardComesOrGoesWhileACardIsHeld(index: Int) async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 40, count: 12), settings: StripSettings(height: nil))
            defer { list.close() }
            let point = CGPoint(x: 220, y: 20)
            try await list.hold(from: CGPoint(x: 98, y: 20), at: point)
            #expect(list.state.drawnLine == CGRect(x: 199, y: 0, width: 2, height: 40))
            let stage = try #require(list.state.overlay), picture = try #require(stage.shownPictureLayer)
            for isThere in [true, false] {
                if isThere { list.model.groups[0].items.insert(Item(id: 100, height: 100), at: index) } else { list.model.groups[0].items.remove(at: index) }
                try await list.window.wait("the list follows") { list.state.rowRecords[100] != nil || !isThere }
                // Card 3 is at 204 without the other one, and that one before it, so the pointer means its neighbor then.
                let top = (list.listHeight - 40) / 2
                #expect(list.state.drawnLine == CGRect(x: 199, y: top, width: 2, height: 40), "there \(isThere): \(String(describing: list.state.drawnLine)), list \(list.listHeight) high")
                #expect(list.state.heldItemID == 1 && stage.shownPictureLayer === picture)
                #expect(list.state.rowRecords[1]?.isDimmed == true)
            }
            try await list.release(at: point)
            #expect(list.nextItemIDs == [3] && list.itemIDs.prefix(4) == [0, 2, 1, 3])
        }

        /// Tabs in an `HStack`, with no scroll view. All of the container counts, also below the strip.
        @Test(arguments: [15.0, 200.0]) func aStripOfTabsThatDoesNotScrollTakesTheTab(y: CGFloat) async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 30, count: 4)) { model, state in
                VStack(spacing: 0) {
                    HStack(spacing: 8) { LazyReorderForEach(model.groups[0].items, in: 0) { LayoutCard(item: $0) } }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.white
                }
                .modifier(StripContainer(model: model, state: state))
                .tint(green)
            }
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 98, y: 15), at: CGPoint(x: 250, y: y))
            #expect(list.state.heldItemID == 1 && list.state.drawnLine == CGRect(x: 263, y: 0, width: 2, height: 30), "\(String(describing: list.state.drawnLine))")
            #expect(columns(of: .green, atHeight: 10, in: list.shownPicture) == [263, 264])
            // Near both ends of the strip, where a list would scroll.
            for x in [2.0, 298.0] {
                try await list.move(to: CGPoint(x: x, y: y))
                #expect(list.state.overlay?.edgeScroller.isRunning == false && list.state.overlay?.edgeScroller.currentList == nil && list.state.line != nil, "at \(x)")
            }
            try await list.move(to: CGPoint(x: 250, y: y))
            try await list.release(at: CGPoint(x: 250, y: y))
            #expect(list.itemIDs == [0, 2, 3, 1] && list.state.heldItemID == nil && list.state.line == nil)
        }

        /// In the detail of a split view the scroll view goes on under the sidebar, which here lies along the list.
        @Test func inTheDetailOfASplitViewTheListReachesItsStartAndEnd() throws {
            let split = SplitStripWindow()
            defer { split.close() }
            let seen = split.visibleArea
            #expect(split.list.contentInsets.left > 100 && split.offset == split.startOffset, "under the sidebar: \(split.list.contentInsets.left), \(split.offset)")
            // Cards that are seen are taken where they are.
            for id in 0..<3 {
                let card = split.card(id), point = CGPoint(x: card.minX + 20, y: card.midY)
                split.hold(from: point, at: CGPoint(x: point.x + 1, y: point.y))
                #expect(split.state.heldItemID == id, "\(id) at \(card)")
                split.cancelDrag()
            }
            // Held at the right edge the list goes to its very end.
            split.wait("the list stands")
            let first = split.card(1), start = CGPoint(x: first.minX + 20, y: first.midY)
            split.hold(from: start, at: CGPoint(x: seen.maxX - 3, y: start.y))
            split.runEdgeScroll()
            #expect(abs(split.offset - split.endOffset) < 1, "\(split.offset), end \(split.endOffset)")
            // And at the edge beside the sidebar back to its very start.
            split.hold(from: start, at: CGPoint(x: seen.minX + 3, y: start.y))
            split.runEdgeScroll()
            #expect(abs(split.offset - split.startOffset) < 1, "\(split.offset), start \(split.startOffset)")
            split.cancelDrag()
            split.wait("the list stands")
            // Scrolled, cards lie under the sidebar: none of them is taken there.
            split.scroll(to: split.startOffset + 408)
            let hidden = CGPoint(x: seen.minX - 40, y: seen.midY)
            #expect((0..<40).contains { split.card($0).contains(hidden) }, "a card lies under the sidebar")
            split.hold(from: hidden, at: CGPoint(x: seen.minX + 100, y: seen.midY))
            #expect(split.state.heldItemID == nil && split.state.line == nil, "\(String(describing: split.state.heldItemID))")
            split.cancelDrag()
            // And a drop at the start of the list, beside the sidebar, lands there.
            split.scroll(to: split.startOffset)
            let card = split.card(3), point = CGPoint(x: seen.minX + 5, y: seen.midY)
            split.hold(from: CGPoint(x: card.minX + 20, y: card.midY), at: point)
            #expect(split.state.drawnLine.map { abs($0.minX - seen.minX) < 0.6 } == true, "\(String(describing: split.state.drawnLine)), seen from \(seen.minX)")
            split.drop(at: point)
            #expect(split.model.groups[0].items.prefix(3).map(\.id) == [3, 0, 1])
        }

        /// With a list that runs downward below it, each keeps to the items the pointer is over.
        @Test func aStripOfTabsAboveAVerticalListTakesATabAndGivesItOne() async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 30, count: 4)) { model, state in
                model.groups.append(ItemGroup(id: 1, items: (10..<14).map { Item(id: $0) }))
                return StripAboveList(model: model, state: state)
            }
            defer { list.close() }
            var ids: [[Int]] { list.model.groups.map { $0.items.map(\.id) } }
            // Tab 1 goes after tab 3.
            try await list.hold(from: CGPoint(x: 98, y: 15), at: CGPoint(x: 250, y: 15))
            #expect(list.state.drawnLine == CGRect(x: 263, y: 0, width: 2, height: 30), "\(String(describing: list.state.drawnLine))")
            try await list.release(at: CGPoint(x: 250, y: 15))
            try await list.window.waitUntilStill()
            #expect(ids == [[0, 2, 3, 1], [10, 11, 12, 13]], "\(ids)")
            // Tab 0 goes into the list, after its second row.
            try await list.hold(from: CGPoint(x: 30, y: 15), at: CGPoint(x: 100, y: 100))
            #expect(list.state.drawnLine == CGRect(x: 0, y: 109, width: 300, height: 2), "\(String(describing: list.state.drawnLine))")
            try await list.release(at: CGPoint(x: 100, y: 100))
            #expect(ids == [[2, 3, 1], [10, 11, 0, 12, 13]], "\(ids)")
        }

        /// A scale of half, around the container or around the list in it: cards 30 wide and 50 high are drawn. With 10
        /// between them the line is drawn on whole pixels.
        @Test(arguments: [true, false]) func aScaledListTakesTheCardWhereItIsDrawn(isContainerScaled: Bool) async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 12)) { model, state in
                let strip = ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) { LazyReorderForEach(model.groups[0].items, in: 0) { LayoutCard(item: $0) } }
                }
                .scrollIndicators(.never)
                .frame(height: 100)
                Group {
                    if isContainerScaled {
                        strip.frame(maxHeight: .infinity, alignment: .top).modifier(StripContainer(model: model, state: state)).scaleEffect(0.5, anchor: .topLeading)
                    } else {
                        strip.scaleEffect(0.5, anchor: .topLeading).frame(maxHeight: .infinity, alignment: .top).modifier(StripContainer(model: model, state: state))
                    }
                }
                .tint(green)
            }
            defer { list.close() }
            // Card 1 is drawn from 35 to 65, card 3 from 105 to 135.
            let point = CGPoint(x: 127, y: 25)
            try await list.hold(from: CGPoint(x: 50, y: 25), at: point)
            #expect(list.state.heldItemID == 1)
            // In the points of the container, which a scale around it does not know of.
            let scale: CGFloat = isContainerScaled ? 1 : 0.5
            #expect(list.state.drawnLine == CGRect(x: 275 * scale - 1, y: 0, width: 2, height: 100 * scale), "\(String(describing: list.state.drawnLine))")
            // Seen between 137 and 138 either way.
            #expect(columns(of: .green, atHeight: 10, in: list.shownPicture) == [137])
            try await list.release(at: point)
            #expect(list.nextItemIDs == [4] && list.itemIDs.prefix(5) == [0, 2, 3, 1, 4])
        }

        /// Cards 60 wide with 8 between them, red card 2 and held card 0. The pointer stands on the screen while the window
        /// gets narrower or wider, from its right or from its left side, or the card is taken after that.
        @Test(arguments: [
            (LayoutDirection.leftToRight, 220.0, false, 160.0), (.leftToRight, 380, false, 160), (.leftToRight, 220, true, 160), (.leftToRight, 380, true, 160),
            (.rightToLeft, 220, false, 120), (.rightToLeft, 380, false, 120), (.rightToLeft, 220, true, 120), (.rightToLeft, 380, true, 120),
        ] as [(LayoutDirection, CGFloat, Bool, CGFloat)], [true, false])
        func theLineIsRightAfterTheWindowChangesItsWidth(window: (direction: LayoutDirection, width: CGFloat, fromLeft: Bool, x: CGFloat), isHeld: Bool) async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 40)) { model, state in
                Strip(model: model, state: state, settings: StripSettings(direction: window.direction)) { card in
                    (card.id == 2 ? red : Color.white).frame(width: 60, height: card.height)
                }
            }
            defer { list.close() }
            let isRightToLeft = window.direction == .rightToLeft
            // Where card 0 is taken, and the pointer: the same places on the screen, so others in the window.
            let shift = window.fromLeft ? window.width - 300 : 0
            var start = CGPoint(x: isRightToLeft ? 270 : 30, y: 200), point = CGPoint(x: window.x, y: 240)
            if isHeld {
                try await list.hold(from: start, at: point)
                #expect(list.state.heldItemID == 0 && list.state.line != nil)
                try await list.resize(toWidth: window.width, fromLeft: window.fromLeft)
                point.x += shift
            } else {
                try await list.resize(toWidth: window.width, fromLeft: window.fromLeft)
                // Card 0 is at the start of the list, which is at the right from right to left.
                start.x = isRightToLeft ? window.width - 30 : 30
                point.x += shift
                try await list.hold(from: start, at: point)
            }
            // What is painted says where the cards are: red card 2, above the picture.
            let painted = columns(of: .red, atHeight: 160, in: list.shownPicture)
            let redStart = CGFloat(try #require(painted.first))
            #expect(painted.count == 60, "\(painted)")
            let places = (0..<8).map { redStart + CGFloat(isRightToLeft ? 2 - $0 : $0 - 2) * 68 }
            let under = try #require(places.firstIndex { ($0 - 4 ... $0 + 64).contains(point.x) }, "a card is under \(point.x): \(places)")
            let isOnRightHalf = point.x >= places[under] + 30
            let isBefore = isRightToLeft ? isOnRightHalf : !isOnRightHalf
            let line = try #require(list.state.drawnLine)
            #expect(line.midX == places[under] + (isOnRightHalf ? 64 : -4) && line.minY == 150 && line.height == 100, "\(line), card \(under) of \(places)")
            try await list.release(at: point)
            let next = isBefore ? under : under + 1
            #expect(list.nextItemIDs == (next == 0 || next == 1 ? [] : [next]), "\(list.nextItemIDs), card \(under)")
        }

        /// A short list from right to left stands at the right, where SwiftUI says its rows are seen elsewhere.
        @Test(arguments: [220.0, 380.0]) func aShortListFromRightToLeftTakesTheCardAfterTheWindowChangesItsWidth(width: CGFloat) async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 3), settings: StripSettings(direction: .rightToLeft))
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 270, y: 200), at: CGPoint(x: 130, y: 240))
            try await list.release(at: CGPoint(x: 130, y: 240))
            try await list.resize(toWidth: width, fromLeft: false)
            // The items are now 1, 2, 0, from the right on. The one at the right end is taken to the left end.
            #expect(list.itemIDs == [1, 2, 0])
            let point = CGPoint(x: width - 190, y: 240)
            try await list.hold(from: CGPoint(x: width - 30, y: 200), at: point)
            #expect(list.state.heldItemID == 1)
            #expect(list.state.drawnLine?.midX == width - 196, "\(String(describing: list.state.drawnLine))")
            try await list.release(at: point)
            #expect(list.itemIDs == [2, 0, 1])
        }

        /// What the list from right to left got wider by lies at its right: a card held there is over the list, not outside.
        @Test func aHeldCardIsDroppedWhereAListFromRightToLeftGotWider() async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 40), settings: StripSettings(direction: .rightToLeft))
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 134, y: 200), at: CGPoint(x: 120, y: 240))
            #expect(list.state.heldItemID == 2)
            try await list.resize(toWidth: 380, fromLeft: false)
            // Card 0 is at 320 now: on its left half, past where the list ended before.
            let point = CGPoint(x: 330, y: 240)
            try await list.move(to: point)
            #expect(list.state.drawnLine?.midX == 316, "\(String(describing: list.state.drawnLine))")
            try await list.release(at: point)
            #expect(list.nextItemIDs == [1] && list.itemIDs.prefix(3) == [0, 2, 1], "\(list.nextItemIDs)")
        }

        /// A window that is dragged narrower gets so a point at a time.
        @Test func aListFromRightToLeftNarrowedPointByPointStillTakesItsFirstCard() async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 40), settings: StripSettings(direction: .rightToLeft))
            defer { list.close() }
            for width in stride(from: 299.0, through: 260, by: -1) { try await list.resize(toWidth: width, fromLeft: false) }
            // Card 0 is at the start, at the right from 200 on, and card 2 from 64 on: taken after card 2.
            let point = CGPoint(x: 70, y: 240)
            try await list.hold(from: CGPoint(x: 230, y: 200), at: point)
            #expect(list.state.heldItemID == 0)
            #expect(list.state.drawnLine?.midX == 60, "\(String(describing: list.state.drawnLine))")
            try await list.release(at: point)
            #expect(list.nextItemIDs == [3], "\(list.nextItemIDs)")
        }

        /// A list that takes half of the window gets narrower by half a point as the window does by one.
        @Test func aListFromRightToLeftNarrowedByHalfPointsStillTakesItsFirstCard() async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 40)) { model, state in
                HStack(spacing: 0) {
                    Strip(model: model, state: state, settings: StripSettings(direction: .rightToLeft)) { LayoutCard(item: $0) }
                    Color.white
                }
            }
            defer { list.close() }
            // 150 wide at first, 130 in the end. The list is not as wide as the window, so not what is waited for.
            let window = try #require(list.window.host.window)
            for width in stride(from: 299.0, through: 260, by: -1) {
                window.setContentSize(CGSize(width: width, height: 400))
                try await list.window.wait("the list is \(width / 2) wide") { list.state.containerBounds?.width == width / 2 }
            }
            let shown = try #require(scrollViews(in: list.window.host).first)
            #expect(abs(shown.contentView.bounds.maxX - (shown.documentView?.frame.width ?? 0)) < 0.25, "\(shown.contentView.bounds)")
            // Card 0 is at the start, at the right from 70 on: taken after card 1.
            let point = CGPoint(x: 20, y: 240)
            try await list.hold(from: CGPoint(x: 100, y: 200), at: point)
            #expect(list.state.heldItemID == 0)
            try await list.release(at: point)
            #expect(list.nextItemIDs == [2], "\(list.nextItemIDs)")
        }

        @Test func aListFromRightToLeftThatGotWiderScrollsAtItsLeftEdgeWhileACardIsHeld() async throws {
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 40), settings: StripSettings(direction: .rightToLeft))
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 134, y: 200), at: CGPoint(x: 120, y: 240))
            try await list.resize(toWidth: 380, fromLeft: false)
            // Left of where the list ended before.
            try await list.move(to: CGPoint(x: 5, y: 200))
            #expect(list.state.overlay?.edgeScroller.isRunning == true && list.state.line != nil)
            list.state.cancel()
        }

        /// A press on the button or in the field of card 1 is theirs; a drag from there moves nothing.
        @Test(arguments: [45.0, 80.0]) func aControlInACardKeepsItsPress(y: CGFloat) async throws {
            let told = CardTaps()
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 12)) { model, state in
                Strip(model: model, state: state, settings: StripSettings(height: nil)) { ControlCard(item: $0, told: told) }
            }
            defer { list.close() }
            #expect(try list.window.isField(at: CGPoint(x: 98, y: 45)) && list.window.menu(at: CGPoint(x: 98, y: 15)) == ["Menu of 1"])
            try await list.hold(from: CGPoint(x: 98, y: y), at: CGPoint(x: 250, y: y))
            #expect(list.state.heldItemID == nil && list.state.line == nil)
            try await list.release(at: CGPoint(x: 250, y: y))
            #expect(list.model.moves.isEmpty && told.ids.isEmpty)
            // The button is clicked, and the card is taken beside them.
            try await list.window.click(CGPoint(x: 98, y: 80))
            try await list.window.wait("the button counts", until: { told.ids == [1] })
            try await list.hold(from: CGPoint(x: 98, y: 15), at: CGPoint(x: 250, y: 15))
            #expect(list.state.heldItemID == 1)
            try await list.release(at: CGPoint(x: 250, y: 15))
            #expect(list.nextItemIDs == [4] && told.ids == [1])
        }

        /// The card with the field stays where it is, then goes to another place itself.
        @Test func aFieldInACardKeepsTheFocusAfterADrop() async throws {
            let focusLock = try await KeyboardFocusLock.acquire()
            defer { focusLock.release() }
            let told = CardTaps()
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 12)) { model, state in
                Strip(model: model, state: state, settings: StripSettings(height: nil)) { ControlCard(item: $0, told: told) }
            }
            defer { list.close() }
            var editor: NSTextView? { list.window.host.window?.firstResponder as? NSTextView }
            try await list.window.click(CGPoint(x: 234, y: 45))
            try await list.window.wait("the field of card 3 has the keyboard", until: { editor != nil })
            let field = try #require(editor?.delegate as? NSView)
            for (start, end) in [(98.0, 250.0), (166.0, 10.0)] {
                let moveCount = list.model.moves.count
                try await list.hold(from: CGPoint(x: start, y: 15), at: CGPoint(x: end, y: 15))
                try await list.release(at: CGPoint(x: end, y: 15))
                try await list.window.wait("the move is made", until: { list.model.moves.count == moveCount + 1 })
                #expect(editor?.delegate as? NSView === field, "after the drop from \(start)")
            }
            #expect(list.itemIDs.prefix(4) == [3, 0, 2, 1])
        }

        @Test func noOtherCardIsHoveredWhileOneIsHeld() async throws {
            let told = Clicked()
            let list = try await MouseDrivenLayout(heights: Array(repeating: 100, count: 12)) { model, state in
                Strip(model: model, state: state, settings: StripSettings(height: nil)) { HoverCard(item: $0, told: told) }
            }
            defer { list.close() }
            do {
                // The first hover of a new window is sent once more in each turn, as long as the pointer may be hidden.
                try await list.window.wait("card 3 is hovered") {
                    try? list.hover(at: CGPoint(x: 234, y: 50))
                    return told.hovers.last == "over 3"
                }
            }
            guard told.hovers.last == "over 3" else {
                withKnownIssue("The test could not begin: the pointer is hidden, and SwiftUI tells no hover then") { Issue.record("no hover") }
                return
            }
            try list.hover(at: CGPoint(x: 98, y: 50))
            try await list.window.wait("card 1 is hovered", until: { told.hovers.last == "over 1" })
            #expect(list.window.host.trackingAreas.allSatisfy { !$0.options.contains(.enabledDuringMouseDrag) })
            told.hovers = []
            try await list.window.send(.leftMouseDown, CGPoint(x: 98, y: 50))
            for x in [110.0, 170, 240, 280] { try await list.move(to: CGPoint(x: x, y: 50)) }
            #expect(list.state.heldItemID == 1 && told.hovers.allSatisfy { $0.hasSuffix(" 1") }, "\(told.hovers)")
            try await list.release(at: CGPoint(x: 280, y: 50))
            #expect(list.nextItemIDs == [4])
        }
    }
}

/// The same strip with no library, in a window of its own.
private struct PlainStrip {
    let model: ListModel
    private let window: NSWindow, host: NSHostingView<Strip<LayoutCard>>

    init(heights: [CGFloat]) async throws {
        model = ListModel([ItemGroup(id: 0, items: heights.enumerated().map { Item(id: $0, height: $1) })])
        host = NSHostingView(rootView: Strip(model: model, state: DragState(), settings: StripSettings(height: nil, usesLibrary: false)) { LayoutCard(item: $0) })
        host.sizingOptions = []
        window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        try await waitUntilStill()
    }

    var listHeight: CGFloat { scrollViews(in: host).first?.frame.height ?? 0 }
    var shownPicture: NSBitmapImageRep { picture(of: host) }

    private func waitUntilStill() async throws {
        try await sleepUntil("the cards are there", stillTurns: 10, snapshot: { listHeight }, condition: { listHeight > 0 }, turn: host.layoutSubtreeIfNeeded)
    }

    func apply(_ move: LazyReorderMove<Int, Int>) async throws {
        move.apply(to: &model.groups, items: \.items)
        try await waitUntilStill()
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }
}
