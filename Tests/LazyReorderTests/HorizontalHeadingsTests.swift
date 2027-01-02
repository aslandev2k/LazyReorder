import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What the app of a list says of its groups, and what it is told.
@Observable final class HeadingApp {
    /// The groups the app has open. `nil`: no group opts in.
    var openGroupIDs: Set<Int>?
    @ObservationIgnored var opensGroupAfter: Duration?
    @ObservationIgnored var closesGroup = LazyReorderGroupClosing.whenDragEnds
    @ObservationIgnored var refusingGroupIDs: Set<Int> = []
    /// The cards painted green, to see where they stand. Those with a field are red.
    @ObservationIgnored var greenItemIDs: Set<Int> = []
    /// The headings show what they are told, as marks.
    @ObservationIgnored var showsMarks = false
    /// The headings paint nothing between a title at their top and a button at their bottom.
    @ObservationIgnored var hasClearHeadings = false
    /// `nil`: as high as the list.
    @ObservationIgnored var headingHeight: CGFloat?
    /// So much that is no group is before the first heading: that one is in mid view then, and does not stay.
    @ObservationIgnored var spaceBefore: CGFloat = 0
    /// What was tapped, in order.
    @ObservationIgnored var tapped: [String] = []

    init(open openGroupIDs: Set<Int>? = nil) { self.openGroupIDs = openGroupIDs }
}

private let blue = Color(red: 0, green: 0, blue: 1), red = Color(red: 1, green: 0, blue: 0), green = Color(red: 0, green: 1, blue: 0)

/// Horizontal lists, from left to right where nothing else is said, each 120 high, with 20 between them. A heading is a
/// blue column 36 wide that stays at the edge where its list starts, and a card is 40 wide and 100 high, halfway down.
struct HeadedCardLists: View {
    let model: ListModel
    let state: DragState<Int, Int>
    let app: HeadingApp
    /// The groups of each list.
    let lists: [[Int]]
    let margin: CGFloat
    let showsDropPulse: Bool
    var layoutDirection = LayoutDirection.leftToRight

    var body: some View {
        VStack(spacing: 20) {
            ForEach(lists.indices, id: \.self) { index in list(lists[index]) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), listAxis: .horizontal, showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) },
            preview: nil, state: state
        ))
        .lazyReorderHeadingBehavior(opensGroupAfter: app.opensGroupAfter, closesGroup: app.closesGroup)
        .tint(green)
        .environment(\._accessibilityReduceMotion, false)
        .environment(\.layoutDirection, layoutDirection)
    }

    private func list(_ groupIDs: [Int]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0, pinnedViews: app.spaceBefore == 0 ? .sectionHeaders : []) {
                if app.spaceBefore > 0 { Color.clear.frame(width: app.spaceBefore) }
                ForEach(groupIDs, id: \.self) { id in
                    if let group = model.groups.first(where: { $0.id == id }) {
                        Section {
                            LazyReorderForEach(
                                group.items, in: id, isOpen: app.openGroupIDs.map { $0.contains(id) },
                                acceptsDrop: app.refusingGroupIDs.contains(id) ? { _ in false } : nil
                            ) { card($0) }
                        } header: {
                            LazyReorderHeading(of: id) { heading in self.heading(heading) }
                        }
                    }
                }
            }
            .background { if app.hasClearHeadings { Color.white.onTapGesture { app.tapped.append("behind the rows") } } }
        }
        .scrollIndicators(.never)
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .frame(height: 120)
    }

    private func card(_ item: Item) -> some View {
        (item.hasField ? red : app.greenItemIDs.contains(item.id) ? green : Color.white)
            .frame(width: 40, height: 100)
            .onTapGesture { app.tapped.append("card \(item.id)") }
    }

    @ViewBuilder private func heading(_ heading: LazyReorderHeadingState) -> some View {
        if app.hasClearHeadings {
            VStack(spacing: 0) {
                blue.frame(height: 30).onTapGesture { app.tapped.append("title") }
                Spacer(minLength: 0)
                Button { app.tapped.append("button of the heading") } label: { Color.gray.frame(height: 30) }.buttonStyle(.plain)
            }
            .frame(width: 36, height: app.headingHeight)
        } else if app.showsMarks {
            // Above the cards: red where the drag has opened the group. Below them: green where the item is over the
            // heading and would be taken, white where it is over it and would not.
            blue.frame(width: 36)
                .overlay(alignment: .top) { if heading.isOpenedByDrag { red.frame(height: 6) } }
                .overlay(alignment: .bottom) { if heading.isTargeted { (heading.acceptsHeldItem ? green : Color.white).frame(height: 6) } }
        } else {
            blue.frame(width: 36, height: app.headingHeight)
        }
    }
}

/// Such lists in a window of 300 by 400 that lies beside every screen, with mouse events.
struct HeadedBoard {
    let model: ListModel
    let app: HeadingApp
    let window: MouseDrivenWindow
    var state: DragState<Int, Int> { window.state }
    private let listDirection: ListDirection

    init(
        _ model: ListModel, app: HeadingApp = HeadingApp(), lists: [[Int]]? = nil, margin: CGFloat = 0, showsDropPulse: Bool = false,
        layoutDirection: LayoutDirection = .leftToRight
    ) async throws {
        listDirection = ListDirection(.horizontal, in: layoutDirection)
        let state = DragState<Int, Int>(), lists = lists ?? [model.groups.map(\.id)]
        self.model = model
        self.app = app
        window = MouseDrivenWindow(state) {
            HeadedCardLists(model: model, state: state, app: app, lists: lists, margin: margin, showsDropPulse: showsDropPulse, layoutDirection: layoutDirection)
        }
        try await window.waitUntilStill()
    }

    var moves: [MoveEnd<Int, Int>] { model.moves.map(MoveEnd.init) }

    func hold(from start: CGPoint, at point: CGPoint) async throws {
        try await window.send(.leftMouseDown, start)
        try await window.send(.leftMouseDragged, point)
        try await window.send(.leftMouseDragged, point)
    }

    func move(to point: CGPoint) async throws { try await window.send(.leftMouseDragged, point) }
    func release(at point: CGPoint) async throws { try await window.send(.leftMouseUp, point) }

    func turn() {
        window.host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
        window.host.layoutSubtreeIfNeeded()
    }

    /// Lets go, and gives the first picture in which the drag is over.
    func firstPictureAfterRelease(at point: CGPoint) throws -> NSBitmapImageRep {
        NSApplication.shared.sendEvent(try #require(NSEvent.mouseEvent(
            with: .leftMouseUp, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.host.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 0
        )).withItsButton())
        // One turn at least, as after any event: what the drop puts right before the frame runs in it.
        turn()
        turnUntil(
            "the drag is over", snapshot: { model.moves.count },
            condition: { state.heldItemID == nil && state.groupsOpenedByDrag.isEmpty }, turn: turn
        )
        return picture()
    }

    var scrollViews: [NSScrollView] {
        func all(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(all) }
        return all(in: window.host).sorted { $0.convert($0.bounds, to: nil).maxY > $1.convert($1.bounds, to: nil).maxY }
    }

    var offset: CGFloat { scrollViews.first?.contentView.bounds.minX ?? -1 }

    private func setOffset(_ list: Int, to x: CGFloat) {
        let view = scrollViews[list]
        view.contentView.scroll(to: CGPoint(x: x, y: view.contentView.bounds.minY))
        view.reflectScrolledClipView(view.contentView)
    }

    /// As a turn of the wheel moves it.
    func scroll(to x: CGFloat, list: Int = 0) async throws {
        setOffset(list, to: x)
        try await window.waitUntilStill()
    }

    /// In steps smaller than the list is wide: after one far step the cards are not where they were.
    func scroll(bySteps steps: [CGFloat]) async throws {
        for step in steps where step != 0 {
            setOffset(0, to: offset + step)
            window.host.layoutSubtreeIfNeeded()
        }
        try await window.waitUntilStill()
    }

    /// Where a card and a heading stand on screen, as the library knows it.
    func card(_ id: Int) -> CGRect? { state.rowRecords[id]?.row.map { listDirection.fromListSpace($0.frame) } }

    func heading(_ group: Int) -> CGRect? {
        state.headings.records.values.first { $0.groupID == group }?.heading.map { listDirection.fromListSpace($0.frame) }
    }

    func picture() -> NSBitmapImageRep { HiddenWindowList.renderedImage(of: window.host) }

    func columns(of paint: HiddenWindowList.PixelColor, atHeight y: Int = 60, of picture: NSBitmapImageRep? = nil) -> [Int] {
        let picture = picture ?? self.picture()
        return (0..<300).filter { HiddenWindowList.color(x: $0, y: y, of: picture) == paint }
    }

    private func columns(atHeight y: Int, of picture: NSBitmapImageRep?, where isSo: (NSColor) -> Bool) -> [Int] {
        let picture = picture ?? self.picture()
        return (0..<300).filter { picture.colorAt(x: $0, y: y).map(isSo) ?? false }
    }

    /// The blue of a heading, with the background of a target over it or without.
    func blueColumns(atHeight y: Int = 60, of picture: NSBitmapImageRep? = nil) -> [Int] {
        columns(atHeight: y, of: picture) { $0.blueComponent > 0.6 && $0.redComponent < 0.5 && $0.alphaComponent > 0.9 }
    }

    /// The blue of a heading with the background of a target over it: the tint at 15 %.
    func tintedBlueColumns(atHeight y: Int = 60) -> [Int] {
        columns(atHeight: y, of: nil) { $0.blueComponent > 0.6 && $0.redComponent < 0.5 && $0.greenComponent > 0.08 && $0.greenComponent < 0.5 }
    }

    func whiteColumns(atHeight y: Int) -> [Int] {
        columns(atHeight: y, of: nil) { min($0.redComponent, $0.greenComponent, $0.blueComponent, $0.alphaComponent) > 0.9 }
    }

    func close() { window.close() }
}

/// Where the red card is let go over a heading in mid view, and what the app is told then.
private struct HalfDrop: Sendable, CustomTestStringConvertible {
    let releasedAt, lineAt: CGFloat
    /// The group the card goes to, and the card it is before there. `nil`: at the end.
    let groupID: Int
    var nextItemID: Int?
    var testDescription: String { "let go at \(releasedAt)" }
}

/// Where the red card is taken from, before or after the heading it is let go on, or from another list.
private enum From: CaseIterable, Sendable { case after, before, anotherList }

/// A drag that ends below an opened group, turned: past it, in a list that was scrolled past it.
private struct PastDrop: Sendable, CustomTestStringConvertible {
    /// How far past the place where all stands as it did. With 200 none of the opened group is seen.
    let further: CGFloat
    /// `nil`: let go outside the window.
    let releasedAt: CGFloat?
    /// The card that stays where it is, and where that is. It is green.
    let keptItemID: Int
    let keptStartsAt: Int
    /// Where the red card is seen then.
    let redColumns: Range<Int>
    /// The card the red one is before. `nil`: no move.
    var nextItemID: Int?
    var testDescription: String { "\(further) further, let go at \(releasedAt.map { "\($0)" } ?? "outside")" }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    @Suite struct HorizontalHeadingsTests {
        /// Two groups, of `first` cards and of 30, from item 0 and from item 100. One card is red.
        private static func model(red redItemID: Int, first: Int = 20) -> ListModel {
            ListModel([
                ItemGroup(id: 0, items: (0..<first).map { Item(id: $0, hasField: $0 == redItemID) }),
                ItemGroup(id: 1, items: (100..<130).map { Item(id: $0, hasField: $0 == redItemID) }),
            ])
        }

        // MARK: A heading that stays in view

        /// Scrolled by 200 card 4 lies under the heading, and card 5 starts right of it. At the start the heading covers no
        /// card, and the place right of it is before the first one.
        @Test(arguments: [12, 30, 40] as [CGFloat], [(200, 5), (0, 0)] as [(CGFloat, Int)])
        func overAPinnedHeadingThePlaceIsRightOfIt(x: CGFloat, list: (offset: CGFloat, nextItemID: Int)) async throws {
            let board = try await HeadedBoard(Self.model(red: 6))
            defer { board.close() }
            try await board.scroll(to: list.offset)
            #expect(board.heading(0) == CGRect(x: 0, y: 0, width: 36, height: 120) && board.blueColumns() == Array(0..<36))
            try await board.hold(from: CGPoint(x: board.card(6)!.midX, y: 60), at: CGPoint(x: x, y: 60))
            #expect(board.state.heldItemID == 6 && board.state.drawnLine?.midX == 37, "\(board.state.drawnLine as Any)")
            // Above the picture: the line, right of the heading.
            #expect(board.columns(of: .green, atHeight: 14) == [36, 37], "\(board.columns(of: .green, atHeight: 14))")
            let picture = try board.firstPictureAfterRelease(at: CGPoint(x: x, y: 60))
            #expect(board.moves == [MoveEnd(itemID: 6, groupID: 0, nextItemID: list.nextItemID)])
            #expect(board.columns(of: .red, of: picture) == Array(36..<76), "\(board.columns(of: .red, of: picture))")
            #expect(board.blueColumns(of: picture) == Array(0..<36))
        }

        /// Card 4 from 16 to 56, the left half of it under the heading.
        @Test func aPressOnAPinnedHeadingTakesNothingAndOneRightOfItTakesWhatIsSeenOfTheCard() async throws {
            let board = try await HeadedBoard(Self.model(red: 4))
            defer { board.close() }
            try await board.scroll(to: 180)
            #expect(board.card(4) == CGRect(x: 16, y: 10, width: 40, height: 100) && board.columns(of: .red) == Array(36..<56))
            try await board.hold(from: CGPoint(x: 20, y: 60), at: CGPoint(x: 200, y: 60))
            #expect(board.state.heldItemID == nil && board.state.drawnLine == nil && board.state.overlay?.shownPictureLayer == nil)
            #expect(board.columns(of: .green, atHeight: 14).isEmpty && board.columns(of: .dimmedRed).isEmpty)
            try await board.release(at: CGPoint(x: 200, y: 60))
            #expect(board.moves.isEmpty)
            try await board.hold(from: CGPoint(x: 40, y: 60), at: CGPoint(x: 200, y: 60))
            #expect(board.state.heldItemID == 4 && board.state.heldPicture?.size == CGSize(width: 20, height: 100) && board.state.heldPicture?.grabPoint.x == 4)
            // 4 left of the pointer, and nothing of the heading in it.
            // The line, above the picture, hides its last column.
            #expect(board.columns(of: .red) == Array(196..<215) && board.columns(of: .green) == [215, 216], "\(board.columns(of: .red))")
            #expect(board.blueColumns() == Array(0..<36))
            try await board.release(at: CGPoint(x: 40, y: 60))
            #expect(board.moves.isEmpty)
        }

        /// The list is seen from 30 on, and in its margin left of that too. The heading stays at 30.
        @Test func inAMarginLeftOfTheHeadingThePlaceIsRightOfItAndAPressTakesTheCardThere() async throws {
            let board = try await HeadedBoard(Self.model(red: 4), margin: 30)
            defer { board.close() }
            try await board.scroll(to: 170)
            #expect(board.heading(0)?.minX == 30 && board.card(4)?.minX == 26 && board.card(5)?.minX == 66)
            // On the heading.
            try await board.hold(from: CGPoint(x: 45, y: 60), at: CGPoint(x: 200, y: 60))
            #expect(board.state.heldItemID == nil)
            try await board.release(at: CGPoint(x: 200, y: 60))
            // Left of it 4 of card 4 are seen. Let go there, beside itself, it stays.
            try await board.hold(from: CGPoint(x: 28, y: 60), at: CGPoint(x: 29, y: 85))
            try await board.move(to: CGPoint(x: 29, y: 60))
            #expect(board.state.heldItemID == 4 && board.state.heldPicture?.size.width == 4 && board.state.drawnLine?.midX == 26, "\(board.state.drawnLine as Any)")
            try await board.release(at: CGPoint(x: 29, y: 60))
            #expect(board.moves.isEmpty)
            // Card 8, at 186, into the margin.
            try await board.hold(from: CGPoint(x: 200, y: 60), at: CGPoint(x: 10, y: 60))
            #expect(board.state.heldItemID == 8 && board.state.drawnLine?.midX == 67, "\(board.state.drawnLine as Any)")
            try await board.release(at: CGPoint(x: 10, y: 60))
            #expect(board.moves == [MoveEnd(itemID: 8, groupID: 0, nextItemID: 5)])
        }

        /// Both halves of a heading in mid view: its left one the end of the group before, its right one the start of its
        /// own.
        @Test(arguments: [
            HalfDrop(releasedAt: 165, lineAt: 156, groupID: 0),
            HalfDrop(releasedAt: 185, lineAt: 192, groupID: 1, nextItemID: 100),
        ]) fileprivate func theHalvesOfAHeadingInMidViewMeanLeftAndRight(way: HalfDrop) async throws {
            let board = try await HeadedBoard(Self.model(red: 101, first: 3))
            defer { board.close() }
            let point = CGPoint(x: way.releasedAt, y: 60)
            try await board.hold(from: CGPoint(x: 250, y: 60), at: point)
            #expect(board.state.heldItemID == 101 && board.state.drawnLine?.midX == way.lineAt, "\(board.state.drawnLine as Any)")
            try await board.release(at: point)
            #expect(board.moves == [MoveEnd(itemID: 101, groupID: way.groupID, nextItemID: way.nextItemID)])
        }

        @Test func whileOneHeadingPushesAnotherTheRightEdgeCounts() async throws {
            let board = try await HeadedBoard(Self.model(red: 101, first: 3))
            defer { board.close() }
            try await board.scroll(to: 150)
            // The first heading is pushed out, and is at -30 to 6. The next one is in the list, at 6 to 42.
            #expect(board.heading(0)?.minX == -30 && board.heading(1)?.minX == 6 && board.card(101)?.minX == 82)
            #expect(board.blueColumns() == Array(0..<42))
            try await board.hold(from: CGPoint(x: 3, y: 60), at: CGPoint(x: 200, y: 60))
            #expect(board.state.heldItemID == nil, "card 2 lies under it")
            try await board.release(at: CGPoint(x: 200, y: 60))
            try await board.hold(from: CGPoint(x: 100, y: 60), at: CGPoint(x: 3, y: 60))
            #expect(board.state.heldItemID == 101 && board.state.drawnLine?.midX == 7, "\(board.state.drawnLine as Any)")
            // The next one has come to the edge, at 1 to 37: from then on it is the one that covers.
            try await board.scroll(to: 155)
            try await board.move(to: CGPoint(x: 12, y: 60))
            #expect(board.state.drawnLine?.midX == 38, "\(board.state.drawnLine as Any)")
            try await board.release(at: CGPoint(x: 12, y: 60))
            #expect(board.moves == [MoveEnd(itemID: 101, groupID: 1, nextItemID: 100)])
        }

        @Test(arguments: From.allCases) fileprivate func aCardDroppedOnAPinnedHeadingIsSeenRightOfIt(from: From) async throws {
            let isOfTwoLists = from == .anotherList
            let board = try await HeadedBoard(Self.model(red: 5), lists: isOfTwoLists ? [[0], [1]] : nil)
            defer { board.close() }
            let move: MoveEnd<Int, Int>, release: CGPoint
            switch from {
            case .after:
                // Card 0 lies under the heading, the red one far right.
                try await board.scroll(to: 40)
                (release, move) = (CGPoint(x: 12, y: 60), MoveEnd(itemID: 5, groupID: 0, nextItemID: 1))
                try await board.hold(from: CGPoint(x: board.card(5)!.midX, y: 60), at: release)
            case .before:
                (release, move) = (CGPoint(x: 12, y: 60), MoveEnd(itemID: 5, groupID: 0, nextItemID: 15))
                try await board.hold(from: CGPoint(x: 256, y: 60), at: CGPoint(x: 150, y: 60))
                try await board.scroll(to: 600)
                #expect(board.card(14)?.minX == -4 && (board.card(5)?.maxX ?? 0) <= 0)
                try await board.move(to: release)
            case .anotherList:
                // Card 100 is partly under its heading: the red one lands there, and the list has to scroll for it.
                try await board.scroll(to: 10, list: 1)
                #expect(board.card(100)?.minX == 26)
                (release, move) = (CGPoint(x: 12, y: 200), MoveEnd(itemID: 5, groupID: 1, nextItemID: 100))
                try await board.hold(from: CGPoint(x: 256, y: 60), at: release)
            }
            #expect(board.state.drawnLine?.midX == 37, "\(board.state.drawnLine as Any)")
            let row = Int(release.y)
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.moves == [move])
            #expect(board.columns(of: .red, atHeight: row, of: picture) == Array(36..<76), "\(board.columns(of: .red, atHeight: row, of: picture)) \(board.card(5) as Any)")
            // The heading of the next group may be seen far right.
            #expect(board.blueColumns(atHeight: row, of: picture).filter { $0 < 200 } == Array(0..<36))
        }

        @Test func theListScrollsWhileTheCardIsHeldOnItsHeading() async throws {
            let board = try await HeadedBoard(Self.model(red: 6))
            defer { board.close() }
            try await board.scroll(to: 200)
            let point = CGPoint(x: 12, y: 60)
            try await board.hold(from: CGPoint(x: board.card(6)!.midX, y: 60), at: point)
            let edges = try #require(board.state.overlay).edgeScroller
            #expect(edges.isRunning)
            turnUntil("the start of the list", snapshot: { board.offset }, condition: { !edges.isRunning }) {
                edges.step(seconds: 1 / 120)
                board.turn()
            }
            try await board.window.waitUntilStill()
            #expect(board.offset == 0 && board.state.drawnLine?.midX == 37, "\(board.offset) \(board.state.drawnLine as Any)")
            let picture = try board.firstPictureAfterRelease(at: point)
            #expect(board.moves == [MoveEnd(itemID: 6, groupID: 0, nextItemID: 0)] && board.columns(of: .red, of: picture) == Array(36..<76))
        }

        // MARK: Clicks on a heading

        /// With a heading as high as the list, and with one as high as its content, which is then halfway down.
        @Test(arguments: [nil, 90] as [CGFloat?]) func aClickOnAPinnedHeadingOverCardsReachesNoCard(headingHeight: CGFloat?) async throws {
            let app = HeadingApp()
            app.hasClearHeadings = true
            app.headingHeight = headingHeight
            let board = try await HeadedBoard(Self.model(red: 6), app: app)
            defer { board.close() }
            try await board.scroll(to: 200)
            #expect(board.card(4)?.minX == -4 && board.heading(0)?.minX == 0, "card 4 lies under the heading")
            func click(_ point: CGPoint, is told: [String], _ name: String) async throws {
                app.tapped = []
                try await board.window.click(point)
                if !told.isEmpty { try await board.window.wait("\(name) is told", until: { !app.tapped.isEmpty }) }
                #expect(app.tapped == told, "a click on \(name)")
                #expect(board.window.scrollViewUnderTheWheel(at: point) === board.scrollViews[0], "the wheel on \(name)")
            }
            let top = (120 - (headingHeight ?? 120)) / 2
            try await click(CGPoint(x: 12, y: 60), is: [], "where the heading paints nothing")
            try await click(CGPoint(x: 12, y: top + 10), is: ["title"], "the title")
            try await click(CGPoint(x: 12, y: 110 - top), is: ["button of the heading"], "the button of the heading")
            try await click(CGPoint(x: 40, y: 60), is: ["card 5"], "the card right of it")
            // Above a heading that is lower than its list the cards are clicked as ever.
            if headingHeight != nil { try await click(CGPoint(x: 12, y: 12), is: ["card 4"], "above the heading") }
        }

        /// No card lies under it, so what the app has behind the cards is still clicked through it.
        @Test func aHeadingInMidViewLetsClicksThrough() async throws {
            let app = HeadingApp()
            app.hasClearHeadings = true
            app.spaceBefore = 100
            let board = try await HeadedBoard(Self.model(red: 6), app: app)
            defer { board.close() }
            #expect(board.heading(0) == CGRect(x: 100, y: 0, width: 36, height: 120))
            for (y, told) in [(60.0, "behind the rows"), (10, "title")] as [(CGFloat, String)] {
                app.tapped = []
                try await board.window.click(CGPoint(x: 112, y: y))
                try await board.window.wait("\(told) is told", until: { !app.tapped.isEmpty })
                #expect(app.tapped == [told])
            }
        }

        // MARK: Closed and empty groups

        /// Groups 1 and 4 are closed, group 2 is empty. Card 1 is red: it is at 76, the headings of groups 1, 2 and 3 are
        /// at 156, 192 and 228.
        private static func closedModel() -> ListModel {
            func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0, hasField: id == 0 && $0 == 1) }) }
            return ListModel([makeGroup(0, 3), makeGroup(1, 5), makeGroup(2, 0), makeGroup(3, 1), makeGroup(4, 2)])
        }

        private static func closedApp() -> HeadingApp { HeadingApp(open: [0, 2, 3]) }

        private let pressOnRedCard = CGPoint(x: 96, y: 60)

        @Test(arguments: [1, 2]) func theHeadingOfAClosedOrEmptyGroupTakesTheCard(group: Int) async throws {
            let board = try await HeadedBoard(Self.closedModel(), app: Self.closedApp())
            defer { board.close() }
            let start = group == 1 ? 156 : 192
            #expect(board.heading(group) == CGRect(x: start, y: 0, width: 36, height: 120))
            // All of the heading counts, its left and its right half.
            for x in [start + 2, start + 34] {
                let point = CGPoint(x: x, y: 60)
                if x == start + 2 { try await board.hold(from: pressOnRedCard, at: point) } else { try await board.move(to: point) }
                #expect(board.state.line == nil && board.state.highlight == board.heading(group), "at \(x): \(board.state.highlight as Any)")
                // Below the cards, and above the round corners.
                #expect(board.tintedBlueColumns(atHeight: 113) == Array(start..<start + 36), "at \(x): \(board.tintedBlueColumns(atHeight: 113))")
            }
            let picture = try board.firstPictureAfterRelease(at: CGPoint(x: start + 34, y: 60))
            #expect(board.moves == [MoveEnd(itemID: 1, groupID: group, nextItemID: nil, wasDroppedOnHeading: true)])
            // Card 1 has left group 0: what comes after that is 40 to the left. The closed group does not show the card,
            // the open one does.
            #expect(board.columns(of: .red, of: picture) == (group == 1 ? [] : Array(188..<228)), "\(board.columns(of: .red, of: picture))")
            // Group 1: the headings of groups 1, 2 and 3 are side by side, and that of group 4 comes after the card of group 3.
            // Group 2: its card is between its heading and that of group 3.
            let headings: [Range<Int>] = group == 1 ? [0..<36, 116..<224, 264..<300] : [0..<36, 116..<188, 228..<264]
            #expect(board.blueColumns(of: picture) == headings.flatMap { Array($0) }, "\(board.blueColumns(of: picture))")
            #expect(board.state.highlight == nil && board.tintedBlueColumns(atHeight: 113).isEmpty)
        }

        /// In a list that holds nothing but a closed group, its heading is all that says where that list is seen.
        @Test func aListWithNothingButAClosedGroupTakesTheCard() async throws {
            let app = HeadingApp(open: [0])
            let board = try await HeadedBoard(Self.closedModel(), app: app, lists: [[0], [1]])
            defer { board.close() }
            #expect(board.heading(1) == CGRect(x: 0, y: 140, width: 36, height: 120))
            // Right of the heading it is the nearest thing in that list.
            try await board.hold(from: pressOnRedCard, at: CGPoint(x: 150, y: 200))
            #expect(board.state.highlight == board.heading(1), "\(board.state.highlight as Any)")
            try await board.release(at: CGPoint(x: 18, y: 200))
            #expect(board.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: nil, wasDroppedOnHeading: true)])
        }

        @Test(arguments: [LazyReorderGroupClosing.whenDragEnds, .whenPointerLeaves, .afterPointerLeaves(.milliseconds(300))])
        func aHoldOpensAClosedGroupAndItClosesAsTheAppSays(closesGroup: LazyReorderGroupClosing) async throws {
            let app = Self.closedApp()
            app.opensGroupAfter = .milliseconds(120)
            app.closesGroup = closesGroup
            app.showsMarks = true
            let board = try await HeadedBoard(Self.closedModel(), app: app)
            defer { board.close() }
            let onHeading = CGPoint(x: 174, y: 60)
            try await board.hold(from: pressOnRedCard, at: onHeading)
            try await board.window.wait("group 1 is open, and its heading is told", until: { board.card(100_000) != nil && board.columns(of: .red, atHeight: 3) == Array(156..<192) })
            #expect(board.card(100_000)?.minX == 192, "right of its heading")
            // Back over its own place.
            let away = CGPoint(x: 96, y: 60)
            try await board.move(to: away)
            switch closesGroup {
            case .whenDragEnds:
                #expect(board.card(100_000)?.minX == 192 && board.columns(of: .red, atHeight: 3) == Array(156..<192))
            case .whenPointerLeaves:
                try await board.window.wait("group 1 is closed", until: { board.state.groupsOpenedByDrag.isEmpty && board.heading(2)?.minX == 192 })
                #expect(board.columns(of: .red, atHeight: 3).isEmpty)
            case .afterPointerLeaves:
                #expect(!board.state.groupsOpenedByDrag.isEmpty, "not at once")
                try await board.window.wait("group 1 is closed", until: { board.state.groupsOpenedByDrag.isEmpty && board.heading(2)?.minX == 192 })
                #expect(board.columns(of: .red, atHeight: 3).isEmpty)
            }
            #expect(board.state.heldItemID == 1)
            let picture = try board.firstPictureAfterRelease(at: away)
            #expect(board.moves.isEmpty && board.columns(of: .red, of: picture) == Array(76..<116))
            #expect(board.columns(of: .red, atHeight: 3, of: picture).isEmpty)
            #expect(board.blueColumns(of: picture) == Array(0..<36) + Array(156..<264), "closed: \(board.blueColumns(of: picture))")
        }

        /// What the heading is told, and shows as marks: see `HeadedCardLists.heading`.
        @Test func theReaderOfAHeadingIsRight() async throws {
            let app = Self.closedApp()
            app.showsMarks = true
            app.refusingGroupIDs = [2]
            let board = try await HeadedBoard(Self.closedModel(), app: app)
            defer { board.close() }
            func wait(_ what: Comment, taken: [Int], refused: [Int]) async throws {
                try await board.window.wait(what, until: { board.columns(of: .green, atHeight: 117) == taken && board.whiteColumns(atHeight: 117) == refused })
            }
            try await wait("nothing is held", taken: [], refused: [])
            try await board.hold(from: pressOnRedCard, at: CGPoint(x: 174, y: 60))
            try await wait("over the closed group", taken: Array(156..<192), refused: [])
            try await board.move(to: CGPoint(x: 210, y: 60))
            try await wait("over the empty group, which refuses", taken: [], refused: Array(192..<228))
            #expect(board.state.highlight == nil && board.tintedBlueColumns(atHeight: 113).isEmpty)
            // An open group with cards takes nothing by its heading.
            try await board.move(to: CGPoint(x: 246, y: 60))
            try await wait("over an open group", taken: [], refused: [])
            try await board.move(to: CGPoint(x: 174, y: 60))
            try await wait("back over the closed group", taken: Array(156..<192), refused: [])
            #expect(board.columns(of: .red, atHeight: 3).isEmpty, "nothing was opened")
            let picture = try board.firstPictureAfterRelease(at: CGPoint(x: 174, y: 60))
            #expect(board.columns(of: .green, atHeight: 117, of: picture).isEmpty)
        }

        // MARK: The list stays where it stood

        /// Group 1 has 500 cards and is closed. Card 200_002, the third of group 2, is held on its heading until it is
        /// open, and the list is scrolled past it, to where group 2 stands as it did.
        private func holdPast(_ app: HeadingApp, further: CGFloat = 0) async throws -> HeadedBoard {
            func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0, hasField: id == 2 && $0 == 2) }) }
            app.opensGroupAfter = .milliseconds(30)
            let board = try await HeadedBoard(ListModel([makeGroup(0, 1), makeGroup(1, 500), makeGroup(2, 12), makeGroup(3, 500)]), app: app)
            #expect(board.card(200_002)?.minX == 228)
            try await board.hold(from: CGPoint(x: 248, y: 60), at: CGPoint(x: 94, y: 60))
            try await board.window.wait("group 1 is open", until: { board.card(100_000) != nil })
            try await board.scroll(bySteps: [CGFloat](repeating: 250, count: 80) + [further])
            #expect(board.card(200_002)?.minX == 228 - further, "500 cards further, all is where it was: \(board.card(200_002) as Any)")
            return board
        }

        /// The first picture after the release shows group 1 closed, and the list where it stood.
        @Test(arguments: [
            PastDrop(further: 0, releasedAt: 195, keptItemID: 200_001, keptStartsAt: 188, redColumns: 148..<188, nextItemID: 200_001),
            PastDrop(further: 200, releasedAt: 115, keptItemID: 200_004, keptStartsAt: 108, redColumns: 68..<108, nextItemID: 200_004),
            PastDrop(further: 200, releasedAt: 100, keptItemID: 200_003, keptStartsAt: 68, redColumns: 108..<148, nextItemID: 200_004),
            PastDrop(further: 200, releasedAt: nil, keptItemID: 200_004, keptStartsAt: 108, redColumns: 36..<68),
        ]) fileprivate func afterAGroupHasClosedTheListStandsWhereItStood(way: PastDrop) async throws {
            let app = Self.closedApp()
            app.greenItemIDs = [way.keptItemID]
            let board = try await holdPast(app, further: way.further)
            defer { board.close() }
            let release = CGPoint(x: way.releasedAt ?? -40, y: 60)
            try await board.move(to: release)
            #expect(board.card(way.keptItemID)?.minX == CGFloat(way.keptStartsAt) && !board.state.groupsOpenedByDrag.isEmpty)
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.moves == way.nextItemID.map { [MoveEnd(itemID: 200_002, groupID: 2, nextItemID: $0)] } ?? [])
            let kept = Array(way.keptStartsAt ..< way.keptStartsAt + 40)
            #expect(board.columns(of: .green, of: picture) == kept, "\(board.columns(of: .green, of: picture)) at \(board.offset)")
            #expect(board.columns(of: .red, of: picture) == Array(way.redColumns), "\(board.columns(of: .red, of: picture))")
            // Past the group, the heading of group 2 stays at the edge. Before that, the card that left from before the kept
            // one leaves all three headings one card further left: those of groups 1 and 2 are seen side by side with the
            // one that stays in view.
            #expect(board.blueColumns(of: picture) == (way.further == 0 ? Array(0..<108) : Array(0..<36)), "\(board.blueColumns(of: picture))")
            try await board.window.waitUntilStill()
            #expect(board.columns(of: .green) == kept && board.columns(of: .red) == Array(way.redColumns), "and it stays so")
        }

        // MARK: The pulse

        /// Dropped deep inside the opened group, which closes on the card: nothing that was seen is left, and the heading
        /// of that group is at the left edge, with the pulse around it.
        @Test func thePulseGoesAroundTheHeadingOfAGroupThatClosesOnTheCard() async throws {
            let app = Self.closedApp()
            app.opensGroupAfter = .milliseconds(30)
            func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0, hasField: id == 0) }) }
            let board = try await HeadedBoard(ListModel([makeGroup(0, 1), makeGroup(1, 500), makeGroup(2, 12), makeGroup(3, 500)]), app: app, showsDropPulse: true)
            defer { board.close() }
            try await board.hold(from: CGPoint(x: 56, y: 60), at: CGPoint(x: 94, y: 60))
            try await board.window.wait("group 1 is open", until: { board.card(100_000) != nil })
            try await board.scroll(bySteps: [CGFloat](repeating: 250, count: 20))
            let release = CGPoint(x: 150, y: 60)
            try await board.move(to: release)
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.moves.count == 1 && board.moves.first?.groupID == 1 && board.columns(of: .red, of: picture).isEmpty)
            // The heading of group 1 is at the edge, and that of group 2 right of it.
            #expect(board.offset == 36 && board.blueColumns(of: picture) == Array(0..<72), "\(board.offset) \(board.blueColumns(of: picture))")
            let stage = try #require(board.state.overlay)
            try await sleepUntil("the pulse is there", snapshot: { stage.startedPulses.count }, condition: { !stage.startedPulses.isEmpty })
            let pulse = try #require(stage.startedPulses.last)
            #expect(stage.startedPulses.count == 1 && pulse.row == board.heading(1) && pulse.row == CGRect(x: 0, y: 0, width: 36, height: 120), "\(pulse)")
        }

        @Test func thePulseIsAroundTheHeadingACardWasDroppedOnAndNotOverTheOneAtTheEdge() async throws {
            let board = try await HeadedBoard(Self.closedModel(), app: Self.closedApp(), showsDropPulse: true)
            defer { board.close() }
            try await board.hold(from: pressOnRedCard, at: CGPoint(x: 174, y: 60))
            let picture = try board.firstPictureAfterRelease(at: CGPoint(x: 174, y: 60))
            #expect(board.blueColumns(of: picture) == Array(0..<36) + Array(116..<224) + Array(264..<300), "\(board.blueColumns(of: picture))")
            let stage = try #require(board.state.overlay)
            try await sleepUntil("the pulse is there", snapshot: { stage.startedPulses.count }, condition: { !stage.startedPulses.isEmpty })
            let pulse = try #require(stage.startedPulses.last)
            // Around the heading of group 1, and cut off at the right edge of the heading that stays in view.
            #expect(stage.startedPulses.count == 1 && pulse.row == CGRect(x: 116, y: 0, width: 36, height: 120), "\(pulse)")
            #expect(pulse.area == CGRect(x: 36, y: 0, width: 264, height: 120), "\(pulse)")
        }

        /// Card 8, at 156, and then under the heading with its left half.
        @Test func thePulseAroundACardIsNotOverTheHeading() async throws {
            let board = try await HeadedBoard(Self.model(red: 8))
            defer { board.close() }
            try await board.scroll(to: 200)
            let stage = try #require(board.state.overlay)
            // Where its clip starts, as the list sees it: the band can't be seen left of that.
            func left() throws -> CGFloat { stage.convertFromLayer(try #require(board.state.pulses[8]?.band.clipLayer).frame).minX }
            // Held back until the end of the test: else a window that is not shown throws the pulse away.
            CATransaction.begin()
            defer { CATransaction.commit() }
            board.state.startPulse(around: 8, since: CACurrentMediaTime())
            #expect(try left() == 36)
            try await board.scroll(to: 340)
            #expect(board.card(8)?.minX == 16)
            #expect(try left() == 36)
            #expect(stage.startedPulses.last?.area.minX == 36)
        }
    }
}
