import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private let green = Color(red: 0, green: 1, blue: 0), red = Color(red: 1, green: 0, blue: 0), blue = Color(red: 0, green: 0, blue: 1)

/// What the app says and what it is told.
private final class PageApp {
    var refusingGroups: Set<Int> = []
    var allowsMove: ((Item, LazyReorderMove<Int, Int>) -> Bool)?
    var askedMoves: [MoveEnd<Int, Int>] = []
    /// By item: the edges a view in its card or row was told the line is at.
    var verticalEdges: [Int: VerticalEdge] = [:]
    var horizontalEdges: [Int: HorizontalEdge] = [:]
    /// By group: whether it is targeted and takes the held item.
    var targeted: [Int: Bool] = [:]
    var lines: [LazyReorderDropLineState<Int>] = []
}

/// What the app can change of its page while a test runs.
@Observable private final class PageShape {
    /// The tray is shown as a second list that runs downward, as in a narrow window.
    var isTrayVertical = false
}

private struct PageSettings {
    /// The groups of the tray and of the list below it.
    var tray: [Int]
    var list: [Int]
    /// The groups that are closed: each group then has a heading.
    var closed: Set<Int>?
    var hasTrayHeadings = true
    /// Long enough that no group opens in a test that does not wait for it.
    var opensGroupAfter = Duration.seconds(30)
    var asksApp = false
    var isTrayAsHighAsCards = false
    /// Room at the sides of the tray that its cards don't say they are seen in.
    var trayMargin: CGFloat = 0
    /// The tray lies in the safe area of the list, which so reaches over it and the room below it.
    var isTrayInInset = false
    var reads = false
    var hasOwnLine = false
    var showsDropPulse = false
    var layoutDirection = LayoutDirection.leftToRight
    var red: Set<Int> = [1]
    var locked: Set<Int> = []
}

/// What is told of the row or card it is in.
private struct EdgeReader: View {
    let id: Int
    let app: PageApp

    var body: some View {
        LazyReorderRowReader { row in
            let _ = app.verticalEdges[id] = row.dropLineEdge
            let _ = app.horizontalEdges[id] = row.dropLineHorizontalEdge
            Color.clear
        }
        .allowsHitTesting(false)
    }
}

/// 60 wide and 100 high, red where its item is marked.
private struct PageCard: View {
    let item: Item
    let app: PageApp
    let reads: Bool

    var body: some View {
        (item.hasField ? red : Color.white)
            .frame(width: 60, height: 100)
            .overlay { if reads { EdgeReader(id: item.id, app: app) } }
    }
}

/// 40 high and as wide as the list, a view of another type than a card.
private struct PageRow: View {
    let item: Item
    let app: PageApp
    let reads: Bool

    var body: some View {
        ZStack { item.hasField ? red : Color.white }
            .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40)
            .overlay { if reads { EdgeReader(id: item.id, app: app) } }
    }
}

/// A tray of cards from left to right, 120 high or as high as its cards, over a list of rows that fills the rest, with 20
/// between them: the tray from 0 to 120 and the list from 140 to 400. Cards have 8 between them. With headings, one of a
/// card's group is 36 wide, one of a row's 36 high.
private struct Page: View {
    let model: ListModel
    let state: DragState<Int, Int>
    let app: PageApp
    let shape: PageShape
    let settings: PageSettings

    var body: some View {
        Group {
            if settings.isTrayInInset {
                list.safeAreaInset(edge: .top, spacing: 20) { tray }
            } else {
                VStack(spacing: 20) {
                    Group {
                        if shape.isTrayVertical { verticalTray } else { tray }
                    }
                    list
                }
            }
        }
        .modifier(PageContainer(model: model, state: state, app: app, settings: settings))
        .tint(green)
        .environment(\.layoutDirection, settings.layoutDirection)
    }

    private var tray: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(groups(settings.tray)) { group in
                    if let closed = settings.closed, settings.hasTrayHeadings {
                        LazyReorderHeading(of: group.id) { blue.frame(width: 36, height: 100) }
                            .lazyReorderHeadingBehavior(opensGroupAfter: settings.opensGroupAfter, closesGroup: .whenDragEnds)
                        cards(group, isOpen: !closed.contains(group.id))
                    } else {
                        cards(group, isOpen: nil)
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .contentMargins(.horizontal, settings.trayMargin)
        .frame(height: settings.isTrayAsHighAsCards ? nil : 120)
        .fixedSize(horizontal: false, vertical: settings.isTrayAsHighAsCards)
        .background {
            if settings.reads { readers(settings.tray) }
        }
        .lazyReorderListAxis(.horizontal)
    }

    private var verticalTray: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(groups(settings.tray)) { group in
                    LazyReorderForEach(group.items, in: group.id) { PageRow(item: $0, app: app, reads: settings.reads) }
                }
            }
        }
        .scrollIndicators(.never)
        .frame(height: 120)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(groups(settings.list)) { group in
                    if let closed = settings.closed {
                        LazyReorderHeading(of: group.id) { blue.frame(maxWidth: .infinity).frame(height: 36) }
                            .lazyReorderHeadingBehavior(opensGroupAfter: settings.opensGroupAfter, closesGroup: .whenDragEnds)
                        rows(group, isOpen: !closed.contains(group.id))
                    } else {
                        rows(group, isOpen: nil)
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .background {
            if settings.reads { readers(settings.list) }
        }
    }

    private func groups(_ ids: [Int]) -> [ItemGroup] { ids.compactMap { id in model.groups.first { $0.id == id } } }

    private func cards(_ group: ItemGroup, isOpen: Bool?) -> some View {
        LazyReorderForEach(
            group.items, in: group.id, isOpen: isOpen, canDrag: { !settings.locked.contains($0.id) }, acceptsDrop: { _ in !app.refusingGroups.contains(group.id) }
        ) { PageCard(item: $0, app: app, reads: settings.reads) }
    }

    private func rows(_ group: ItemGroup, isOpen: Bool?) -> some View {
        LazyReorderForEach(
            group.items, in: group.id, isOpen: isOpen, canDrag: { !settings.locked.contains($0.id) }, acceptsDrop: { _ in !app.refusingGroups.contains(group.id) }
        ) { PageRow(item: $0, app: app, reads: settings.reads) }
    }

    private func readers(_ ids: [Int]) -> some View {
        ForEach(ids, id: \.self) { id in
            LazyReorderGroupReader(of: id) { group in
                let _ = app.targeted[id] = group.isTargeted && group.acceptsHeldItem
                Color.clear
            }
        }
    }
}

private struct PageContainer: ViewModifier {
    let model: ListModel
    let state: DragState<Int, Int>
    let app: PageApp
    let settings: PageSettings

    func body(content: Content) -> some View {
        if settings.hasOwnLine {
            content.modifier(ReorderContainerWithDropLine<Item, Int, EmptyView, AnyView>(state: state, dropLine: { line in
                app.lines.append(line)
                return AnyView(red.frame(width: 10, height: 10))
            }, container: { container($0, appDrawsLine: true) }))
        } else {
            content.modifier(container(state, appDrawsLine: false))
        }
    }

    private func container(_ state: DragState<Int, Int>, appDrawsLine: Bool) -> ReorderContainer<Item, Int, EmptyView> {
        ReorderContainer(
            groupIDs: model.groups.map(\.id), showsDropPulse: settings.showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) },
            allowsMove: settings.asksApp ? { [app] item, move in app.allowsMove?(item, move) ?? true } : nil, preview: nil, state: state, onDragChange: { model.noteDragChange($0) }, appDrawsLine: appDrawsLine
        )
    }
}

/// A page in a window of 300 by 400 that lies beside every screen, with mouse events.
private struct MouseDrivenPage {
    let model: ListModel
    let app: PageApp
    let shape: PageShape
    let settings: PageSettings
    let window: MouseDrivenWindow
    var state: DragState<Int, Int> { window.state }

    /// - Parameters:
    ///   - tray: the items of each group of the tray.
    ///   - list: those of each group of the list. The groups are numbered through, from 0.
    init(_ tray: [[Int]], _ list: [[Int]], app: PageApp = PageApp(), change: (inout PageSettings) -> Void = { _ in }) async throws {
        let all = tray + list
        var settings = PageSettings(tray: Array(tray.indices), list: Array(tray.count ..< all.count))
        change(&settings)
        let red = settings.red
        let model = ListModel(all.enumerated().map { id, items in ItemGroup(id: id, items: items.map { Item(id: $0, hasField: red.contains($0)) }) })
        let state = DragState<Int, Int>(), shape = PageShape(), made = settings
        self.model = model
        self.app = app
        self.shape = shape
        self.settings = made
        window = MouseDrivenWindow(state) { Page(model: model, state: state, app: app, shape: shape, settings: made) }
        try await window.waitUntilStill()
    }

    var order: [[Int]] { model.groups.map { $0.items.map(\.id) } }
    var moves: [MoveEnd<Int, Int>] { model.moves.map(MoveEnd.init) }

    func hold(from start: CGPoint, at point: CGPoint) async throws {
        try await window.send(.leftMouseDown, start)
        try await window.send(.leftMouseDragged, point)
        try await window.send(.leftMouseDragged, point)
    }

    func move(to point: CGPoint) async throws { try await window.send(.leftMouseDragged, point) }
    func release(at point: CGPoint) async throws { try await window.send(.leftMouseUp, point) }

    /// Sends an event and gives way to nothing: for a list that may scroll by itself from then on.
    func post(_ type: NSEvent.EventType, _ point: CGPoint) throws {
        NSApplication.shared.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.host.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )).withItsButton())
    }

    func turn() {
        window.host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
        window.host.layoutSubtreeIfNeeded()
    }

    /// Lets go, and gives the first picture with the new order: after one turn, as after an event.
    func firstPictureAfterRelease(at point: CGPoint) throws -> NSBitmapImageRep {
        let moveCount = model.moves.count
        try post(.leftMouseUp, point)
        window.host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0, false)
        window.host.layoutSubtreeIfNeeded()
        turnUntil("the drag is over", snapshot: { model.moves.count }, condition: { state.heldItemID == nil && state.groupsOpenedByDrag.isEmpty }, turn: turn)
        #expect(model.moves.count == moveCount + 1, "the app is told of the move at the release")
        return picture()
    }

    func picture() -> NSBitmapImageRep { HiddenWindowList.renderedImage(of: window.host) }

    func columns(of paint: HiddenWindowList.PixelColor, atHeight y: Int, of picture: NSBitmapImageRep? = nil) -> [Int] {
        let picture = picture ?? self.picture()
        return (0..<300).filter { HiddenWindowList.color(x: $0, y: y, of: picture) == paint }
    }

    func rows(of paint: HiddenWindowList.PixelColor, atX x: Int, of picture: NSBitmapImageRep? = nil) -> [Int] {
        let picture = picture ?? self.picture()
        return (0..<400).filter { HiddenWindowList.color(x: x, y: $0, of: picture) == paint }
    }

    /// The tray first.
    var scrollViews: [NSScrollView] {
        func all(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(all) }
        return all(in: window.host).sorted { $0.convert($0.bounds, to: nil).maxY > $1.convert($1.bounds, to: nil).maxY }
    }

    var offsets: [CGFloat] { [scrollViews[0].contentView.bounds.minX, scrollViews[1].contentView.bounds.minY] }

    /// As a turn of the wheel moves it: the tray across, the list downward.
    func scroll(_ list: Int, to offset: CGFloat) async throws {
        let view = scrollViews[list]
        view.contentView.scroll(to: list == 0 ? CGPoint(x: offset, y: 0) : CGPoint(x: 0, y: offset))
        view.reflectScrolledClipView(view.contentView)
        try await window.waitUntilStill()
    }

    /// Where a card or a row stands on screen, as the library knows it.
    func item(_ id: Int) -> CGRect? {
        guard let row = state.rowRecords[id]?.row else { return nil }
        let isCard = settings.tray.contains(row.group) && !shape.isTrayVertical
        return isCard ? ListDirection(.horizontal, in: settings.layoutDirection).fromListSpace(row.frame) : row.frame
    }

    func close() { window.close() }
}

/// An empty group or an empty list of the other axis: what is pressed, where it is let go, what is painted, and the order.
private struct EmptyDrop: Sendable, CustomTestStringConvertible {
    let tray, list: [[Int]]
    let pressedAt, releasedAt: CGPoint
    let area: CGRect
    let after: [[Int]]
    /// Where the column 5 right of the start of `area` is red afterwards.
    let redRows: Range<Int>
    var testDescription: String { "\(tray) over \(list) let go at \(releasedAt)" }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    @Suite struct MixedListAxesTests {
        private let pressOnFirstCard = CGPoint(x: 30, y: 60)

        @Test func aCardGoesToTheListOfRowsAndBack() async throws {
            let page = try await MouseDrivenPage([[1, 2, 3]], [[11, 12, 13]])
            defer { page.close() }
            try await page.hold(from: pressOnFirstCard, at: CGPoint(x: 150, y: 150))
            #expect(page.state.drawnLine == CGRect(x: 0, y: 140, width: 300, height: 2), "before row 11: \(page.state.drawnLine as Any)")
            try await page.move(to: CGPoint(x: 150, y: 170))
            #expect(page.state.drawnLine == CGRect(x: 0, y: 179, width: 300, height: 2), "its lower half: \(page.state.drawnLine as Any)")
            #expect(page.rows(of: .green, atX: 280) == [179, 180] && page.columns(of: .dimmedRed, atHeight: 60) == Array(0..<60))
            // The picture is the card, whole, held where it was taken: 30 from its left and 50 from its top.
            #expect(page.columns(of: .red, atHeight: 150) == Array(120..<180) && page.rows(of: .red, atX: 150).first == 120, "\(page.columns(of: .red, atHeight: 150))")
            var picture = try page.firstPictureAfterRelease(at: CGPoint(x: 150, y: 170))
            #expect(page.order == [[2, 3], [11, 1, 12, 13]] && page.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: 12)])
            #expect(page.rows(of: .red, atX: 280, of: picture) == Array(180..<220) && page.columns(of: .red, atHeight: 60, of: picture).isEmpty)
            #expect(page.state.line == nil && page.state.overlay?.shownPictureLayer == nil && page.rows(of: .green, atX: 280, of: picture).isEmpty)
            try await page.window.waitUntilStill()
            // Back, into the tray before card 3: its left half. The cards are at 0 and 68 now.
            try await page.hold(from: CGPoint(x: 150, y: 200), at: CGPoint(x: 80, y: 60))
            #expect(page.state.drawnLine == CGRect(x: 63, y: 10, width: 2, height: 100), "\(page.state.drawnLine as Any)")
            #expect(page.columns(of: .green, atHeight: 60) == [63, 64])
            picture = try page.firstPictureAfterRelease(at: CGPoint(x: 80, y: 60))
            #expect(page.order == [[2, 1, 3], [11, 12, 13]] && page.columns(of: .red, atHeight: 60, of: picture) == Array(68..<128))
            #expect(page.rows(of: .red, atX: 280, of: picture).isEmpty)
            await page.state.itemsSideBySideCheck?.value
            #expect(!page.state.hasWarnedOfOtherRowType && !page.state.hasWarnedOfItemsSideBySide)
        }

        @Test(arguments: [
            // The tray has no card, then the list no row.
            EmptyDrop(tray: [[]], list: [[1, 2]], pressedAt: CGPoint(x: 150, y: 160), releasedAt: CGPoint(x: 200, y: 60), area: CGRect(x: 0, y: 0, width: 300, height: 120), after: [[1], [2]], redRows: 10 ..< 110),
            EmptyDrop(tray: [[1, 2]], list: [[]], pressedAt: CGPoint(x: 30, y: 60), releasedAt: CGPoint(x: 150, y: 300), area: CGRect(x: 0, y: 140, width: 300, height: 260), after: [[2], [1]], redRows: 140 ..< 180),
            // An empty group beside a full one.
            EmptyDrop(tray: [[2], []], list: [[1]], pressedAt: CGPoint(x: 150, y: 160), releasedAt: CGPoint(x: 80, y: 60), area: CGRect(x: 68, y: 0, width: 32, height: 120), after: [[2], [1], []], redRows: 10 ..< 110),
            EmptyDrop(tray: [[1, 2]], list: [[11], []], pressedAt: CGPoint(x: 30, y: 60), releasedAt: CGPoint(x: 150, y: 190), area: CGRect(x: 0, y: 180, width: 300, height: 32), after: [[2], [11], [1]], redRows: 180 ..< 220),
        ]) fileprivate func anEmptyListOfTheOtherAxisTakesTheItem(way: EmptyDrop) async throws {
            let page = try await MouseDrivenPage(way.tray, way.list)
            defer { page.close() }
            try await page.hold(from: way.pressedAt, at: way.releasedAt)
            #expect(page.state.heldItemID == 1 && page.state.highlight == way.area && page.state.line == nil, "\(page.state.highlight as Any) \(page.state.line as Any)")
            let picture = try page.firstPictureAfterRelease(at: way.releasedAt)
            let red = page.rows(of: .red, atX: Int(way.area.minX) + 5, of: picture)
            #expect(page.order == way.after && page.state.highlight == nil && red == Array(way.redRows), "\(red)")
            #expect(!page.state.hasWarnedOfOtherRowType, "a card and a row are two types of view")
        }

        @Test func theHeadingOfAClosedGroupOfTheOtherAxisTakesTheItem() async throws {
            let page = try await MouseDrivenPage([[1, 2], [3]], [[11], [12]]) { $0.closed = [1, 3]; $0.red = [1, 11]; $0.showsDropPulse = true }
            defer { page.close() }
            let stage = try #require(page.state.overlay)
            func pulse(_ count: Int) async throws -> (row: CGRect, area: CGRect) {
                try await sleepUntil("the pulse around the heading", snapshot: { stage.startedPulses.count }, condition: { stage.startedPulses.count == count })
                return (stage.startedPulses[count - 1].row, stage.startedPulses[count - 1].area)
            }
            // The headings of the tray at 0 and at 180, those of the list at 140 and 216.
            try await page.hold(from: CGPoint(x: 150, y: 196), at: CGPoint(x: 198, y: 60))
            #expect(page.state.highlight == CGRect(x: 180, y: 10, width: 36, height: 100) && page.state.line == nil, "\(page.state.highlight as Any)")
            var picture = try page.firstPictureAfterRelease(at: CGPoint(x: 198, y: 60))
            #expect(page.order == [[1, 2], [3, 11], [], [12]] && page.model.moves.last?.wasDroppedOnHeading == true)
            // Row 11 was red, and is in a closed group now.
            #expect(page.rows(of: .red, atX: 280, of: picture).isEmpty, "\(page.rows(of: .red, atX: 280, of: picture))")
            let inTray = try await pulse(1)
            // Right of the heading at the start of the tray, which lies over what is there.
            #expect(inTray.row == CGRect(x: 180, y: 10, width: 36, height: 100) && inTray.area == CGRect(x: 36, y: 0, width: 264, height: 120), "\(inTray)")
            try await page.window.waitUntilStill()
            // Card 1 onto the heading of the closed group of the list, now at 176.
            try await page.hold(from: CGPoint(x: 70, y: 60), at: CGPoint(x: 150, y: 194))
            #expect(page.state.highlight == CGRect(x: 0, y: 176, width: 300, height: 36) && page.state.line == nil, "\(page.state.highlight as Any)")
            picture = try page.firstPictureAfterRelease(at: CGPoint(x: 150, y: 194))
            #expect(page.order == [[2], [3, 11], [], [12, 1]] && page.model.moves.last?.wasDroppedOnHeading == true)
            #expect(page.columns(of: .red, atHeight: 60, of: picture).isEmpty && page.rows(of: .red, atX: 150, of: picture).isEmpty)
            let inList = try await pulse(2)
            #expect(inList.row == CGRect(x: 0, y: 176, width: 300, height: 36) && inList.area == CGRect(x: 0, y: 176, width: 300, height: 224), "\(inList)")
        }

        @Test func theLineTurnsAtOnceBetweenTheLists() async throws {
            let page = try await MouseDrivenPage([[1, 2, 3]], [[11, 12]]) { $0.hasOwnLine = true; $0.red = [] }
            defer { page.close() }
            try await page.hold(from: pressOnFirstCard, at: CGPoint(x: 70, y: 60))
            /// Where the app's line is seen, a square of 10: across and down.
            func ownLine() -> (x: [Int], y: [Int]) {
                let picture = page.picture()
                let x = (0..<300).filter { x in (0..<400).contains { HiddenWindowList.color(x: x, y: $0, of: picture) == .red } }
                let y = (0..<400).filter { y in (0..<300).contains { HiddenWindowList.color(x: $0, y: y, of: picture) == .red } }
                return (x, y)
            }
            #expect(page.state.drawnLine == CGRect(x: 63, y: 10, width: 2, height: 100) && page.app.lines.last?.length == 100)
            // At the top of the line, across its middle.
            #expect(ownLine().x == Array(59..<69) && ownLine().y == Array(10..<20), "\(ownLine())")
            for (point, line, across, down) in [
                (CGPoint(x: 150, y: 190), CGRect(x: 0, y: 179, width: 300, height: 2), 0..<10, 175..<185),
                (CGPoint(x: 70, y: 60), CGRect(x: 63, y: 10, width: 2, height: 100), 59..<69, 10..<20),
                (CGPoint(x: 150, y: 150), CGRect(x: 0, y: 140, width: 300, height: 2), 0..<10, 136..<146),
            ] {
                // One event each time.
                try await page.move(to: point)
                #expect(page.state.drawnLine == line, "\(point): \(page.state.drawnLine as Any)")
                #expect(ownLine().x == Array(across) && ownLine().y == Array(down), "\(point): \(ownLine())")
            }
            try await page.release(at: CGPoint(x: -1, y: -1))
        }

        @Test func onlyTheListUnderThePointerScrollsAlongItsOwnAxis() async throws {
            let page = try await MouseDrivenPage([Array(1...20)], [Array(101...120)])
            defer { page.close() }
            let edges = try #require(page.state.overlay).edgeScroller
            func scrollToTheEnd() async throws {
                try await sleepUntil("the list scrolls", snapshot: { page.offsets }, condition: { edges.isRunning })
                turnUntil("the end of the list", snapshot: { page.offsets }, condition: { !edges.isRunning }) {
                    edges.step(seconds: 1 / 120)
                    page.turn()
                }
            }
            try page.post(.leftMouseDown, pressOnFirstCard)
            try page.post(.leftMouseDragged, CGPoint(x: 297, y: 60))
            try page.post(.leftMouseDragged, CGPoint(x: 297, y: 60))
            try await scrollToTheEnd()
            #expect(page.offsets == [20 * 68 - 8 - 300, 0], "the tray alone, across: \(page.offsets)")
            // At the side of the list nothing scrolls: it runs downward.
            try await page.move(to: CGPoint(x: 297, y: 270))
            #expect(!edges.isRunning && page.offsets == [1052, 0])
            try page.post(.leftMouseDragged, CGPoint(x: 150, y: 397))
            try await scrollToTheEnd()
            #expect(page.offsets == [1052, 20 * 40 - 260], "the list alone, downward: \(page.offsets)")
            let picture = try page.firstPictureAfterRelease(at: CGPoint(x: 150, y: 397))
            #expect(page.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: nil)])
            #expect(page.rows(of: .red, atX: 150, of: picture) == Array(360..<400), "\(page.offsets)")
        }

        /// Room at the sides of the tray that no card says it is seen in: all of it is the tray.
        @Test func theMarginOfAListOfTheOtherAxisTakesTheItem() async throws {
            let page = try await MouseDrivenPage([[1]], [[11, 12]]) { $0.trayMargin = 50 }
            defer { page.close() }
            // The card from 50 to 110, the margin at the right from 250.
            try await page.hold(from: CGPoint(x: 150, y: 160), at: CGPoint(x: 280, y: 60))
            #expect(page.state.drawnLine == CGRect(x: 109, y: 10, width: 2, height: 100), "\(page.state.drawnLine as Any)")
            try await page.release(at: CGPoint(x: 280, y: 60))
            #expect(page.order == [[1, 11], [12]], "\(page.order)")
        }

        /// A tray in the safe area of the list, which so reaches over the tray and the room between the two.
        @Test func aTrayInTheSafeAreaOfTheListIsAListOfItsOwn() async throws {
            let page = try await MouseDrivenPage([Array(1...20)], [Array(101...120)]) { $0.isTrayInInset = true }
            defer { page.close() }
            let edges = try #require(page.state.overlay).edgeScroller
            let tray = try #require(page.scrollViews.first { $0.contentView.bounds.height < 200 })
            try page.post(.leftMouseDown, CGPoint(x: 150, y: 160))
            // Through the room between them, which is the margin of the list.
            for point in [CGPoint(x: 150, y: 180), CGPoint(x: 150, y: 130), CGPoint(x: 297, y: 60), CGPoint(x: 297, y: 60)] {
                try page.post(.leftMouseDragged, point)
            }
            #expect(page.state.drawnLine?.height == 100, "\(page.state.drawnLine as Any)")
            try await sleepUntil("the tray scrolls", snapshot: { tray.contentView.bounds.minX }, condition: { edges.isRunning })
            for _ in 0..<10 {
                edges.step(seconds: 1 / 120)
                page.turn()
            }
            #expect(tray.contentView.bounds.minX > 0, "\(tray.contentView.bounds.minX)")
            page.state.cancel()
            try page.post(.leftMouseUp, CGPoint(x: 297, y: 60))
        }

        /// Stacks in no `ScrollView` say not where they are seen. With no window.
        @Test func theNearestOfTheListsThatDoNotScrollTakesTheItem() {
            struct PlainItem: Identifiable { let id: Int }
            let state = DragState<Int, Int>()
            var records: [RowRecord<Int, Int>] = []
            state.containerBounds = CGRect(x: 0, y: 0, width: 300, height: 400)
            state.updateGroupOrder([0, 1])
            for (group, ids) in [(0, [1, 2]), (1, [11, 12])] {
                state.updateItems(GroupItems(ids.map(PlainItem.init)), for: group)
                for (index, id) in ids.enumerated() {
                    let record = RowRecord<Int, Int>()
                    records.append(record)
                    state.appeared(id, record)
                    let frame = group == 0 ? CGRect(x: CGFloat(index) * 40, y: 0, width: 40, height: 100) : CGRect(x: 0, y: 120 + CGFloat(index) * 40, width: 300, height: 40)
                    state.placed(RowFrame(id: id, group: group, frame: frame, viewport: nil), record, listDirection: group == 0 ? .rightward : .downward)
                }
            }
            for _ in 0..<2 { state.drag(from: CGPoint(x: 10, y: 130), to: CGPoint(x: 100, y: 60), takesPicture: true) }
            #expect(state.drawnLine == CGRect(x: 79, y: 0, width: 2, height: 100), "\(state.drawnLine as Any)")
            for _ in 0..<2 { state.drag(from: CGPoint(x: 10, y: 130), to: CGPoint(x: 200, y: 250), takesPicture: true) }
            #expect(state.drawnLine == CGRect(x: 0, y: 199, width: 300, height: 2), "\(state.drawnLine as Any)")
        }

        /// SwiftUI does not tell a place again that has not moved, also when its list goes another way now.
        @Test func aPlaceThatIsNotToldAgainIsTurned() {
            let state = DragState<Int, Int>(), record = RowRecord<Int, Int>()
            state.appeared(1, record)
            state.placed(RowFrame(id: 1, group: 0, frame: CGRect(x: 10, y: 20, width: 60, height: 40), viewport: CGRect(x: 0, y: 0, width: 300, height: 100)), record)
            state.updateListDirection(.rightward, of: record)
            #expect(record.row == RowFrame(id: 1, group: 0, frame: CGRect(x: 20, y: 10, width: 40, height: 60), list: ListArea(viewport: CGRect(x: 0, y: 0, width: 100, height: 300), listDirection: .rightward)), "\(record.row as Any)")
            #expect(state.otherListDirections == [.rightward])

            // The space of an empty group and a heading, at the same place.
            let space = EmptyGroupRecord<Int, Int>(), heading = HeadingRecord<Int>()
            let told = CGRect(x: 10, y: 20, width: 60, height: 40), viewport = CGRect(x: 0, y: 0, width: 300, height: 100)
            let turned = CGRect(x: 20, y: 10, width: 40, height: 60), list = ListArea(viewport: CGRect(x: 0, y: 0, width: 100, height: 300), listDirection: .rightward)
            state.appeared(1, space)
            state.placed(EmptyGroupFrame(group: 1, frame: told, viewport: viewport), space)
            state.updateListDirection(.rightward, of: space)
            #expect(space.emptyGroup?.frame == turned && space.emptyGroup?.list == list, "\(space.emptyGroup as Any)")
            state.headings.appeared(heading)
            state.headings.placed(HeadingFrame(frame: told, viewport: viewport), heading, isInWindow: false)
            state.headings.updateListDirection(.rightward, of: heading)
            #expect(heading.heading == HeadingFrame(frame: turned, list: list), "\(heading.heading as Any)")
        }

        /// A list of rows and a tray whose places are each other's mirror at the diagonal, and a pointer over one of them
        /// whose point with x and y changed lies in the other. With no window.
        @Test func listsMirroredAtTheDiagonalAreTwoLists() {
            struct PlainItem: Identifiable { let id: Int }
            func drag(tray: CGRect, list: CGRect) -> (DragState<Int, Int>, (CGPoint) -> Void) {
                let state = DragState<Int, Int>()
                var records: [RowRecord<Int, Int>] = []
                state.containerBounds = CGRect(x: 0, y: 0, width: 300, height: 400)
                state.updateGroupOrder([0, 1])
                for (group, ids) in [(0, [1, 2]), (1, [11, 12])] {
                    state.updateItems(GroupItems(ids.map(PlainItem.init)), for: group)
                    for (index, id) in ids.enumerated() {
                        let record = RowRecord<Int, Int>()
                        records.append(record)
                        state.appeared(id, record)
                        let frame = group == 0 ? CGRect(x: tray.minX + CGFloat(index) * 40, y: tray.minY, width: 40, height: tray.height)
                            : CGRect(x: list.minX, y: list.minY + CGFloat(index) * 40, width: list.width, height: 40)
                        state.placed(
                            RowFrame(id: id, group: group, frame: frame, viewport: group == 0 ? tray : list), record, listDirection: group == 0 ? .rightward : .downward
                        )
                    }
                }
                let start = CGPoint(x: list.minX + 10, y: list.minY + 10)
                return (state, { point in
                    _ = records
                    for _ in 0..<2 { state.drag(from: start, to: point, takesPicture: true) }
                })
            }
            let (mirrored, point) = drag(tray: CGRect(x: 0, y: 200, width: 200, height: 100), list: CGRect(x: 200, y: 0, width: 100, height: 200))
            point(CGPoint(x: 250, y: 60))
            #expect(mirrored.drawnLine == CGRect(x: 200, y: 79, width: 100, height: 2), "\(mirrored.drawnLine as Any)")
            point(CGPoint(x: 30, y: 250))
            #expect(mirrored.drawnLine == CGRect(x: 39, y: 200, width: 2, height: 100), "\(mirrored.drawnLine as Any)")

            // Over the tray, (150, 50) with x and y changed is (50, 150), in the list below it.
            let (above, move) = drag(tray: CGRect(x: 0, y: 0, width: 300, height: 100), list: CGRect(x: 0, y: 120, width: 300, height: 280))
            move(CGPoint(x: 55, y: 50))
            #expect(above.drawnLine == CGRect(x: 39, y: 0, width: 2, height: 100), "\(above.drawnLine as Any)")
            move(CGPoint(x: 55, y: 150))
            #expect(above.drawnLine == CGRect(x: 0, y: 159, width: 300, height: 2), "\(above.drawnLine as Any)")
        }

        /// Both lists are scrolled far: the card of the tray goes between the rows and one of those rows into the tray.
        @Test func theFirstPictureAfterADropAcrossIsRight() async throws {
            let page = try await MouseDrivenPage([Array(1...30)], [Array(101...200)]) { $0.red = [6] }
            defer { page.close() }
            try await page.scroll(0, to: 272)
            try await page.scroll(1, to: 2_000)
            // Card 5 is at 0, card 6 at 68, row 151 at 140. Not the first card in view: as in any list, SwiftUI then shows
            // the one before it.
            try await page.hold(from: CGPoint(x: 100, y: 60), at: CGPoint(x: 150, y: 190))
            #expect(page.state.heldItemID == 6 && page.state.drawnLine == CGRect(x: 0, y: 179, width: 300, height: 2), "\(page.state.drawnLine as Any)")
            var picture = try page.firstPictureAfterRelease(at: CGPoint(x: 150, y: 190))
            #expect(page.moves == [MoveEnd(itemID: 6, groupID: 1, nextItemID: 152)])
            #expect(page.rows(of: .red, atX: 150, of: picture) == Array(180..<220), "\(page.rows(of: .red, atX: 150, of: picture))")
            #expect(page.columns(of: .red, atHeight: 60, of: picture).isEmpty && page.offsets == [272, 2_000], "\(page.offsets)")
            #expect(page.item(5)?.minX == 0, "the tray stands: \(page.item(5) as Any)")
            try await page.window.waitUntilStill()
            try await page.hold(from: CGPoint(x: 150, y: 200), at: CGPoint(x: 80, y: 60))
            #expect(page.state.heldItemID == 6)
            picture = try page.firstPictureAfterRelease(at: CGPoint(x: 80, y: 60))
            #expect(page.moves.last == MoveEnd(itemID: 6, groupID: 0, nextItemID: 7))
            #expect(page.columns(of: .red, atHeight: 60, of: picture) == Array(68..<128) && page.rows(of: .red, atX: 280, of: picture).isEmpty)
            #expect(page.offsets == [272, 2_000], "\(page.offsets)")
        }

        /// The empty tray is 32 high and the card that is dropped into it makes it 100 high: the list below goes down by
        /// that. It was scrolled, and a group that the drag opened in it closes at the drop: it shows what it showed.
        @Test func aDropThatMakesTheTrayHigherLeavesTheListBelowScrolledAsItWas() async throws {
            let page = try await MouseDrivenPage([[]], [Array(101...130), [201]]) { $0.closed = [2]; $0.hasTrayHeadings = false; $0.isTrayAsHighAsCards = true; $0.opensGroupAfter = .milliseconds(20) }
            defer { page.close() }
            let list = try #require(page.scrollViews.last)
            #expect(list.frame.height == 348, "the tray is 32 high: \(list.frame)")
            // The list from 52 to 400: the heading of the closed group at its lower edge.
            list.contentView.scroll(to: CGPoint(x: 0, y: 36 + 30 * 40 + 36 - 348))
            list.reflectScrolledClipView(list.contentView)
            try await page.window.waitUntilStill()
            let offset = list.contentView.bounds.minY
            try await page.hold(from: CGPoint(x: 150, y: 200), at: CGPoint(x: 150, y: 385))
            try await page.window.wait("the held item opens the group") { page.state.groupsOpenedByDrag[2] != nil }
            try await page.move(to: CGPoint(x: 10, y: 16))
            _ = try page.firstPictureAfterRelease(at: CGPoint(x: 10, y: 16))
            try await page.window.waitUntilStill()
            #expect(page.order[0].count == 1 && page.order[2] == [201])
            #expect(list.frame.height == 280 && abs(list.contentView.bounds.minY - offset) < 1, "\(list.contentView.bounds.minY), not \(offset)")
        }

        @Test func thePulseIsAroundTheItemInTheOtherList() async throws {
            let page = try await MouseDrivenPage([[1, 2, 3]], [[11, 12]]) { $0.showsDropPulse = true }
            defer { page.close() }
            let stage = try #require(page.state.overlay)
            try await page.hold(from: pressOnFirstCard, at: CGPoint(x: 150, y: 170))
            try await page.release(at: CGPoint(x: 150, y: 170))
            try await sleepUntil("the pulse of the drop in the list", snapshot: { stage.startedPulses.count }, condition: { stage.startedPulses.count == 1 })
            #expect(stage.startedPulses[0].row == CGRect(x: 0, y: 180, width: 300, height: 40) && stage.startedPulses[0].area == CGRect(x: 0, y: 140, width: 300, height: 260), "\(stage.startedPulses[0])")
            try await page.window.waitUntilStill()
            // The left half of the first card of the tray, low in it: before it, as the halves of the tray go side by side.
            try await page.hold(from: CGPoint(x: 150, y: 200), at: CGPoint(x: 10, y: 90))
            try await page.release(at: CGPoint(x: 10, y: 90))
            try await sleepUntil("the pulse of the drop in the tray", snapshot: { stage.startedPulses.count }, condition: { stage.startedPulses.count == 2 })
            #expect(page.order == [[1, 2, 3], [11, 12]], "\(page.order)")
            #expect(stage.startedPulses[1].row == CGRect(x: 0, y: 10, width: 60, height: 100) && stage.startedPulses[1].area == CGRect(x: 0, y: 0, width: 300, height: 120), "\(stage.startedPulses[1])")
        }

        @Test func escALockAndARefusalMoveNothing() async throws {
            let app = PageApp()
            let page = try await MouseDrivenPage([[1, 2, 3]], [[11, 12]], app: app) { $0.locked = [2, 11]; $0.asksApp = true }
            defer { page.close() }
            let before = page.order
            // Locked, in either list.
            for press in [CGPoint(x: 90, y: 60), CGPoint(x: 150, y: 160)] {
                try await page.hold(from: press, at: CGPoint(x: 150, y: 300))
                #expect(page.state.heldItemID == nil && page.state.line == nil)
                try await page.release(at: CGPoint(x: 150, y: 300))
            }
            // Esc over the other list.
            try await page.hold(from: pressOnFirstCard, at: CGPoint(x: 150, y: 170))
            #expect(page.state.drawnLine?.width == 300)
            page.state.cancel()
            try await page.window.waitUntilStill()
            #expect(page.state.heldItemID == nil && page.state.line == nil && page.state.overlay?.shownPictureLayer == nil && page.columns(of: .dimmedRed, atHeight: 60).isEmpty)
            try await page.release(at: CGPoint(x: 150, y: 170))
            // A group of the list that takes no item.
            app.refusingGroups = [1]
            try await page.hold(from: pressOnFirstCard, at: CGPoint(x: 150, y: 170))
            #expect(page.state.heldItemID == 1 && page.state.line == nil && page.state.highlight == nil)
            // Its own tray takes it all the same.
            try await page.move(to: CGPoint(x: 150, y: 60))
            #expect(page.state.drawnLine?.height == 100)
            try await page.move(to: CGPoint(x: 150, y: 170))
            try await page.release(at: CGPoint(x: 150, y: 170))
            app.refusingGroups = []
            // The rule of the app for every place, asked of the other list with that list in the move.
            app.allowsMove = { _, move in
                app.askedMoves.append(MoveEnd(move))
                return move.destination.groupID == move.source.groupID
            }
            try await page.hold(from: CGPoint(x: 150, y: 200), at: CGPoint(x: 80, y: 60))
            #expect(page.state.heldItemID == 12 && page.state.line == nil && page.state.highlight == nil)
            #expect(app.askedMoves.last == MoveEnd(itemID: 12, groupID: 0, nextItemID: 2), "\(app.askedMoves)")
            try await page.release(at: CGPoint(x: 80, y: 60))
            #expect(page.order == before && page.model.moves.isEmpty)
        }

        @Test func theReadersAndTheAppAreToldOfTheOtherList() async throws {
            let app = PageApp()
            let page = try await MouseDrivenPage([[1, 2, 3]], [[11, 12]], app: app) { $0.reads = true }
            defer { page.close() }
            func isTold(_ what: Comment, _ condition: () -> Bool) async throws {
                try await sleepUntil(what, snapshot: { DragSnapshot(page.state) }, condition: condition, turn: page.turn)
            }
            try await page.hold(from: pressOnFirstCard, at: CGPoint(x: 150, y: 170))
            try await isTold("the row and the group of the list are told") { app.verticalEdges == [11: .bottom] && app.targeted[1] == true }
            #expect(app.horizontalEdges.isEmpty && app.targeted[0] == false, "\(app.horizontalEdges)")
            try await isTold("the app is told of the list") { page.model.toldDrags.last?.targetedGroupID == 1 }
            // The left half of card 3: before it, which one of the two cards at that place is told of.
            try await page.move(to: CGPoint(x: 150, y: 60))
            try await isTold("the card of the tray is told") { app.horizontalEdges == [2: .trailing] || app.horizontalEdges == [3: .leading] }
            try await isTold("and its group") { app.targeted[0] == true && app.targeted[1] == false && page.model.toldDrags.last?.targetedGroupID == 0 }
            #expect(app.verticalEdges.isEmpty, "\(app.verticalEdges)")
            try await page.move(to: CGPoint(x: 150, y: 170))
            try await page.release(at: CGPoint(x: 150, y: 170))
            let move = try #require(page.model.moves.last)
            #expect(move.source.groupID == 0 && move.source.indexInGroup == 0 && move.destination.groupID == 1 && move.destination.indexInGroup == 1)
            #expect(move.destination.previousItemID == 11 && move.destination.nextItemID == 12 && page.model.toldDrags.last?.completedMove == move)
        }

        @Test func aCardGoesAcrossFromRightToLeft() async throws {
            let page = try await MouseDrivenPage([[1, 2, 3]], [[11, 12]]) { $0.layoutDirection = .rightToLeft }
            defer { page.close() }
            let press = CGPoint(x: 270, y: 60)
            try await page.hold(from: press, at: CGPoint(x: 150, y: 170))
            #expect(page.state.drawnLine == CGRect(x: 0, y: 179, width: 300, height: 2), "\(page.state.drawnLine as Any)")
            var picture = try page.firstPictureAfterRelease(at: CGPoint(x: 150, y: 170))
            #expect(page.order == [[2, 3], [11, 1, 12]] && page.rows(of: .red, atX: 150, of: picture) == Array(180..<220))
            try await page.window.waitUntilStill()
            // Cards 2 and 3 are at 240 and 172 now. The right half of card 3 is before it.
            try await page.hold(from: CGPoint(x: 150, y: 200), at: CGPoint(x: 220, y: 60))
            #expect(page.state.drawnLine == CGRect(x: 235, y: 10, width: 2, height: 100), "\(page.state.drawnLine as Any)")
            picture = try page.firstPictureAfterRelease(at: CGPoint(x: 220, y: 60))
            #expect(page.order == [[2, 1, 3], [11, 12]] && page.columns(of: .red, atHeight: 60, of: picture) == Array(172..<232), "\(page.columns(of: .red, atHeight: 60, of: picture))")
        }

        /// From right to left SwiftUI shows the start of a list again as a card is taken out of it or put into it, though the
        /// drop is in a list of the other way.
        @Test func aDropAcrossLeavesAScrolledTrayFromRightToLeftWhereItStood() async throws {
            let page = try await MouseDrivenPage([Array(1...30)], [Array(101...200)]) { $0.red = [6]; $0.layoutDirection = .rightToLeft }
            defer { page.close() }
            try await page.scroll(1, to: 2_000)
            // Four cards further from its start, at the right: card 5 is then at the right edge.
            try await page.scroll(0, to: page.offsets[0] - 272)
            #expect(page.item(5)?.maxX == 300 && page.item(6)?.maxX == 232, "\(page.item(5) as Any) \(page.item(6) as Any)")
            try await page.hold(from: CGPoint(x: 200, y: 60), at: CGPoint(x: 150, y: 190))
            #expect(page.state.heldItemID == 6 && page.state.drawnLine == CGRect(x: 0, y: 179, width: 300, height: 2), "\(page.state.drawnLine as Any)")
            var picture = try page.firstPictureAfterRelease(at: CGPoint(x: 150, y: 190))
            #expect(page.moves == [MoveEnd(itemID: 6, groupID: 1, nextItemID: 152)])
            #expect(page.rows(of: .red, atX: 150, of: picture) == Array(180..<220), "\(page.rows(of: .red, atX: 150, of: picture))")
            try await page.window.waitUntilStill()
            #expect(page.item(5)?.maxX == 300 && page.item(7)?.maxX == 232 && page.offsets[1] == 2_000, "\(page.item(5) as Any) \(page.item(7) as Any) \(page.offsets)")
            // Back, into the tray before card 7: its right half.
            try await page.hold(from: CGPoint(x: 150, y: 200), at: CGPoint(x: 220, y: 60))
            #expect(page.state.heldItemID == 6)
            picture = try page.firstPictureAfterRelease(at: CGPoint(x: 220, y: 60))
            #expect(page.moves.last == MoveEnd(itemID: 6, groupID: 0, nextItemID: 7))
            #expect(page.columns(of: .red, atHeight: 60, of: picture) == Array(172..<232), "\(page.columns(of: .red, atHeight: 60, of: picture))")
            #expect(page.item(5)?.maxX == 300 && page.offsets[1] == 2_000, "\(page.item(5) as Any) \(page.offsets)")
        }

        /// A tray and a list in containers of their own on one page, and a tray in a page that scrolls up and down.
        @Test func twoContainersOnOnePageLeaveEachOtherAlone() async throws {
            let cards = ListModel([ItemGroup(id: 0, items: (1...20).map { Item(id: $0, hasField: $0 == 1) })])
            let rows = ListModel([ItemGroup(id: 0, items: (11...30).map { Item(id: $0) })])
            let tray = DragState<Int, Int>(), list = DragState<Int, Int>(), app = PageApp()
            let window = MouseDrivenWindow(tray) {
                ScrollView {
                    VStack(spacing: 20) {
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: 8) {
                                LazyReorderForEach(cards.groups[0].items, in: 0) { PageCard(item: $0, app: app, reads: false) }
                            }
                        }
                        .scrollIndicators(.never)
                        .frame(height: 120)
                        .modifier(ReorderContainer<Item, Int, EmptyView>(
                            groupIDs: [0], listAxis: .horizontal, showsDropPulse: false, move: { cards.moves.append($0); $0.apply(to: &cards.groups, items: \.items) }, preview: nil, state: tray
                        ))
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                LazyReorderForEach(rows.groups[0].items, in: 0) { PageRow(item: $0, app: app, reads: false) }
                            }
                        }
                        .scrollIndicators(.never)
                        .frame(height: 200)
                        .modifier(ReorderContainer<Item, Int, EmptyView>(
                            groupIDs: [0], showsDropPulse: false, move: { rows.moves.append($0); $0.apply(to: &rows.groups, items: \.items) }, preview: nil, state: list
                        ))
                        Color.white.frame(height: 400)
                    }
                }
                .scrollIndicators(.never)
                .tint(green)
            }
            defer { window.close() }
            try await window.waitUntilStill()
            func all(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] + view.subviews.flatMap(all) } ?? view.subviews.flatMap(all) }
            let scrollViews = all(in: window.host)
            try #require(scrollViews.count == 3)
            var offsets: [CGPoint] { scrollViews.map { $0.contentView.bounds.origin } }
            let before = offsets
            // A card over the list of the other container: nothing there, and no move.
            try await window.send(.leftMouseDown, CGPoint(x: 30, y: 60))
            for _ in 0..<2 { try await window.send(.leftMouseDragged, CGPoint(x: 150, y: 200)) }
            #expect(tray.heldItemID == 1 && tray.line == nil && list.heldItemID == nil && list.line == nil && offsets == before)
            try await window.send(.leftMouseDragged, CGPoint(x: 150, y: 60))
            #expect(tray.line != nil && list.line == nil)
            try await window.send(.leftMouseUp, CGPoint(x: 150, y: 60))
            #expect(cards.moves.count == 1 && rows.moves.isEmpty && rows.groups[0].items.map(\.id) == Array(11...30) && offsets == before, "\(offsets)")
            // And a row, over the tray.
            try await window.send(.leftMouseDown, CGPoint(x: 150, y: 160))
            for _ in 0..<2 { try await window.send(.leftMouseDragged, CGPoint(x: 150, y: 60)) }
            #expect(list.heldItemID == 11 && list.line == nil && tray.line == nil)
            try await window.send(.leftMouseUp, CGPoint(x: 150, y: 60))
            #expect(cards.moves.count == 1 && rows.moves.isEmpty && offsets == before)
            // At the right edge of the tray only the tray scrolls, not the page it is in, also where the page could: it is
            // scrolled a little, and the tray is held near the upper edge of the window.
            let page = scrollViews[0]
            page.contentView.scroll(to: CGPoint(x: 0, y: 40))
            page.reflectScrolledClipView(page.contentView)
            try await window.waitUntilStill()
            try await window.send(.leftMouseDown, CGPoint(x: 30, y: 30))
            for _ in 0..<2 { try await window.send(.leftMouseDragged, CGPoint(x: 297, y: 5)) }
            let edges = try #require(tray.overlay).edgeScroller
            for _ in 0..<30 {
                edges.step(seconds: 1 / 60)
                window.host.layoutSubtreeIfNeeded()
            }
            #expect(offsets.filter { $0.x > 0 }.count == 1 && offsets[0].y == 40, "\(offsets)")
            tray.cancel()
        }

        /// In the move the app scrolls the list far. Its rows are 40 high and the cards 60 wide: the rows are all one height.
        @Test func aFarScrollOfTheAppStandsBesideCardsOfAnotherSize() async throws {
            let page = try await MouseDrivenPage([[1, 2, 3]], [Array(101...300)])
            defer { page.close() }
            let list = try #require(page.scrollViews.last)
            page.model.onMove = {
                $1.apply(to: &$0.groups, items: \.items)
                list.contentView.scroll(to: CGPoint(x: 0, y: 4_000))
                list.reflectScrolledClipView(list.contentView)
            }
            try await page.hold(from: CGPoint(x: 150, y: 160), at: CGPoint(x: 150, y: 270))
            try await page.release(at: CGPoint(x: 150, y: 270))
            try await page.window.waitUntilStill()
            #expect(page.moves.count == 1 && list.contentView.bounds.minY == 4_000, "\(list.contentView.bounds.minY)")
        }

        /// As a page does that shows the same items downward in a narrow window and across in a wide one.
        @Test func aListThatTurnsIntoTheOtherAxisLetsGoOfTheHeldItem() async throws {
            let page = try await MouseDrivenPage([[1, 2, 3]], [[11, 12]])
            defer { page.close() }
            for (start, isVertical) in [(CGPoint(x: 30, y: 60), true), (CGPoint(x: 150, y: 20), false)] {
                try await page.hold(from: start, at: CGPoint(x: 150, y: 60))
                #expect(page.state.heldItemID == 1 && page.state.line != nil)
                page.shape.isTrayVertical = isVertical
                try await page.window.wait("the item is let go") { page.state.heldItemID == nil }
                try await page.window.waitUntilStill()
                #expect(page.state.line == nil && page.state.overlay?.shownPictureLayer == nil && page.model.moves.isEmpty)
                #expect(page.state.rowRecords.values.allSatisfy { $0.isDimmed != true }, "no row is left dimmed")
                try await page.release(at: CGPoint(x: 150, y: 60))
                // The next drag is in the lists as they are now.
                try await page.hold(from: CGPoint(x: 150, y: 160), at: CGPoint(x: 100, y: 60))
                #expect(page.state.heldItemID == 11 && page.state.drawnLine?.height == (isVertical ? 2 : 100), "\(page.state.drawnLine as Any)")
                page.state.cancel()
                try await page.release(at: CGPoint(x: 100, y: 60))
            }
        }
    }
}
