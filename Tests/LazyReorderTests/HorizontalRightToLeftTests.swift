import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private let blue = Color(red: 0, green: 0, blue: 1), green = Color(red: 0, green: 1, blue: 0)

/// What the app of a board is told by its readers.
private final class ReaderApp {
    /// By item.
    var edges: [Int: HorizontalEdge?] = [:]
    var nearestItemIDs: Set<Int> = []
    /// Every vertical edge a card was told, which in these lists there is none of.
    var verticalEdges: [VerticalEdge] = []
}

/// Horizontal lists where text runs from right to left, each 120 high with 20 between them. A card is 100 high and, where
/// its item says nothing else, 60 wide,
/// with 8 between them: card `i` of a list that is not scrolled ends `68 * i` from the right. Card 1 is red. Each card
/// paints a green strip of 6 at the edge it is told the line is at. The line of the library is blue.
private struct RightToLeftBoard: View {
    let model: ListModel
    let state: DragState<Int, Int>
    let app: ReaderApp
    /// The groups of each list.
    let lists: [[Int]]
    let drawsOwnLine: Bool

    var body: some View {
        VStack(spacing: 20) {
            ForEach(lists.indices, id: \.self) { index in list(lists[index]) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(Container(model: model, state: state, drawsOwnLine: drawsOwnLine))
        .tint(blue)
        .environment(\.layoutDirection, .rightToLeft)
    }

    private struct Container: ViewModifier {
        let model: ListModel
        let state: DragState<Int, Int>
        let drawsOwnLine: Bool

        func body(content: Content) -> some View {
            if drawsOwnLine {
                content.modifier(ReorderContainerWithDropLine<Item, Int, AnyView, AnyView>(
                    state: state, dropLine: { _ in AnyView(green) }, container: { container($0, appDrawsLine: true) }
                ))
            } else {
                content.modifier(container(state, appDrawsLine: false))
            }
        }

        private func container(_ state: DragState<Int, Int>, appDrawsLine: Bool) -> ReorderContainer<Item, Int, AnyView> {
            ReorderContainer(
                groupIDs: model.groups.map(\.id), listAxis: .horizontal, showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) },
                preview: nil, state: state, appDrawsLine: appDrawsLine
            )
        }
    }

    private func list(_ groupIDs: [Int]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(groupIDs, id: \.self) { id in
                    if let group = model.groups.first(where: { $0.id == id }) {
                        LazyReorderForEach(group.items, in: id) { card($0) }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .frame(height: 120)
    }

    private func card(_ item: Item) -> some View {
        (item.hasField ? Color(red: 1, green: 0, blue: 0) : Color.white)
            .frame(width: item.width ?? 60, height: 100)
            .overlay {
                LazyReorderRowReader { row in
                    let edge = row.dropLineHorizontalEdge
                    let _ = app.edges[item.id] = edge
                    let _ = row.isNearestToPointer ? app.nearestItemIDs.insert(item.id).memberAfterInsert : app.nearestItemIDs.remove(item.id)
                    let _ = row.dropLineEdge.map { app.verticalEdges.append($0) }
                    Color.clear.overlay(alignment: edge == .trailing ? .trailing : .leading) {
                        if edge != nil { green.frame(width: 6) }
                    }
                }
                .allowsHitTesting(false)
            }
    }
}

/// Such a board in a window of 300 by 400 that lies beside every screen, with mouse events.
private struct MouseDrivenRightToLeftBoard {
    let model: ListModel
    let app = ReaderApp()
    let window: MouseDrivenWindow
    var state: DragState<Int, Int> { window.state }

    /// - Parameters:
    ///   - lists: the items of each group of each list. The groups are numbered through, from 0.
    ///   - width: of the card of an item. `nil`: as wide as all.
    init(_ lists: [[[Int]]], drawsOwnLine: Bool = false, width: (Int) -> CGFloat? = { _ in nil }) async throws {
        var groups: [ItemGroup] = [], groupIDs: [[Int]] = []
        for itemGroups in lists {
            groupIDs.append(itemGroups.indices.map { groups.count + $0 })
            for ids in itemGroups {
                groups.append(ItemGroup(id: groups.count, items: ids.map { Item(id: $0, width: width($0), hasField: $0 == 1) }))
            }
        }
        let model = ListModel(groups), state = DragState<Int, Int>(), app = self.app, idsByList = groupIDs
        self.model = model
        window = MouseDrivenWindow(state) { RightToLeftBoard(model: model, state: state, app: app, lists: idsByList, drawsOwnLine: drawsOwnLine) }
        try await window.waitUntilStill()
    }

    var order: [[Int]] { model.groups.map { $0.items.map(\.id) } }

    func hold(from start: CGPoint, at point: CGPoint) async throws {
        try await window.send(.leftMouseDown, start)
        try await window.send(.leftMouseDragged, point)
        try await window.send(.leftMouseDragged, point)
    }

    func release(at point: CGPoint) async throws { try await window.send(.leftMouseUp, point) }

    func columns(of paint: HiddenWindowList.PixelColor, atHeight y: Int) -> [Int] {
        let picture = HiddenWindowList.renderedImage(of: window.host)
        return (0..<300).filter { HiddenWindowList.color(x: $0, y: y, of: picture) == paint }
    }

    /// The columns of the tint at 15 %, as behind an empty group that takes the item.
    func tintedColumns(atHeight y: Int) -> [Int] {
        let picture = HiddenWindowList.renderedImage(of: window.host)
        return (0..<300).filter { x in
            guard let color = picture.colorAt(x: x, y: y) else { return false }
            return color.blueComponent > color.redComponent + 0.3 && abs(color.alphaComponent - 0.15) < 0.03
        }
    }

    func close() { window.close() }
}

/// From group to group: where the red card is let go, what is to be the order then, and where that card is then seen.
private struct MirroredGroupDrop: Sendable, CustomTestStringConvertible {
    let groups: [[Int]]
    let pressedAt, releasedAt: CGFloat
    let after: [[Int]]
    let redStartsAt: Int
    /// Where the empty group starts that takes the card. `nil`: a line shows.
    var emptyGroupStartsAt: CGFloat?
    var testDescription: String { "\(groups) let go at \(releasedAt)" }
}

/// Where text runs from right to left a horizontal list starts at the right. In the suite of the other lists, so that they
/// take turns. The tests of lists from left to right, mirrored: points and pixels are those of the window, counted from its
/// left, and what the library keeps of a list is in list space, where `minY` is the right side of a card, below 0.
extension HiddenWindowListTests {
    @Suite struct HorizontalRightToLeftTests {
        @Test func onlyAHorizontalListIsTurnedRound() {
            #expect(ListDirection(.horizontal, in: .rightToLeft) == .leftward && ListDirection(.horizontal, in: .leftToRight) == .rightward)
            #expect(ListDirection(.vertical, in: .rightToLeft) == .downward && ListDirection(.vertical, in: .leftToRight) == .downward)
        }

        // MARK: Before and after an item

        private func cardList(cardCount: Int = 40, cardWidth: CGFloat = 60, spacing: CGFloat = 8, showsDropPulse: Bool = false) async throws -> MouseDrivenCardList {
            try await MouseDrivenCardList(cardWidth: cardWidth, spacing: spacing, showsDropPulse: showsDropPulse, layoutDirection: .rightToLeft, cardCount: cardCount)
        }

        private let pressOnRedCard = CGPoint(x: 202, y: 200)

        /// Card 3 is from 36 to 96. Over its right half the place is before it, over its left half after it.
        @Test(arguments: [(70.0, 100.0, 3), (50.0, 32.0, 4)]) func theLineStandsOnTheSideOfTheCardThatItsHalfSays(x: CGFloat, middle: CGFloat, nextItemID: Int) async throws {
            let list = try await cardList()
            defer { list.close() }
            try await list.hold(from: pressOnRedCard, at: CGPoint(x: x, y: 240))
            #expect(list.state.heldItemID == 1)
            #expect(list.state.drawnLine == CGRect(x: middle - 1, y: 150, width: 2, height: 100), "\(list.state.drawnLine as Any)")
            #expect(list.pixels(of: .green) == [Int(middle) - 1, Int(middle)], "\(list.pixels(of: .green))")
            #expect(list.pixels(of: .dimmedRed) == Array(172..<232))
            let stage = try #require(list.state.overlay), picture = try #require(stage.shownPictureLayer)
            // Held where it was taken: it does not jump as it is picked up.
            #expect(stage.convertFromLayer(picture.frame) == CGRect(x: x - 30, y: 190, width: 60, height: 100))
            try await list.release(at: CGPoint(x: x, y: 240))
            #expect(list.nextItemIDs == [nextItemID])
        }

        /// The first card, at the right, and the last one of three, with nothing left of it: there the item goes to the end.
        @Test(arguments: [(280.0, 299.0, 0), (30.0, 104.0, nil)] as [(CGFloat, CGFloat, Int?)])
        func theStartAndTheEndOfAShortListTakeTheCard(x: CGFloat, middle: CGFloat, nextItemID: Int?) async throws {
            let list = try await cardList(cardCount: 3)
            defer { list.close() }
            #expect(list.pixels(of: .red) == Array(172..<232))
            try await list.hold(from: pressOnRedCard, at: CGPoint(x: x, y: 240))
            #expect(list.state.heldItemID == 1)
            #expect(list.state.drawnLine?.midX == middle, "\(list.state.drawnLine as Any)")
            try await list.release(at: CGPoint(x: x, y: 240))
            #expect(list.nextItemIDs == [nextItemID])
        }

        /// Cards 0 and 3 are 80 wide, card 2 is 40: card 3 is from 16 to 96.
        @Test(arguments: [(70.0, 100.0, 3), (40.0, 12.0, 4)]) func cardsOfDifferentWidthsAreCutInTheirOwnHalves(x: CGFloat, middle: CGFloat, nextItemID: Int) async throws {
            let list = try await cardList()
            defer { list.close() }
            list.model.groups[0].items[0].width = 80
            list.model.groups[0].items[2].width = 40
            list.model.groups[0].items[3].width = 80
            try await sleepUntil("the cards are as wide as said", stillTurns: 3, snapshot: { DragSnapshot(list.state) }, condition: { list.state.rowRecords[3]?.row?.frame.height == 80 }, turn: list.turn)
            try await list.hold(from: CGPoint(x: 182, y: 200), at: CGPoint(x: x, y: 240))
            #expect(list.state.heldItemID == 1 && list.state.drawnLine?.midX == middle, "\(list.state.drawnLine as Any)")
            try await list.release(at: CGPoint(x: x, y: 240))
            #expect(list.nextItemIDs == [nextItemID])
        }

        /// Card 0, right of all that is looked at, gets wider in an animation of the app.
        @Test func theLineAndTheDimmedCardFollowACardWhoseWidthTheAppAnimates() async throws {
            let list = try await cardList()
            defer { list.close() }
            try await list.hold(from: pressOnRedCard, at: CGPoint(x: 50, y: 240))
            let layer = try #require(list.state.overlay?.shownPictureLayer), picture = layer.frame
            let progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { list.model.groups[0].items[0].width = 100 }
            // Card 3 ends at 96 and what card 0 has got less. The pointer at 50 is left or right of its middle.
            for (fraction, shift, middle) in [(0.25, 10, 22), (0.5, 20, 80), (0.75, 30, 70), (1, 40, 60)] {
                progress.fraction.withLock { $0 = fraction }
                try await sleepUntil(
                    "card 0 is \(60 + shift) wide and the line follows", stillTurns: 3, snapshot: { DragSnapshot(list.state) },
                    condition: { list.pixels(of: .dimmedRed).first == 172 - shift && list.pixels(of: .green) == [middle - 1, middle] }, turn: list.turn
                )
                #expect(list.pixels(of: .dimmedRed) == Array(172 - shift ..< 232 - shift))
            }
            #expect(list.state.overlay?.shownPictureLayer === layer && layer.frame == picture)
        }

        /// Cards 80 wide with no space: card 3 is cut off at the left side.
        @Test func atTheCutOffEndOfTheListTheLineIsMovedInAndTheCardLandsThere() async throws {
            let list = try await cardList(cardWidth: 80, spacing: 0)
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 260, y: 200), at: CGPoint(x: 1, y: 240))
            #expect(list.state.drawnLine == CGRect(x: 0, y: 150, width: 2, height: 100), "\(list.state.drawnLine as Any)")
            try await list.release(at: CGPoint(x: 1, y: 240))
            #expect(list.nextItemIDs == [4])
        }

        @Test func aListWhoseTextDirectionChangesLetsGoOfTheHeldCard() async throws {
            let list = try await cardList()
            defer { list.close() }
            try await list.hold(from: pressOnRedCard, at: CGPoint(x: 50, y: 240))
            #expect(list.state.heldItemID == 1)
            list.settings.layoutDirection = .leftToRight
            try await list.window.wait("the card is let go", until: { list.state.heldItemID == nil })
            #expect(list.state.drawnLine == nil && list.state.overlay?.shownPictureLayer == nil)
            try await list.release(at: CGPoint(x: 50, y: 240))
            #expect(list.model.moves.isEmpty)
        }

        // MARK: The drop and its pulse

        @Test func theFirstPictureAfterADropShowsTheNewOrderAndThePulseIsAroundTheCard() async throws {
            let list = try await cardList(showsDropPulse: true)
            defer { list.close() }
            try await list.hold(from: pressOnRedCard, at: CGPoint(x: 50, y: 240))
            let picture = try list.firstPictureAfterRelease(at: CGPoint(x: 50, y: 240))
            #expect(list.itemIDs.prefix(5) == [0, 2, 3, 1, 4])
            #expect(list.pixels(of: .red, of: picture) == Array(36..<96), "\(list.pixels(of: .red, of: picture))")
            #expect(list.pixels(of: .dimmedRed, of: picture).isEmpty && list.pixels(of: .green, of: picture).isEmpty)
            #expect(list.state.overlay?.shownPictureLayer == nil)
            try await sleepUntil("the pulse is started", snapshot: { list.state.overlay?.startedPulses.count }, condition: { list.state.overlay?.startedPulses.count == 1 })
            let pulse = try #require(list.state.overlay?.startedPulses.first)
            #expect(pulse.row == CGRect(x: 36, y: 150, width: 60, height: 100) && pulse.area == CGRect(x: 0, y: 0, width: 300, height: 400), "\(pulse)")
        }

        /// Card 0, right of the one with the pulse, gets wider in an animation of the app.
        @Test func thePulseGoesAlongWithItsCard() async throws {
            let list = try await cardList()
            defer { list.close() }
            let stage = try #require(list.state.overlay), progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { list.model.groups[0].items[0].width = 100 }
            for (fraction, shift) in [(0.5, 20), (1.0, 40)] {
                list.state.startPulse(around: 1, since: CACurrentMediaTime())
                let clip = try #require(list.state.pulses[1]?.band.clipLayer), band = try #require(clip.sublayers?.first)
                #expect(stage.convertFromLayer(clip.frame) == CGRect(x: 0, y: -12, width: 300, height: 424))
                progress.fraction.withLock { $0 = fraction }
                // In list space the top of a row is its right side, below 0.
                try await sleepUntil(
                    "card 0 is \(60 + shift) wide", interval: .milliseconds(2), snapshot: { list.state.rowRecords[1]?.row?.frame },
                    condition: { list.state.rowRecords[1]?.row?.frame.minY == CGFloat(shift - 232) }, turn: list.window.host.layoutSubtreeIfNeeded
                )
                #expect(clip.superlayer != nil, "the pulse is still there")
                #expect(stage.convertFromLayer(CGRect(origin: clip.convert(band.position, to: stage.layer), size: .zero)).origin == CGPoint(x: 202 - CGFloat(shift), y: 200))
            }
        }

        // MARK: What a view of the app is told

        /// Card 3 is from 36 to 96: before it is its right side, which is its leading one.
        @Test(arguments: [(80.0, HorizontalEdge.leading, 90, 100), (50.0, .trailing, 36, 32)] as [(CGFloat, HorizontalEdge, Int, Int)])
        func theReaderOfACardTellsTheEdgeInReadingDirection(x: CGFloat, edge: HorizontalEdge, stripStartsAt: Int, lineMiddle: Int) async throws {
            let board = try await MouseDrivenRightToLeftBoard([[Array(0..<6)]])
            defer { board.close() }
            // Low in the list, so that the picture leaves the top of it free.
            let point = CGPoint(x: x, y: 115)
            try await board.hold(from: CGPoint(x: 202, y: 60), at: point)
            #expect(board.state.heldItemID == 1)
            try await board.window.wait("card 3 is told", until: { board.app.edges[3] == edge })
            #expect(board.app.edges.filter { $0.value != nil }.keys.sorted() == [3] && board.app.nearestItemIDs == [3] && board.app.verticalEdges.isEmpty)
            // The strip of the card, and the line of the library. Above the picture.
            #expect(board.columns(of: .green, atHeight: 14) == Array(stripStartsAt ..< stripStartsAt + 6), "\(board.columns(of: .green, atHeight: 14))")
            #expect(board.state.drawnLine?.midX == CGFloat(lineMiddle), "\(board.state.drawnLine as Any)")
        }

        @Test func aLineOfTheAppsOwnStandsUprightWhereTheLibrarysDoes() async throws {
            let board = try await MouseDrivenRightToLeftBoard([[Array(0..<6)]], drawsOwnLine: true)
            defer { board.close() }
            try await board.hold(from: CGPoint(x: 202, y: 60), at: CGPoint(x: 80, y: 115))
            #expect(board.state.drawnLine == CGRect(x: 99, y: 10, width: 2, height: 100), "\(board.state.drawnLine as Any)")
            #expect(board.columns(of: .green, atHeight: 14) == [90, 91, 92, 93, 94, 95, 99, 100], "the strip and the app's line: \(board.columns(of: .green, atHeight: 14))")
        }

        // MARK: Groups, empty groups and two lists

        @Test(arguments: [
            MirroredGroupDrop(groups: [[1, 2], [], [3, 4]], pressedAt: 270, releasedAt: 148, after: [[2], [1], [3, 4]], redStartsAt: 172, emptyGroupStartsAt: 132),
            MirroredGroupDrop(groups: [[1, 2], [], [3, 4]], pressedAt: 270, releasedAt: 110, after: [[2], [], [1, 3, 4]], redStartsAt: 132),
            MirroredGroupDrop(groups: [[], [1, 2]], pressedAt: 230, releasedAt: 290, after: [[1], [2]], redStartsAt: 240, emptyGroupStartsAt: 268),
        ]) fileprivate func aCardGoesToAnotherGroupOfItsList(way: MirroredGroupDrop) async throws {
            let board = try await MouseDrivenRightToLeftBoard([way.groups])
            defer { board.close() }
            let release = CGPoint(x: way.releasedAt, y: 60)
            try await board.hold(from: CGPoint(x: way.pressedAt, y: 60), at: release)
            #expect(board.state.heldItemID == 1)
            let area = way.emptyGroupStartsAt.map { CGRect(x: $0, y: 0, width: 32, height: 120) }
            #expect(board.state.highlight == area && (board.state.drawnLine == nil) == (area != nil), "\(board.state.highlight as Any)")
            #expect(board.tintedColumns(atHeight: 112) == way.emptyGroupStartsAt.map { Array(Int($0) ..< Int($0) + 32) } ?? [], "\(board.tintedColumns(atHeight: 112))")
            try await board.release(at: release)
            #expect(board.order == way.after && board.model.moves.count == 1)
            try await board.window.waitUntilStill()
            #expect(board.columns(of: .red, atHeight: 20) == Array(way.redStartsAt ..< way.redStartsAt + 60), "\(board.columns(of: .red, atHeight: 20))")
        }

        /// To a list below: before its card, and into one with nothing in it.
        @Test(arguments: [([3], 290, [1, 3]), ([], 60, [1])] as [([Int], CGFloat, [Int])]) func aCardGoesToAnotherList(other: [Int], x: CGFloat, after: [Int]) async throws {
            let board = try await MouseDrivenRightToLeftBoard([[[1, 2]], [other]])
            defer { board.close() }
            let release = CGPoint(x: x, y: 200)
            try await board.hold(from: CGPoint(x: 270, y: 60), at: release)
            #expect(board.state.heldItemID == 1)
            if other.isEmpty {
                // All of the list, as it holds nothing else.
                #expect(board.state.highlight == CGRect(x: 0, y: 140, width: 300, height: 120), "\(board.state.highlight as Any)")
            } else {
                #expect(board.state.drawnLine?.midX == 299, "\(board.state.drawnLine as Any)")
            }
            try await board.release(at: release)
            #expect(board.order == [[2], after])
            try await board.window.waitUntilStill()
            #expect(board.columns(of: .red, atHeight: 160) == Array(240..<300), "\(board.columns(of: .red, atHeight: 160))")
        }

        /// Both lists have cards of many widths and are scrolled on. Where the items of such a list change, SwiftUI shows
        /// its start again: each of the two is put back by its first cards. Those after the taken one close up, also where the
        /// taken one was the first that is seen.
        @Test(arguments: [false, true]) func aCardThatGoesToAnotherListOfCardsOfManyWidthsLeavesBothWhereTheyStood(isFirstSeen: Bool) async throws {
            let board = try await MouseDrivenRightToLeftBoard([[Array(0..<40)], [Array(100..<140)]], width: { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] })
            defer { board.close() }
            func scrollViews(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
            for view in scrollViews(in: board.window.host) {
                for _ in 0..<5 {
                    view.contentView.scroll(to: CGPoint(x: view.contentView.bounds.minX - 100, y: view.contentView.bounds.minY))
                    view.reflectScrolledClipView(view.contentView)
                    try await board.window.waitUntilStill()
                }
            }
            /// Where the cards of a group are seen from left to right.
            func seen(inGroup group: Int) -> [Int: CGRect] {
                board.state.rowRecords.compactMapValues { record in
                    record.row.flatMap { $0.group == group ? ListDirection.leftward.fromListSpace($0.frame) : nil }
                }.filter { $0.value.maxX > 0 && $0.value.minX < 300 }
            }
            let source = seen(inGroup: 0), destination = seen(inGroup: 1)
            let inside = source.filter { $0.value.minX > 20 && $0.value.maxX < 150 }
            let taken = try #require(isFirstSeen ? source.max { $0.value.maxX < $1.value.maxX } : inside.min { $0.key < $1.key })
            let beside = try #require(destination.filter { $0.value.midX > 60 && $0.value.midX < 200 }.min { $0.key < $1.key })
            // Its right half: before it.
            let release = CGPoint(x: beside.value.maxX - 4, y: 200)
            try await board.hold(from: CGPoint(x: (max(taken.value.minX, 0) + min(taken.value.maxX, 300)) / 2, y: 60), at: release)
            #expect(board.state.heldItemID == taken.key)
            try await board.release(at: release)
            try await board.window.waitUntilStill()
            #expect(board.order[1].firstIndex(of: taken.key) == board.order[1].firstIndex(of: beside.key).map { $0 - 1 })
            // The cards right of the place in each list, which nothing comes or goes before, are where they were.
            let sourceNow = seen(inGroup: 0), destinationNow = seen(inGroup: 1)
            let rightOfTaken = source.filter { $0.value.minX >= taken.value.maxX - 0.5 }, rightOfPlace = destination.filter { $0.value.minX >= beside.value.maxX - 0.5 }
            #expect(rightOfTaken.isEmpty == isFirstSeen && rightOfTaken.allSatisfy { sourceNow[$0.key] == $0.value }, "\(rightOfTaken) \(sourceNow)")
            // Those after it close up by its width and the space between two cards.
            let closedUp = source.filter { $0.value.maxX <= taken.value.minX + 0.5 }.compactMap { id, frame in sourceNow[id].map { $0.minX - frame.minX } }
            #expect(!closedUp.isEmpty && closedUp.allSatisfy { abs($0 - taken.value.width - 8) < 1 }, "\(taken) \(closedUp) \(sourceNow)")
            #expect(!rightOfPlace.isEmpty && rightOfPlace.allSatisfy { destinationNow[$0.key] == $0.value }, "\(rightOfPlace) \(destinationNow)")
            #expect(destinationNow[taken.key].map { abs($0.maxX - beside.value.maxX) < 1 } == true, "\(destinationNow[taken.key] as Any)")
        }

        // MARK: Headings, and groups that are closed

        /// Two groups, of `first` cards 40 wide and of 30, from item 0 and from item 100. One card is red. The headings are
        /// 36 wide and stay at the right edge.
        private func headedBoard(red redItemID: Int, first: Int = 20, app: HeadingApp = HeadingApp()) async throws -> HeadedBoard {
            let model = ListModel([
                ItemGroup(id: 0, items: (0..<first).map { Item(id: $0, hasField: $0 == redItemID) }),
                ItemGroup(id: 1, items: (100..<130).map { Item(id: $0, hasField: $0 == redItemID) }),
            ])
            return try await HeadedBoard(model, app: app, layoutDirection: .rightToLeft)
        }

        /// Scrolled so far from its start, as a wheel does it. It is at its start when this is asked.
        private func scrollFromStart(_ board: HeadedBoard, by distance: CGFloat) async throws {
            try await board.scroll(to: board.offset - distance)
        }

        /// Scrolled by 200 card 4 lies under the heading, and card 5 starts left of it.
        @Test func overAPinnedHeadingThePlaceIsLeftOfIt() async throws {
            let board = try await headedBoard(red: 6)
            defer { board.close() }
            try await scrollFromStart(board, by: 200)
            #expect(board.heading(0) == CGRect(x: 264, y: 0, width: 36, height: 120) && board.blueColumns() == Array(264..<300))
            let point = CGPoint(x: 288, y: 60)
            try await board.hold(from: CGPoint(x: board.card(6)!.midX, y: 60), at: point)
            #expect(board.state.heldItemID == 6 && board.state.drawnLine?.midX == 263, "\(board.state.drawnLine as Any)")
            // Above the picture: the line, left of the heading.
            #expect(board.columns(of: .green, atHeight: 14) == [262, 263], "\(board.columns(of: .green, atHeight: 14))")
            let picture = try board.firstPictureAfterRelease(at: point)
            #expect(board.moves == [MoveEnd(itemID: 6, groupID: 0, nextItemID: 5)])
            #expect(board.columns(of: .red, of: picture) == Array(224..<264), "\(board.columns(of: .red, of: picture))")
            #expect(board.blueColumns(of: picture) == Array(264..<300))
        }

        /// Card 4 from 244 to 284, the right half of it under the heading.
        @Test func aPressOnAPinnedHeadingTakesNothingAndOneLeftOfItTakesWhatIsSeenOfTheCard() async throws {
            let board = try await headedBoard(red: 4)
            defer { board.close() }
            try await scrollFromStart(board, by: 180)
            #expect(board.card(4) == CGRect(x: 244, y: 10, width: 40, height: 100) && board.columns(of: .red) == Array(244..<264))
            try await board.hold(from: CGPoint(x: 280, y: 60), at: CGPoint(x: 100, y: 60))
            #expect(board.state.heldItemID == nil && board.state.drawnLine == nil && board.state.overlay?.shownPictureLayer == nil)
            try await board.release(at: CGPoint(x: 100, y: 60))
            #expect(board.moves.isEmpty)
            try await board.hold(from: CGPoint(x: 260, y: 60), at: CGPoint(x: 100, y: 60))
            #expect(board.state.heldItemID == 4 && board.state.heldPicture?.size == CGSize(width: 20, height: 100) && board.state.heldPicture?.grabPoint.x == 16)
            // The line, above the picture, hides its first column.
            #expect(board.columns(of: .red) == Array(85..<104) && board.columns(of: .green) == [83, 84], "\(board.columns(of: .red)) \(board.columns(of: .green))")
            try await board.release(at: CGPoint(x: 260, y: 60))
            #expect(board.moves.isEmpty)
        }

        @Test func whileOneHeadingPushesAnotherTheLeftEdgeCounts() async throws {
            let board = try await headedBoard(red: 101, first: 3)
            defer { board.close() }
            try await scrollFromStart(board, by: 150)
            // The first heading is pushed out to the right, and the next one is in the list.
            #expect(board.heading(0)?.minX == 294 && board.heading(1)?.minX == 258 && board.card(101)?.minX == 178, "\(board.heading(0) as Any) \(board.heading(1) as Any)")
            #expect(board.blueColumns() == Array(258..<300))
            try await board.hold(from: CGPoint(x: 297, y: 60), at: CGPoint(x: 100, y: 60))
            #expect(board.state.heldItemID == nil, "card 2 lies under it")
            try await board.release(at: CGPoint(x: 100, y: 60))
            try await board.hold(from: CGPoint(x: 200, y: 60), at: CGPoint(x: 297, y: 60))
            #expect(board.state.heldItemID == 101 && board.state.drawnLine?.midX == 293, "\(board.state.drawnLine as Any)")
            // The next one has come to the edge: from then on it is the one that covers.
            try await board.scroll(to: board.offset - 5)
            try await board.move(to: CGPoint(x: 288, y: 60))
            #expect(board.state.drawnLine?.midX == 262, "\(board.state.drawnLine as Any)")
            try await board.release(at: CGPoint(x: 288, y: 60))
            #expect(board.moves == [MoveEnd(itemID: 101, groupID: 1, nextItemID: 100)])
        }

        @Test func aCardDroppedOnAPinnedHeadingIsSeenLeftOfIt() async throws {
            let board = try await headedBoard(red: 5)
            defer { board.close() }
            // Card 0 lies under the heading, the red one far left.
            try await scrollFromStart(board, by: 40)
            let release = CGPoint(x: 288, y: 60)
            try await board.hold(from: CGPoint(x: board.card(5)!.midX, y: 60), at: release)
            #expect(board.state.drawnLine?.midX == 263, "\(board.state.drawnLine as Any)")
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.moves == [MoveEnd(itemID: 5, groupID: 0, nextItemID: 1)])
            #expect(board.columns(of: .red, of: picture) == Array(224..<264), "\(board.columns(of: .red, of: picture)) \(board.card(5) as Any)")
            #expect(board.blueColumns(of: picture).filter { $0 >= 100 } == Array(264..<300))
        }

        @Test func aClickOnAPinnedHeadingOverCardsReachesNoCard() async throws {
            let app = HeadingApp()
            app.hasClearHeadings = true
            let board = try await headedBoard(red: 6, app: app)
            defer { board.close() }
            try await scrollFromStart(board, by: 200)
            #expect(board.card(4)?.minX == 264 && board.heading(0)?.minX == 264, "card 4 lies under the heading")
            func click(_ point: CGPoint, is told: [String], _ name: String) async throws {
                app.tapped = []
                try await board.window.click(point)
                if !told.isEmpty { try await board.window.wait("\(name) is told", until: { !app.tapped.isEmpty }) }
                #expect(app.tapped == told, "a click on \(name)")
                #expect(board.window.scrollViewUnderTheWheel(at: point) === board.scrollViews[0], "the wheel on \(name)")
            }
            try await click(CGPoint(x: 288, y: 60), is: [], "where the heading paints nothing")
            try await click(CGPoint(x: 288, y: 10), is: ["title"], "the title")
            try await click(CGPoint(x: 288, y: 110), is: ["button of the heading"], "the button of the heading")
            try await click(CGPoint(x: 260, y: 60), is: ["card 5"], "the card left of it")
        }

        /// Its headings stay where they are, as nothing can be scrolled. Their blank part still lets nothing through.
        @Test func aClickOnTheHeadingOfAShortListReachesNothingBehindIt() async throws {
            let app = HeadingApp()
            app.hasClearHeadings = true
            let model = ListModel([ItemGroup(id: 0, items: [Item(id: 0), Item(id: 1)])])
            let board = try await HeadedBoard(model, app: app, layoutDirection: .rightToLeft)
            defer { board.close() }
            #expect(board.heading(0)?.maxX == 300 && board.card(1)!.minX > 100)
            try await board.window.click(CGPoint(x: 282, y: 10))
            try await board.window.wait("the title is told", until: { !app.tapped.isEmpty })
            app.tapped = []
            try await board.window.click(CGPoint(x: 282, y: 60))
            try await board.window.click(CGPoint(x: board.card(1)!.midX, y: 60))
            try await board.window.wait("the card is told", until: { app.tapped.contains("card 1") })
            #expect(app.tapped == ["card 1"])
        }

        /// Groups 1 and 4 are closed, group 2 is empty. Card 1 is red: it is from 184 to 224, the headings of groups 1, 2
        /// and 3 end at 144, 108 and 72.
        private static func closedModel() -> ListModel {
            func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0, hasField: id == 0 && $0 == 1) }) }
            return ListModel([makeGroup(0, 3), makeGroup(1, 5), makeGroup(2, 0), makeGroup(3, 1), makeGroup(4, 2)])
        }

        private let pressOnRedCardAfterHeading = CGPoint(x: 204, y: 60)

        @Test(arguments: [1, 2]) func theHeadingOfAClosedOrEmptyGroupTakesTheCard(group: Int) async throws {
            let board = try await HeadedBoard(Self.closedModel(), app: HeadingApp(open: [0, 2, 3]), layoutDirection: .rightToLeft)
            defer { board.close() }
            let start = group == 1 ? 108 : 72
            #expect(board.heading(group) == CGRect(x: start, y: 0, width: 36, height: 120))
            // All of the heading counts, its right and its left half.
            for x in [start + 34, start + 2] {
                let point = CGPoint(x: x, y: 60)
                if x == start + 34 { try await board.hold(from: pressOnRedCardAfterHeading, at: point) } else { try await board.move(to: point) }
                #expect(board.state.line == nil && board.state.highlight == board.heading(group), "at \(x): \(board.state.highlight as Any)")
                #expect(board.tintedBlueColumns(atHeight: 113) == Array(start..<start + 36), "at \(x): \(board.tintedBlueColumns(atHeight: 113))")
            }
            let picture = try board.firstPictureAfterRelease(at: CGPoint(x: start + 2, y: 60))
            #expect(board.moves == [MoveEnd(itemID: 1, groupID: group, nextItemID: nil, wasDroppedOnHeading: true)])
            #expect(board.columns(of: .red, of: picture) == (group == 1 ? [] : Array(72..<112)), "\(board.columns(of: .red, of: picture))")
            let headings: [Range<Int>] = group == 1 ? [0..<36, 76..<184, 264..<300] : [36..<72, 112..<184, 264..<300]
            #expect(board.blueColumns(of: picture) == headings.flatMap { Array($0) }, "\(board.blueColumns(of: picture))")
        }

        @Test func aHoldOpensAClosedGroupAndItClosesAsThePointerLeaves() async throws {
            let app = HeadingApp(open: [0, 2, 3])
            app.opensGroupAfter = .milliseconds(120)
            app.closesGroup = .whenPointerLeaves
            app.showsMarks = true
            let board = try await HeadedBoard(Self.closedModel(), app: app, layoutDirection: .rightToLeft)
            defer { board.close() }
            try await board.hold(from: pressOnRedCardAfterHeading, at: CGPoint(x: 126, y: 60))
            try await board.window.wait("group 1 is open, and its heading is told", until: { board.card(100_000) != nil && board.columns(of: .red, atHeight: 3) == Array(108..<144) })
            #expect(board.card(100_000)?.maxX == 108, "left of its heading")
            // Back over its own place.
            let away = CGPoint(x: 204, y: 60)
            try await board.move(to: away)
            try await board.window.wait("group 1 is closed", until: { board.state.groupsOpenedByDrag.isEmpty && board.heading(2)?.maxX == 108 })
            #expect(board.columns(of: .red, atHeight: 3).isEmpty && board.state.heldItemID == 100_000 / 100_000)
            let picture = try board.firstPictureAfterRelease(at: away)
            #expect(board.moves.isEmpty && board.columns(of: .red, of: picture) == Array(184..<224))
            #expect(board.blueColumns(of: picture) == Array(36..<144) + Array(264..<300), "closed: \(board.blueColumns(of: picture))")
        }

        /// Group 1 has 40 cards and is closed. Card 200_002, the third of group 2, is held on its heading until it is
        /// open, and the list is scrolled past it, to where group 2 stands as it did. Let go there, group 1 closes.
        @Test func afterAGroupHasClosedTheListStandsWhereItStood() async throws {
            func makeGroup(_ id: Int, _ count: Int) -> ItemGroup { ItemGroup(id: id, items: (0..<count).map { Item(id: id * 100_000 + $0, hasField: id == 2 && $0 == 2) }) }
            let app = HeadingApp(open: [0, 2, 3])
            app.opensGroupAfter = .milliseconds(30)
            app.greenItemIDs = [200_001]
            let board = try await HeadedBoard(ListModel([makeGroup(0, 1), makeGroup(1, 40), makeGroup(2, 12), makeGroup(3, 40)]), app: app, layoutDirection: .rightToLeft)
            defer { board.close() }
            #expect(board.card(200_002)?.maxX == 72)
            try await board.hold(from: CGPoint(x: 52, y: 60), at: CGPoint(x: 206, y: 60))
            try await board.window.wait("group 1 is open", until: { board.card(100_000) != nil })
            // Not so many steps as it takes in a list from left to right: SwiftUI's guess of the widths changes on the way,
            // and it shows another part of the list then.
            for _ in 0..<200 where board.card(200_002) == nil { try await board.scroll(bySteps: [-250]) }
            for _ in 0..<5 { try await board.scroll(bySteps: [(board.card(200_002)?.maxX ?? 72) - 72]) }
            #expect(board.card(200_002)?.maxX == 72, "40 cards further, all is where it was: \(board.card(200_002) as Any)")
            let release = CGPoint(x: 105, y: 60)
            try await board.move(to: release)
            #expect(board.card(200_001)?.minX == 72 && !board.state.groupsOpenedByDrag.isEmpty)
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.moves == [MoveEnd(itemID: 200_002, groupID: 2, nextItemID: 200_001)])
            #expect(board.columns(of: .green, of: picture) == Array(72..<112), "\(board.columns(of: .green, of: picture)) at \(board.offset)")
            #expect(board.columns(of: .red, of: picture) == Array(112..<152), "\(board.columns(of: .red, of: picture))")
            #expect(board.blueColumns(of: picture) == Array(192..<300), "\(board.blueColumns(of: picture))")
            try await board.window.waitUntilStill()
            #expect(board.columns(of: .green) == Array(72..<112) && board.columns(of: .red) == Array(112..<152), "and it stays so")
        }

        @Test func thePulseIsAroundTheHeadingACardWasDroppedOnAndNotOverTheOneAtTheEdge() async throws {
            let board = try await HeadedBoard(Self.closedModel(), app: HeadingApp(open: [0, 2, 3]), showsDropPulse: true, layoutDirection: .rightToLeft)
            defer { board.close() }
            let point = CGPoint(x: 126, y: 60)
            try await board.hold(from: pressOnRedCardAfterHeading, at: point)
            _ = try board.firstPictureAfterRelease(at: point)
            let stage = try #require(board.state.overlay)
            try await sleepUntil("the pulse is there", snapshot: { stage.startedPulses.count }, condition: { !stage.startedPulses.isEmpty })
            let pulse = try #require(stage.startedPulses.last)
            // Around the heading of group 1, and cut off at the left edge of the heading that stays in view.
            #expect(stage.startedPulses.count == 1 && pulse.row == CGRect(x: 148, y: 0, width: 36, height: 120), "\(pulse)")
            #expect(pulse.area == CGRect(x: 0, y: 0, width: 264, height: 120), "\(pulse)")
        }

        /// Cards of many widths, scrolled more than a view from its start, with cards after what is seen. Item 100 is alone in
        /// its group, or its group has no card.
        @Test(arguments: [false, true]) func aDropThatNoRowOfItsPlaceSpeaksForLeavesAListOfManyWidthsWhereItStood(isIntoEmptyGroup: Bool) async throws {
            let board = try await MouseDrivenRightToLeftBoard(
                [[Array(0..<10), isIntoEmptyGroup ? [] : [100], Array(200..<212)]], width: { [56, 60, 64][$0 % 3] }
            )
            defer { board.close() }
            func scrollViews(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
            let list = try #require(scrollViews(in: board.window.host).first)
            func seen() -> [Int: CGRect] {
                board.state.rowRecords.compactMapValues { record in record.row.map { ListDirection.leftward.fromListSpace($0.frame) } }
                    .filter { $0.value.maxX > 0 && $0.value.minX < 300 }
            }
            /// On until this card is seen.
            func scroll(untilSeen id: Int) async throws {
                for _ in 0..<80 where seen()[id].map({ $0.minX < 30 || $0.maxX > 300 }) ?? true {
                    list.contentView.scroll(to: CGPoint(x: list.contentView.bounds.minX - 60, y: list.contentView.bounds.minY))
                    list.reflectScrolledClipView(list.contentView)
                    try await board.window.waitUntilStill()
                }
            }
            try await scroll(untilSeen: isIntoEmptyGroup ? 9 : 100)
            let before = seen(), offset = list.documentView!.frame.width - list.contentView.bounds.maxX
            #expect(offset > 300, "more than a view from the start: \(offset)")
            let taken: Int, release: CGPoint
            /// The card the held one is put before: the first that is seen, maybe cut off.
            var besideCard: CGRect?
            if isIntoEmptyGroup {
                let first = try #require(before.filter { $0.value.maxX <= 300 }.max { $0.value.maxX < $1.value.maxX })
                taken = first.key
                // The space of the empty group is 32 wide, left of the last card of the group before it.
                let last = try #require(before[9])
                release = CGPoint(x: last.minX - 24, y: 60)
            } else {
                taken = 100
                let beside = try #require(before.filter { $0.key < 10 && $0.value.midX > 0 && $0.value.midX < 300 }.max { $0.value.midX < $1.value.midX })
                besideCard = beside.value
                release = CGPoint(x: min(beside.value.maxX, 300) - 2, y: 60)
            }
            let from = try #require(before[taken])
            try await board.hold(from: CGPoint(x: (max(from.minX, 0) + min(from.maxX, 300)) / 2, y: 60), at: release)
            #expect(board.state.heldItemID == taken)
            try await board.release(at: release)
            try await board.window.waitUntilStill()
            #expect(board.order[isIntoEmptyGroup ? 1 : 0].contains(taken))
            let after = seen()
            #expect(after[taken] != nil, "the dropped card is seen: \(after.keys.sorted()) \(offset)")
            // The cards of the first group that are seen before and after.
            let shifts = before.filter { $0.key != taken && $0.key < 100 }.compactMap { id, frame in after[id].map { $0.minX - frame.minX } }
            if let besideCard {
                // As in a list that stands: they make room, and the list moves on by the part of the place that was cut off.
                let cutOff = max(besideCard.maxX - 300, 0)
                #expect(after[taken]?.maxX == min(besideCard.maxX, 300), "\(besideCard) \(after)")
                #expect(shifts.count > 1 && shifts.allSatisfy { abs($0 + from.width + 8 + cutOff) < 1 }, "\(from.width) \(cutOff) \(shifts)")
            } else {
                // Each stands where it did, or has closed up where the taken one was.
                #expect(shifts.count > 1 && shifts.allSatisfy { abs($0) < 1 || abs(abs($0) - from.width - 8) < 1 }, "\(from.width) \(shifts)")
            }
        }

        // MARK: Scrolling by itself

        /// The steps at an edge are those of a list from top to bottom.
        private let steps = EdgeScrollInListTests()
        private let mixed: (Int) -> CGFloat = { [28, 44, 32, 96, 60, 28, 160, 40][$0 % 8] }
        /// Where the list goes on, and where it comes from.
        private let atEndEdge = CGPoint(x: 3, y: 240), atStartEdge = CGPoint(x: 297, y: 240)
        /// On card 5 where all cards are 40 wide.
        private let pointInItem5 = CGPoint(x: 80, y: 200)

        private func list(_ count: Int, width: (Int) -> CGFloat = { _ in 40 }, margin: CGFloat = 0, redItemIDs: Set<Int> = [5]) -> HiddenWindowList {
            let model = ListModel([ItemGroup(id: 0, items: (0..<count).map { Item(id: $0, height: width($0), hasField: redItemIDs.contains($0)) })])
            return HiddenWindowList(model) { ScrollingCardList(model: $0, state: $1, margin: margin, layoutDirection: .rightToLeft) }
        }

        private func clipView(_ list: HiddenWindowList) throws -> NSClipView { try #require(list.scrollView).contentView }
        private func contentWidth(_ list: HiddenWindowList) -> CGFloat { list.scrollView?.documentView?.frame.width ?? 0 }
        /// How far the list is scrolled from its start, which is its right end.
        private func offset(_ list: HiddenWindowList) -> CGFloat { contentWidth(list) - 300 - (list.scrollView?.contentView.bounds.minX ?? -1) }
        private func rows(_ list: HiddenWindowList) -> [Int: CGRect] { list.state.rowRecords.compactMapValues(\.row?.frame) }
        /// Where a card is seen from left to right.
        private func columns(_ row: CGRect) -> CGRect { ListDirection.leftward.fromListSpace(row) }
        private func seen(_ row: CGRect?) -> CGFloat { row.map { min(columns($0).maxX, 300) - max(columns($0).minX, 0) } ?? -1 }
        private func edges(_ list: HiddenWindowList) throws -> EdgeScroller { try #require(list.state.overlay).edgeScroller }

        /// As a turn of the wheel moves it: with nothing said to the library.
        /// In steps smaller than the list is wide: where SwiftUI changes its guess of all widths in one far step, it shows
        /// the start of a list from right to left again.
        private func scroll(_ list: HiddenWindowList, toOffset wanted: CGFloat) throws {
            let view = try #require(list.scrollView)
            for _ in 0..<100 {
                let distance = wanted - offset(list)
                guard abs(distance) > 0.5 else { break }
                view.contentView.scroll(to: CGPoint(x: view.contentView.bounds.minX - max(-250, min(250, distance)), y: 0))
                view.reflectScrolledClipView(view.contentView)
                list.turn()
            }
            list.waitUntilStill()
            #expect(abs(offset(list) - wanted) < 1 || wanted < 0, "at \(offset(list))")
        }

        private func redPixels(_ list: HiddenWindowList, of paint: HiddenWindowList.PixelColor = .red) -> [Int] {
            let picture = list.renderedImage()
            return (0..<picture.pixelsWide).filter { HiddenWindowList.color(x: $0, y: 170, of: picture) == paint }
        }

        @Test(arguments: [false, true]) func scrollsToTheVeryEndAndStartUnderAStillPointer(isMixed: Bool) throws {
            let list = list(120, width: isMixed ? mixed : { _ in 40 })
            defer { list.close() }
            #expect(offset(list) == 0 && rows(list)[0]?.minY == -300, "starts at the right")
            list.hold(from: CGPoint(x: isMixed ? 270 : 80, y: 200), at: atEndEdge)
            #expect(try edges(list).isRunning)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(try abs(clipView(list).bounds.minX) < 0.5 && offset(list) > 3_000, "at \(offset(list)) of \(contentWidth(list))")
            // The left side of the last card is at the left edge.
            #expect(abs((rows(list)[119]?.maxY ?? -1)) < 0.5, "\(rows(list)[119] as Any)")
            #expect(try !edges(list).isRunning)

            list.hold(from: pointInItem5, at: atStartEdge)
            #expect(try edges(list).isRunning)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(abs(offset(list)) < 0.5 && list.state.heldItemID != nil && rows(list)[0]?.minY == -300, "\(offset(list)) \(rows(list)[0] as Any)")
            #expect(try !edges(list).isRunning)
            list.drop(atStartEdge)
        }

        /// Cards are seen in the margins too: a press takes one there, and held there it is as at the edge of the cards
        /// beside it.
        @Test func theMarginsAtTheSidesBelongToTheList() throws {
            let list = list(60, margin: 20)
            defer { list.close() }
            #expect(list.state.rowRecords[0]?.row?.viewport == CGRect(x: 0, y: -280, width: 400, height: 260))
            // Card 0 from 270 to 310.
            try scroll(list, toOffset: 10)
            list.hold(from: CGPoint(x: 295, y: 200), at: CGPoint(x: 295, y: 240))
            #expect(list.state.heldItemID == 0, "taken in the margin")
            list.drop(CGPoint(x: 295, y: 240))
            list.waitUntilStill()
            try scroll(list, toOffset: -20)
            let from = CGPoint(x: 60, y: 200), inEndMargin = CGPoint(x: 10, y: 240), inStartMargin = CGPoint(x: 290, y: 240)
            list.hold(from: from, at: inEndMargin)
            #expect(try list.state.heldItemID == 5 && list.state.line != nil && edges(list).isRunning)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(abs((rows(list)[59]?.maxY ?? 0) + 20) < 0.6, "to the end: \(rows(list)[59] as Any)")
            #expect(try !edges(list).isRunning && abs((list.state.line?.maxY ?? 0) + 20) < 0.6)
            list.hold(from: from, at: inStartMargin)
            try steps.runEdgeScroll(list, frames: 2_000)
            #expect(try offset(list) == -20 && rows(list)[0]?.minY == -280 && !edges(list).isRunning, "to the start")
            list.drop(inStartMargin)
            list.waitUntilStill()
            #expect(list.model.moves.last == MoveEnd(itemID: 5, groupID: 0, nextItemID: 0) && offset(list) == -20)
        }

        /// Three cards with margins: SwiftUI tells them that their list is seen further right than it is.
        @Test func aShortListWithMarginsIsSeenWhereItIs() throws {
            let list = list(3, margin: 20)
            defer { list.close() }
            list.hold(from: CGPoint(x: 260, y: 200), at: CGPoint(x: 30, y: 240))
            #expect(list.state.rowRecords[0]?.row?.viewport == CGRect(x: 0, y: -280, width: 400, height: 260), "\(list.state.rowRecords[0]?.row?.viewport as Any)")
            #expect(list.state.heldItemID == 0 && list.state.line != nil)
            list.drop(CGPoint(x: 30, y: 240))
            list.waitUntilStill()
            #expect(list.model.moves.last == MoveEnd(itemID: 0, groupID: 0, nextItemID: nil))
        }

        /// At the left edge, where the list goes on, and at the right one, with the item's own card out of sight. The card
        /// that is taken is the red one: the first picture shows it. No card has gone further than by the item, unless it
        /// had to so that the item is seen.
        @Test(arguments: [true, false], [false, true]) func aDropAtTheEdgeIsSeenAtOnce(isAtEndEdge: Bool, isMixed: Bool) throws {
            let width = isMixed ? mixed : { _ in 40 }, point = isAtEndEdge ? atEndEdge : atStartEdge
            var wrong: [String] = []
            /// The list where the card is taken, and the last whole card left of where it is held.
            func opened(red: Set<Int>) throws -> (HiddenWindowList, (key: Int, value: CGRect)) {
                let list = list(10_000, width: width, redItemIDs: red)
                if !isAtEndEdge { try scroll(list, toOffset: 6_000) }
                let taken = try #require(rows(list).filter { columns($0.value).maxX < 200 }.max { columns($0.value).maxX < columns($1.value).maxX })
                return (list, taken)
            }
            for frames in stride(from: 130, through: 290, by: 40) {
                // Which card that is, asked of a list of its own: to mark it in this one would change its items, and
                // SwiftUI would show the start again.
                let (other, found) = try opened(red: [])
                other.close()
                let (list, taken) = try opened(red: [found.key])
                defer { list.close() }
                #expect(taken.key == found.key)
                let from = CGPoint(x: columns(taken.value).midX, y: 200)
                list.hold(from: from, at: point)
                let item = try #require(list.state.heldItemID)
                try steps.runEdgeScroll(list, frames: frames)
                list.hold(from: from, at: point)
                let before = rows(list).filter { seen($0.value) > 0 }
                #expect(rows(list)[item] == nil, "its own card is out of sight")
                list.drop(point)
                list.turn()
                let after = rows(list), row = after[item]
                if seen(row) < 8 { wrong.append("\(frames) frames: the item is at \(row as Any)") }
                let shifts = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
                let further = shifts.filter { shift in ![0, -width(item), width(item)].contains { abs(shift - $0) <= 1 } }
                let isAtEnd = row.map { abs(columns($0).minX) <= 1 || abs(columns($0).maxX - 300) <= 1 } ?? false
                if shifts.isEmpty || !further.isEmpty && !isAtEnd { wrong.append("\(frames) frames: item at \(row as Any), others by \(Set(further))") }
                if let row {
                    // A pixel that the card only partly covers may or may not count.
                    let red = Set(redPixels(list)), from = max(columns(row).minX, 0), to = max(from, min(columns(row).maxX, 300)), first = Int(from.rounded(.up))
                    let whole = first ..< max(first, Int(to.rounded(.down))), touched = Int(from.rounded(.down)) ..< Int(to.rounded(.up))
                    #expect(red.isSuperset(of: whole) && red.isSubset(of: touched), "\(frames) frames: the card is at \(row), red at \(red.sorted())")
                }
                list.waitUntilStill(10)
                if rows(list)[item] != row { wrong.append("\(frames) frames: moves later") }
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }

        /// Cards of many widths, scrolled on before and after the card is taken, so that its own card and then the place
        /// are far from the start. Where the items of such a list change, SwiftUI shows its start again.
        @Test(arguments: [0, 900] as [CGFloat]) func aDropAmongCardsOfManyWidthsLeavesTheListWhereItStood(scrolledWhileHeld: CGFloat) throws {
            let list = list(120, width: mixed, redItemIDs: [])
            defer { list.close() }
            try scroll(list, toOffset: 1_500)
            let taken = try #require(rows(list).filter { columns($0.value).minX > 20 && columns($0.value).maxX < 280 && $0.value.height < 100 }.min { $0.key < $1.key })
            let from = CGPoint(x: columns(taken.value).midX, y: 200), point = CGPoint(x: 150, y: 240)
            list.hold(from: from, at: point)
            let item = try #require(list.state.heldItemID), width = taken.value.height
            try scroll(list, toOffset: 1_500 + scrolledWhileHeld)
            list.hold(from: from, at: point)
            let before = rows(list).filter { $0.key != item && seen($0.value) > 1 }, position = offset(list)
            list.drop(point)
            list.turn()
            #expect(list.model.moves.count == 1)
            let after = rows(list), row = after[item]
            #expect(seen(row) >= 8, "the item is at \(row as Any), offset \(offset(list)) after \(position)")
            let shifts = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
            #expect(!shifts.isEmpty && shifts.allSatisfy { shift in [0, -width, width].contains { abs(shift - $0) <= 1 } }, "\(shifts), item at \(row as Any), offset \(offset(list)) after \(position)")
            list.waitUntilStill(10)
            #expect(rows(list)[item] == row, "moves later: \(rows(list)[item] as Any)")
        }

        /// Every eighth cut of a card, at each edge. The list stands.
        @Test(arguments: [true, false]) func aDropBesideACutOffCardLeavesTheListWhereItStood(isAtEndEdge: Bool) throws {
            let point = isAtEndEdge ? atEndEdge : atStartEdge
            let list = list(10_000)
            defer { list.close() }
            var wrong: [String] = []
            for cut in stride(from: 1, through: 37, by: 8) as StrideThrough<CGFloat> {
                let dropOffset = 6_000 + cut
                try scroll(list, toOffset: dropOffset)
                let taken = try #require(rows(list).values.filter { columns($0).maxX < 200 }.max { columns($0).maxX < columns($1).maxX })
                let from = CGPoint(x: columns(taken).midX, y: 200)
                list.hold(from: from, at: point)
                let item = try #require(list.state.heldItemID)
                let before = rows(list).filter { $0.key != item && seen($0.value) > 0 }
                list.drop(point)
                list.turn()
                let after = rows(list), row = after[item]
                let shifts = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
                let further = shifts.filter { shift in ![0, -40, 40].contains { abs(shift - $0) <= 1 } }
                let isWhole = row.map { abs(isAtEndEdge ? columns($0).minX : columns($0).maxX - 300) <= 1 } ?? false
                if seen(row) < 8 || shifts.isEmpty || !further.isEmpty && !isWhole { wrong.append("cut \(cut): \(row as Any), others by \(Set(further))") }
                list.waitUntilStill(10)
                if rows(list)[item] != row { wrong.append("cut \(cut): moves later") }
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }
    }
}
