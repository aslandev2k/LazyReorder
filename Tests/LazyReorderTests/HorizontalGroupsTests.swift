import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Where the lists of a board stand.
private enum Arrangement: CaseIterable, Sendable { case aboveEachOther, sideBySide }

/// What the app draws itself in place of what the library draws.
private enum OwnView: Sendable { case none, lineAsOffered, dotLine, preview, rowPicturePreview }

/// What one card was told of the line.
private struct CardSide: Equatable {
    var isNearest = false
    var horizontalEdge: HorizontalEdge?

    static let nothing = CardSide(), leading = CardSide(isNearest: true, horizontalEdge: .leading)
    static let trailing = CardSide(isNearest: true, horizontalEdge: .trailing), refused = CardSide(isNearest: true)
}

private struct GroupTold: Equatable {
    var isTargeted = false
    var acceptsHeldItem = false
}

/// What the app says and what it is told, by its readers and its own line.
private final class BoardApp {
    var refusingGroups: Set<Int> = []
    var allowsMove: ((Item, LazyReorderMove<Int, Int>) -> Bool)?
    /// Every move `allowsMove` was asked about.
    var askedMoves: [MoveEnd<Int, Int>] = []
    /// By item.
    var cards: [Int: CardSide] = [:]
    /// Every vertical edge a card was told, which in these lists there is none of.
    var verticalEdges: [VerticalEdge] = []
    var groups: [Int: GroupTold] = [:]
    var lines: [LazyReorderDropLineState<Int>] = []

    var litCards: [Int: CardSide] { cards.filter { $0.value != .nothing } }
}

private let blue = Color(red: 0, green: 0, blue: 1), green = Color(red: 0, green: 1, blue: 0)

/// 60 wide and as high as its item says. Red where its item is marked, as one with a field is in the other lists, else
/// white. A card that reads paints a green strip of 6 at the side it is told the line is at.
private struct BoardCard: View {
    let item: Item
    let app: BoardApp
    let reads: Bool

    var body: some View {
        (item.hasField ? Color(red: 1, green: 0, blue: 0) : Color.white)
            .frame(width: 60, height: item.height)
            .overlay {
                if reads {
                    LazyReorderRowReader { row in
                        let edge = row.dropLineHorizontalEdge
                        let _ = app.cards[item.id] = CardSide(isNearest: row.isNearestToPointer, horizontalEdge: edge)
                        let _ = row.dropLineEdge.map { app.verticalEdges.append($0) }
                        Color.clear.overlay(alignment: edge == .trailing ? .trailing : .leading) {
                            if edge != nil { green.frame(width: 6) }
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}

/// Lists from left to right, each 120 high, or as high as its cards, with 20 between them. Above each other they are as
/// wide as the window, side by side 140 each. Its cards have 8 between them.
private struct Board: View {
    let model: ListModel
    let state: DragState<Int, Int>
    let app: BoardApp
    /// The groups of each list.
    let lists: [[Int]]
    let arrangement: Arrangement
    let isAsHighAsCards, reads, showsDropPulse: Bool
    let own: OwnView

    var body: some View {
        let stack = arrangement == .aboveEachOther ? AnyLayout(VStackLayout(spacing: 20)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
        stack {
            ForEach(lists.indices, id: \.self) { index in list(lists[index]) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(BoardContainer(model: model, state: state, app: app, own: own, showsDropPulse: showsDropPulse))
        .tint(own == .none && !reads ? green : own == .none || own == .preview || own == .rowPicturePreview ? blue : Color(red: 1, green: 0, blue: 1))
    }

    private func list(_ groupIDs: [Int]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(groupIDs, id: \.self) { id in
                    if let group = model.groups.first(where: { $0.id == id }) {
                        LazyReorderForEach(group.items, in: id, canDrag: { !$0.isLocked }, acceptsDrop: { _ in !app.refusingGroups.contains(id) }) {
                            BoardCard(item: $0, app: app, reads: reads)
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .background {
            if reads {
                ForEach(groupIDs, id: \.self) { id in
                    LazyReorderGroupReader(of: id) { group in
                        let _ = app.groups[id] = GroupTold(isTargeted: group.isTargeted, acceptsHeldItem: group.acceptsHeldItem)
                        Color.clear
                    }
                }
            }
        }
        .frame(height: isAsHighAsCards ? nil : 120)
        .fixedSize(horizontal: false, vertical: isAsHighAsCards)
    }
}

private struct BoardContainer: ViewModifier {
    let model: ListModel
    let state: DragState<Int, Int>
    let app: BoardApp
    let own: OwnView
    let showsDropPulse: Bool

    func body(content: Content) -> some View {
        if own == .lineAsOffered || own == .dotLine {
            content.modifier(ReorderContainerWithDropLine<Item, Int, AnyView, AnyView>(state: state, dropLine: { line in
                app.lines.append(line)
                return AnyView(green.frame(width: own == .dotLine ? 10 : nil, height: own == .dotLine ? 10 : nil))
            }, container: { container($0, appDrawsLine: true) }))
        } else {
            content.modifier(container(state, appDrawsLine: false))
        }
    }

    private func container(_ state: DragState<Int, Int>, appDrawsLine: Bool) -> ReorderContainer<Item, Int, AnyView> {
        ReorderContainer(
            groupIDs: model.groups.map(\.id), listAxis: .horizontal, showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) },
            allowsMove: app.allowsMove,
            preview: own == .preview ? { _ in AnyView(green.frame(width: 40, height: 40)) } : nil,
            previewWithRowPicture: own == .rowPicturePreview ? { _, rowPicture in AnyView(rowPicture.padding(6).background(green)) } : nil,
            state: state, onDragChange: { model.noteDragChange($0) }, appDrawsLine: appDrawsLine
        )
    }
}

/// A board in a window of 300 by 400 that lies beside every screen, with mouse events. Above each other the first list is
/// from 0 to 120 and the second one from 140 to 260, with cards of 100 in their middle. Side by side the first is from 0 to
/// 140 across and the second one from 160 to 300. Card `i` of a list that is not scrolled starts `68 * i` from its left.
private struct MouseDrivenBoard {
    let model: ListModel
    let app: BoardApp
    let window: MouseDrivenWindow
    var state: DragState<Int, Int> { window.state }

    /// - Parameter lists: the items of each group of each list. The groups are numbered through, from 0.
    init(
        _ lists: [[[Int]]], _ arrangement: Arrangement = .aboveEachOther, red: Set<Int> = [1], locked: Set<Int> = [], cardHeights: [CGFloat] = [100, 100],
        isAsHighAsCards: Bool = false, reads: Bool = false, showsDropPulse: Bool = false, own: OwnView = .none, app: BoardApp = BoardApp()
    ) async throws {
        var groups: [ItemGroup] = [], groupIDsOfLists: [[Int]] = []
        for (list, itemGroups) in lists.enumerated() {
            groupIDsOfLists.append(itemGroups.indices.map { groups.count + $0 })
            for ids in itemGroups {
                groups.append(ItemGroup(id: groups.count, items: ids.map { Item(id: $0, height: cardHeights[list], hasField: red.contains($0), isLocked: locked.contains($0)) }))
            }
        }
        let model = ListModel(groups), state = DragState<Int, Int>(), groupIDs = groupIDsOfLists
        self.model = model
        self.app = app
        window = MouseDrivenWindow(state) {
            Board(model: model, state: state, app: app, lists: groupIDs, arrangement: arrangement, isAsHighAsCards: isAsHighAsCards, reads: reads, showsDropPulse: showsDropPulse, own: own)
        }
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
        #expect(model.moves.count == moveCount + 1, "the app is told of the move at the release")
        window.host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0, false)
        window.host.layoutSubtreeIfNeeded()
        return picture()
    }

    /// Where the cards of a group stand, by item.
    func cardFrames(inGroup group: Int) -> [Int: CGRect] {
        state.rowRecords.compactMapValues { record in
            record.row.flatMap { $0.group == group ? ListDirection.rightward.fromListSpace($0.frame) : nil }
        }.filter { $0.value.maxX > 0 && $0.value.minX < 300 }
    }

    func picture() -> NSBitmapImageRep { HiddenWindowList.renderedImage(of: window.host) }

    func columns(of paint: HiddenWindowList.PixelColor, atHeight y: Int, of picture: NSBitmapImageRep? = nil) -> [Int] {
        let picture = picture ?? self.picture()
        return (0..<300).filter { HiddenWindowList.color(x: $0, y: y, of: picture) == paint }
    }

    func rows(of paint: HiddenWindowList.PixelColor, atX x: Int) -> [Int] {
        let picture = picture()
        return (0..<400).filter { HiddenWindowList.color(x: x, y: $0, of: picture) == paint }
    }

    /// Where the background of a targeted group is seen from left to right: the tint at 15 %.
    func tintedColumns(atHeight y: Int) -> [Int] {
        let picture = picture()
        return (0..<300).filter { x in
            guard let color = picture.colorAt(x: x, y: y) else { return false }
            return color.greenComponent > color.redComponent + 0.3 && abs(color.alphaComponent - 0.15) < 0.03
        }
    }

    /// The scroll views from the top, and of those at one height from the left.
    var scrollViews: [NSScrollView] {
        func all(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(all) }
        return all(in: window.host).sorted {
            let one = $0.convert($0.bounds, to: nil), other = $1.convert($1.bounds, to: nil)
            return (-one.maxY, one.minX) < (-other.maxY, other.minX)
        }
    }

    var offsets: [CGFloat] { scrollViews.map { $0.contentView.bounds.minX } }

    /// As a turn of the wheel moves it.
    func scroll(_ list: Int, to x: CGFloat) async throws {
        let view = scrollViews[list]
        view.contentView.scroll(to: CGPoint(x: x, y: 0))
        view.reflectScrolledClipView(view.contentView)
        try await window.waitUntilStill()
    }

    /// Where an empty group stands on screen, as the library knows it.
    func emptyGroupFrame(_ group: Int) -> CGRect? {
        state.emptyGroups[group]?.emptyGroup.map { ListDirection.rightward.fromListSpace($0.frame) }
    }

    func close() { window.close() }
}

/// In one list, from group to group: where it is let go, what is to be the order then, and where the red card is then seen.
private struct GroupDrop: Sendable, CustomTestStringConvertible {
    let groups: [[Int]]
    let pressedAt, releasedAt: CGFloat
    let after: [[Int]]
    let redStartsAt: Int
    /// Where the empty group starts that takes the card. `nil`: a line shows.
    var emptyGroupStartsAt: CGFloat?
    var testDescription: String { "\(groups) let go at \(releasedAt)" }
}

/// To another list.
private struct ListDrop: Sendable, CustomTestStringConvertible {
    let arrangement: Arrangement
    let other: [Int]
    let releasedAt: CGPoint
    let after: [[Int]]
    let redStartsAt: Int
    /// The columns of the line, or the background of the list when that has no items.
    var lineStartsAt: Int?
    var area: CGRect?
    var testDescription: String { "\(arrangement) \(other) let go at \(releasedAt)" }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    @Suite struct HorizontalGroupsTests {
        private let pressOnFirstCard = CGPoint(x: 30, y: 60)

        @Test(arguments: [
            GroupDrop(groups: [[1, 2], [], [3, 4]], pressedAt: 30, releasedAt: 152, after: [[2], [1], [3, 4]], redStartsAt: 68, emptyGroupStartsAt: 136),
            GroupDrop(groups: [[1, 2], [], [3, 4]], pressedAt: 30, releasedAt: 190, after: [[2], [], [1, 3, 4]], redStartsAt: 108),
            GroupDrop(groups: [[1, 2], [], [3, 4]], pressedAt: 30, releasedAt: 220, after: [[2], [], [3, 1, 4]], redStartsAt: 176),
            // The last item leaves its group: that one has its empty group at once.
            GroupDrop(groups: [[1], [2, 3]], pressedAt: 30, releasedAt: 160, after: [[], [2, 1, 3]], redStartsAt: 108),
            // The empty group first, last, and the second of two in a row.
            GroupDrop(groups: [[], [1, 2]], pressedAt: 70, releasedAt: 10, after: [[1], [2]], redStartsAt: 0, emptyGroupStartsAt: 0),
            GroupDrop(groups: [[1, 2], []], pressedAt: 30, releasedAt: 150, after: [[2], [1]], redStartsAt: 68, emptyGroupStartsAt: 136),
            GroupDrop(groups: [[3, 1], [], [], [2]], pressedAt: 98, releasedAt: 190, after: [[3], [], [1], [2]], redStartsAt: 108, emptyGroupStartsAt: 176),
        ]) fileprivate func aCardGoesToAnotherGroupOfItsList(way: GroupDrop) async throws {
            let board = try await MouseDrivenBoard([way.groups])
            defer { board.close() }
            let release = CGPoint(x: way.releasedAt, y: 60)
            try await board.hold(from: CGPoint(x: way.pressedAt, y: 60), at: release)
            #expect(board.state.heldItemID == 1 && board.moves.isEmpty)
            let area = way.emptyGroupStartsAt.map { CGRect(x: $0, y: 0, width: 32, height: 120) }
            #expect(board.state.highlight == area && (board.state.drawnLine == nil) == (area != nil), "\(board.state.highlight as Any)")
            // Below the picture.
            #expect(board.tintedColumns(atHeight: 112) == way.emptyGroupStartsAt.map { Array(Int($0) ..< Int($0) + 32) } ?? [])
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.order == way.after && board.model.moves.count == 1)
            #expect(board.columns(of: .red, atHeight: 20, of: picture) == Array(way.redStartsAt ..< way.redStartsAt + 60))
            #expect(board.columns(of: .dimmedRed, atHeight: 20, of: picture).isEmpty && board.columns(of: .green, atHeight: 20, of: picture).isEmpty)
            #expect(board.state.highlight == nil && board.state.drawnLine == nil && board.state.overlay?.shownPictureLayer == nil)
        }

        /// As high as the list is, and in a list that takes its height from its cards as high as they are.
        @Test(arguments: [[[1, 2], [], [3]], [[1, 2], []]], [false, true])
        func anEmptyGroupIsAClearSpace32WideAndAsHighAsItsList(groups: [[Int]], isAsHighAsCards: Bool) async throws {
            let board = try await MouseDrivenBoard([groups], isAsHighAsCards: isAsHighAsCards)
            defer { board.close() }
            let area = CGRect(x: 136, y: 0, width: 32, height: isAsHighAsCards ? 100 : 120)
            #expect(board.emptyGroupFrame(1) == area, "\(board.emptyGroupFrame(1) as Any)")
            try await board.hold(from: pressOnFirstCard, at: CGPoint(x: 150, y: 30))
            #expect(board.state.highlight == area && board.state.line == nil, "\(board.state.highlight as Any)")
            // Below the picture, and above the round corners.
            #expect(board.tintedColumns(atHeight: Int(area.height) - 8) == Array(136..<168))
            try await board.release(at: CGPoint(x: 150, y: 30))
            #expect(board.order[1] == [1])
        }

        /// A list with nothing in it takes its height from nothing: it is 32 high then, also beside a list that has cards,
        /// and takes an item.
        @Test(arguments: [false, true]) func anEmptyListThatTakesItsHeightFromWhatItHoldsIs32HighAndTakesACard(isFirst: Bool) async throws {
            let board = try await MouseDrivenBoard(isFirst ? [[[]], [[1, 2]]] : [[[1, 2]], [[]]], isAsHighAsCards: true)
            defer { board.close() }
            // The other list is as high as its cards.
            let empty = isFirst ? 0 : 1, top: CGFloat = isFirst ? 0 : 120
            let space = CGRect(x: 0, y: top, width: 32, height: 32)
            #expect(board.emptyGroupFrame(empty) == space, "\(board.emptyGroupFrame(empty) as Any)")
            let release = CGPoint(x: 200, y: top + 16)
            try await board.hold(from: CGPoint(x: 30, y: isFirst ? 102 : 50), at: release)
            #expect(board.state.highlight == CGRect(x: 0, y: top, width: 300, height: 32) && board.state.line == nil, "\(board.state.highlight as Any)")
            try await board.release(at: release)
            #expect(board.order == (isFirst ? [[1], [2]] : [[2], [1]]))
        }

        /// SwiftUI takes the height of such a list from its first view, here the clear space. Its cards are not to be cut.
        @Test func anEmptyFirstGroupLeavesAListAsHighAsItsCards() async throws {
            let board = try await MouseDrivenBoard([[[], [1, 2]]], isAsHighAsCards: true)
            defer { board.close() }
            let area = CGRect(x: 0, y: 0, width: 32, height: 100)
            #expect(board.emptyGroupFrame(0) == area && board.scrollViews[0].frame.height == 100, "\(board.emptyGroupFrame(0) as Any)")
            var release = CGPoint(x: 10, y: 90)
            try await board.hold(from: CGPoint(x: 70, y: 90), at: release)
            #expect(board.state.highlight == area && board.state.line == nil, "\(board.state.highlight as Any)")
            try await board.release(at: release)
            #expect(board.order == [[1], [2]] && board.scrollViews[0].frame.height == 100)
            // The only card leaves the first group again: the list is as high in the first picture with the new order.
            release = CGPoint(x: 110, y: 90)
            try await board.hold(from: CGPoint(x: 30, y: 90), at: release)
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.order == [[], [2, 1]] && board.scrollViews[0].frame.height == 100)
            #expect(board.columns(of: .red, atHeight: 90, of: picture) == Array(108..<168), "\(board.columns(of: .red, atHeight: 90, of: picture))")
            try await board.window.waitUntilStill()
            #expect(board.emptyGroupFrame(0) == area, "\(board.emptyGroupFrame(0) as Any)")
        }

        /// The clear space is far out of view then, and SwiftUI still asks it how high the list is.
        @Test func aListWithAnEmptyFirstGroupStaysAsHighWhenScrolledToItsEnd() async throws {
            let board = try await MouseDrivenBoard([[[], Array(1...30)]], isAsHighAsCards: true)
            defer { board.close() }
            #expect(board.scrollViews[0].frame.height == 100)
            try await board.scroll(0, to: 1500)
            #expect(board.offsets == [1500] && board.scrollViews[0].frame.height == 100, "\(board.offsets) \(board.scrollViews[0].frame)")
        }

        @Test(arguments: [
            ListDrop(arrangement: .aboveEachOther, other: [4, 5], releasedAt: CGPoint(x: 20, y: 200), after: [[2, 3], [1, 4, 5]], redStartsAt: 0, lineStartsAt: 0),
            ListDrop(arrangement: .aboveEachOther, other: [4, 5], releasedAt: CGPoint(x: 50, y: 200), after: [[2, 3], [4, 1, 5]], redStartsAt: 68, lineStartsAt: 63),
            ListDrop(arrangement: .aboveEachOther, other: [4, 5], releasedAt: CGPoint(x: 200, y: 200), after: [[2, 3], [4, 5, 1]], redStartsAt: 136, lineStartsAt: 127),
            ListDrop(arrangement: .aboveEachOther, other: [], releasedAt: CGPoint(x: 200, y: 200), after: [[2, 3], [1]], redStartsAt: 0, area: CGRect(x: 0, y: 140, width: 300, height: 120)),
            ListDrop(arrangement: .sideBySide, other: [4], releasedAt: CGPoint(x: 180, y: 60), after: [[2, 3], [1, 4]], redStartsAt: 160, lineStartsAt: 160),
            ListDrop(arrangement: .sideBySide, other: [4], releasedAt: CGPoint(x: 210, y: 60), after: [[2, 3], [4, 1]], redStartsAt: 228, lineStartsAt: 219),
            ListDrop(arrangement: .sideBySide, other: [], releasedAt: CGPoint(x: 250, y: 60), after: [[2, 3], [1]], redStartsAt: 160, area: CGRect(x: 160, y: 0, width: 140, height: 120)),
        ]) fileprivate func aCardGoesToAnotherListAndBack(way: ListDrop) async throws {
            let board = try await MouseDrivenBoard([[[1, 2, 3]], [way.other]], way.arrangement)
            defer { board.close() }
            let row = way.arrangement == .aboveEachOther ? 160 : 20
            try await board.hold(from: pressOnFirstCard, at: way.releasedAt)
            #expect(board.state.heldItemID == 1 && board.state.highlight == way.area, "\(board.state.highlight as Any)")
            #expect(board.columns(of: .green, atHeight: row) == way.lineStartsAt.map { [$0, $0 + 1] } ?? [], "the line, in the other list")
            #expect(board.columns(of: .dimmedRed, atHeight: 20) == Array(0..<60), "its own card stays, dimmed")
            if let area = way.area { #expect(board.tintedColumns(atHeight: Int(area.maxY) - 8) == Array(Int(area.minX) ..< Int(area.maxX))) }
            var picture = try board.firstPictureAfterRelease(at: way.releasedAt)
            #expect(board.order == way.after && board.model.moves.count == 1)
            #expect(board.columns(of: .red, atHeight: row, of: picture) == Array(way.redStartsAt ..< way.redStartsAt + 60))
            // Card 2 has taken its place.
            if row != 20 { #expect(board.columns(of: .red, atHeight: 20, of: picture).isEmpty) }
            #expect(board.columns(of: .dimmedRed, atHeight: row, of: picture).isEmpty && board.columns(of: .green, atHeight: row, of: picture).isEmpty)
            #expect(board.state.highlight == nil && board.state.drawnLine == nil && board.state.overlay?.shownPictureLayer == nil)
            try await board.window.waitUntilStill()
            // Back to the start of its first list.
            let taken = CGPoint(x: CGFloat(way.redStartsAt) + 30, y: CGFloat(row) + 40)
            try await board.hold(from: taken, at: CGPoint(x: 10, y: 60))
            #expect(board.state.heldItemID == 1)
            picture = try board.firstPictureAfterRelease(at: CGPoint(x: 10, y: 60))
            #expect(board.order == [[1, 2, 3], way.other] && board.columns(of: .red, atHeight: 20, of: picture) == Array(0..<60))
        }

        /// Both lists are scrolled, each by another way. Then the other one is scrolled to its very end while the card is
        /// held, and it is let go there.
        @Test(arguments: [false, true]) func aCardIsDroppedInAScrolledListAlsoAtItsFarEnd(isAtFarEnd: Bool) async throws {
            let board = try await MouseDrivenBoard([[Array(1...30)], [Array(101...130)]], red: [5])
            defer { board.close() }
            try await board.scroll(0, to: 272)
            try await board.scroll(1, to: 720)
            // Card 5 is at 0, as the fifth one.
            let press = CGPoint(x: 30, y: 60)
            try await board.hold(from: press, at: CGPoint(x: 140, y: 200))
            #expect(board.state.heldItemID == 5)
            let cardsOfFirstList = board.cardFrames(inGroup: 0).filter { $0.key != 5 }
            var release = CGPoint(x: 140, y: 200)
            if isAtFarEnd {
                // 30 cards of 60 and their spaces, less what is seen.
                try await board.scroll(1, to: 1732)
                release = CGPoint(x: 299, y: 200)
                try await board.move(to: release)
            }
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.moves == [MoveEnd(itemID: 5, groupID: 1, nextItemID: isAtFarEnd ? nil : 114)])
            // At the far end the list scrolls by the card, so that it is seen.
            #expect(board.columns(of: .red, atHeight: 160, of: picture) == Array(isAtFarEnd ? 240..<300 : 164..<224), "\(board.offsets)")
            // The cards that stay in the first list stand where they stood: SwiftUI takes the room of the one that left
            // from before them, as it does with no library.
            #expect(board.columns(of: .red, atHeight: 20, of: picture).isEmpty && board.offsets == [204, isAtFarEnd ? 1800 : 720], "\(board.offsets)")
            let now = board.cardFrames(inGroup: 0)
            #expect(cardsOfFirstList.count >= 3 && cardsOfFirstList.allSatisfy { now[$0.key] == $0.value }, "\(cardsOfFirstList) \(now)")
        }

        /// At the right edge of the second list only that one scrolls, to its end, and takes the card there.
        @Test(arguments: Arrangement.allCases) fileprivate func onlyTheListUnderThePointerScrollsAtItsEdge(arrangement: Arrangement) async throws {
            let board = try await MouseDrivenBoard([[Array(1...20)], [Array(101...120)]], arrangement)
            defer { board.close() }
            let edge = CGPoint(x: 297, y: arrangement == .aboveEachOther ? 200 : 60)
            let width: CGFloat = arrangement == .aboveEachOther ? 300 : 140
            try board.post(.leftMouseDown, pressOnFirstCard)
            try board.post(.leftMouseDragged, edge)
            try board.post(.leftMouseDragged, edge)
            let edges = try #require(board.state.overlay).edgeScroller
            try await sleepUntil("the list scrolls", snapshot: { board.offsets }, condition: { edges.isRunning })
            turnUntil("the end of the list", snapshot: { board.offsets }, condition: { !edges.isRunning }) {
                edges.step(seconds: 1 / 120)
                board.turn()
            }
            #expect(board.offsets == [0, 20 * 68 - 8 - width], "\(board.offsets)")
            let picture = try board.firstPictureAfterRelease(at: edge)
            #expect(board.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: nil)])
            #expect(board.columns(of: .red, atHeight: arrangement == .aboveEachOther ? 160 : 20, of: picture) == Array(240..<300))
        }

        @Test func aLockedCardIsNotTakenAndOthersMovePastItAlsoIntoAnotherList() async throws {
            let board = try await MouseDrivenBoard([[[1, 2], [3, 4]], [[5]]], locked: [3, 5])
            defer { board.close() }
            try await board.hold(from: CGPoint(x: 166, y: 60), at: CGPoint(x: 20, y: 200))
            #expect(board.state.heldItemID == nil && board.state.drawnLine == nil)
            try await board.release(at: CGPoint(x: 20, y: 200))
            // After the locked card 3.
            try await board.hold(from: pressOnFirstCard, at: CGPoint(x: 180, y: 60))
            try await board.release(at: CGPoint(x: 180, y: 60))
            #expect(board.order == [[2], [3, 1, 4], [5]])
            // Before the locked card 5 of the other list.
            try await board.hold(from: CGPoint(x: 166, y: 60), at: CGPoint(x: 20, y: 200))
            #expect(board.state.heldItemID == 1)
            try await board.release(at: CGPoint(x: 20, y: 200))
            #expect(board.order == [[2], [3, 4], [1, 5]] && board.model.moves.count == 2)
        }

        @Test func aGroupThatDoesNotAcceptTheCardShowsNothingAndMovesNothing() async throws {
            let board = try await MouseDrivenBoard([[[1, 2], [3]], [[]]])
            defer { board.close() }
            board.app.refusingGroups = [1, 2]
            for point in [CGPoint(x: 150, y: 60), CGPoint(x: 200, y: 200)] {
                try await board.hold(from: pressOnFirstCard, at: point)
                #expect(board.state.heldItemID == 1 && board.state.line == nil && board.state.highlight == nil, "\(point)")
                #expect(board.tintedColumns(atHeight: 252).isEmpty && board.columns(of: .green, atHeight: 20).isEmpty)
                try await board.release(at: point)
                #expect(board.model.moves.isEmpty)
            }
            // Its own group takes it all the same.
            try await board.hold(from: pressOnFirstCard, at: CGPoint(x: 110, y: 60))
            try await board.release(at: CGPoint(x: 110, y: 60))
            #expect(board.order == [[2, 1], [3], []])
        }

        /// The app refuses a place before card 3, and the empty list. The changes are told in order.
        @Test func aPlaceTheAppDoesNotAllowShowsNothingAndTheDragIsToldInOrder() async throws {
            let app = BoardApp()
            app.allowsMove = { [weak app] _, move in
                app?.askedMoves.append(MoveEnd(move))
                return move.destination.groupID != 2 && move.destination.nextItemID != 3
            }
            let board = try await MouseDrivenBoard([[[1, 2], [3]], [[]]], app: app)
            defer { board.close() }
            func told(_ count: Int) async throws { try await board.window.wait("the drag is told \(count) times", until: { board.model.toldDrags.count >= count }) }
            // Before card 3.
            try await board.hold(from: pressOnFirstCard, at: CGPoint(x: 110, y: 60))
            try await told(1)
            try await board.move(to: CGPoint(x: 150, y: 60))
            try await told(2)
            #expect(board.state.line == nil && board.state.highlight == nil && board.columns(of: .green, atHeight: 20).isEmpty)
            // The empty list.
            try await board.move(to: CGPoint(x: 200, y: 200))
            try await told(3)
            #expect(board.state.line == nil && board.state.highlight == nil && board.tintedColumns(atHeight: 252).isEmpty)
            // After card 3.
            try await board.move(to: CGPoint(x: 180, y: 60))
            try await told(4)
            #expect(board.state.drawnLine?.midX == 196)
            try await board.release(at: CGPoint(x: 180, y: 60))
            try await told(5)
            #expect(board.order == [[2], [3, 1], []])
            let drags = board.model.toldDrags
            #expect(drags.map(\.event) == [.began, .targetChanged, .targetChanged, .targetChanged, .dropped], "\(drags.map(\.event))")
            #expect(drags.map(\.targetedGroupID) == [0, 1, 2, 1, nil] && drags.map(\.targetAcceptsHeldItem) == [true, false, false, true, false], "\(drags)")
            #expect(drags.last?.completedMove == MoveEnd(itemID: 1, groupID: 1, nextItemID: nil) && drags.last?.source.groupID == 0)
            let asked = board.app.askedMoves
            #expect(asked.contains(MoveEnd(itemID: 1, groupID: 2, nextItemID: nil)) && asked.contains(MoveEnd(itemID: 1, groupID: 1, nextItemID: 3)), "\(asked)")
        }

        @Test func theReadersOfAGroupAndOfACardAreToldTheSideOfTheLine() async throws {
            let app = BoardApp()
            app.allowsMove = { _, move in move.destination.nextItemID != 3 }
            let board = try await MouseDrivenBoard([[[1, 2], [3]], [[]]], reads: true, app: app)
            defer { board.close() }
            func wait(_ what: Comment, cards: [Int: CardSide], targeted: Int?, accepts: Bool) async throws {
                try await board.window.wait(what, until: {
                    board.app.litCards == cards && (0...2).allSatisfy { board.app.groups[$0]?.isTargeted == ($0 == targeted) }
                        && targeted.map { board.app.groups[$0]?.acceptsHeldItem == accepts } ?? true
                })
            }
            // Card 2 is from 68 to 128. The picture is low enough to leave the top of the cards free.
            try await board.hold(from: pressOnFirstCard, at: CGPoint(x: 90, y: 100))
            try await wait("before card 2", cards: [2: .leading], targeted: 0, accepts: true)
            #expect(board.columns(of: .green, atHeight: 20) == Array(68..<74), "\(board.columns(of: .green, atHeight: 20))")
            try await board.move(to: CGPoint(x: 110, y: 100))
            try await wait("after card 2", cards: [2: .trailing], targeted: 0, accepts: true)
            // Card 2 is the last of its group: the library's line is at its border, over the last column of the strip.
            #expect(board.columns(of: .green, atHeight: 20) == Array(122..<127), "\(board.columns(of: .green, atHeight: 20))")
            try await board.move(to: CGPoint(x: 150, y: 100))
            try await wait("refused before card 3", cards: [3: .refused], targeted: 1, accepts: false)
            #expect(board.columns(of: .green, atHeight: 20).isEmpty)
            try await board.move(to: CGPoint(x: 200, y: 200))
            try await wait("the empty list", cards: [:], targeted: 2, accepts: true)
            try await board.move(to: CGPoint(x: 180, y: 100))
            try await wait("after card 3", cards: [3: .trailing], targeted: 1, accepts: true)
            try await board.release(at: CGPoint(x: 180, y: 100))
            try await wait("after the end", cards: [:], targeted: nil, accepts: false)
            #expect(board.app.groups.values.allSatisfy { !$0.acceptsHeldItem })
            #expect(board.columns(of: .green, atHeight: 20).isEmpty && board.app.verticalEdges.isEmpty)
        }

        @Test func aCardInAVerticalListIsToldNoSide() async throws {
            var told: [(vertical: VerticalEdge?, horizontal: HorizontalEdge?)] = []
            let model = ListModel([ItemGroup(id: 0, items: (0..<10).map { Item(id: $0) })])
            let list = HiddenWindowList(model) { model, state in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(model.groups[0].items, in: 0) { item in
                            Color.white.frame(height: 40).overlay {
                                LazyReorderRowReader { row in
                                    let _ = told.append((row.dropLineEdge, row.dropLineHorizontalEdge))
                                    Color.clear
                                }
                            }
                        }
                    }
                }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            }
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: 20), at: CGPoint(x: 40, y: 90))
            try await list.waitForDelayedWork("a row is told of the line", until: { told.contains { $0.vertical == .bottom || $0.vertical == .top } })
            #expect(told.allSatisfy { $0.horizontal == nil })
            list.drop(CGPoint(x: -1, y: -1))
        }

        /// The library's line and the app's own, over a card of the first list and over one of the second, which are 80 high.
        /// A line of the app's own takes what it is offered, or is a dot of 10 by 10.
        @Test(arguments: [OwnView.none, .lineAsOffered, .dotLine]) fileprivate func aLineOfTheAppsOwnStandsUprightWhereTheLibrarysDoes(own: OwnView) async throws {
            let board = try await MouseDrivenBoard([[[1, 2, 3]], [[4, 5, 6]]], cardHeights: [100, 80], own: own)
            defer { board.close() }
            let width = own == .dotLine ? 10 : 2
            // Before card 3 and before card 6: both at 132.
            try await board.hold(from: pressOnFirstCard, at: CGPoint(x: 150, y: 60))
            for (y, groupID, top, height) in [(60.0, 0, 10, 100), (200.0, 1, 160, 80)] {
                try await board.move(to: CGPoint(x: 150, y: y))
                #expect(board.columns(of: .green, atHeight: top + 5) == Array(132 - width / 2 ..< 132 + width / 2), "\(board.columns(of: .green, atHeight: top + 5))")
                let green = board.rows(of: .green, atX: 131)
                // The ends of the library's line are round, and may be pale.
                #expect(own == .none ? abs((green.first ?? 0) - top) <= 1 && abs((green.last ?? 0) - (top + height - 1)) <= 1 : green == Array(top ..< top + (own == .dotLine ? 10 : height)), "\(green)")
                if own != .none {
                    #expect(board.app.lines.last.map { $0.length == CGFloat(height) && $0.groupID == groupID } == true, "\(board.app.lines)")
                }
            }
            try await board.release(at: CGPoint(x: 150, y: 200))
            #expect(board.columns(of: .green, atHeight: 165).isEmpty && board.moves == [MoveEnd(itemID: 1, groupID: 1, nextItemID: 6)])
        }

        /// In an empty group of its list, in the other list, and in the other list while that is empty.
        @Test(arguments: [
            ([[[1, 2], [], [3, 4]]], CGPoint(x: 152, y: 60), CGRect(x: 68, y: 10, width: 60, height: 100)),
            ([[[1, 2, 3]], [[4, 5]]], CGPoint(x: 50, y: 200), CGRect(x: 68, y: 150, width: 60, height: 100)),
            ([[[1, 2, 3]], [[]]], CGPoint(x: 200, y: 200), CGRect(x: 0, y: 150, width: 60, height: 100)),
        ]) func thePulseIsAroundTheCardWhereItWasDropped(lists: [[[Int]]], release: CGPoint, card: CGRect) async throws {
            let board = try await MouseDrivenBoard(lists, showsDropPulse: true)
            defer { board.close() }
            try await board.hold(from: pressOnFirstCard, at: release)
            let picture = try board.firstPictureAfterRelease(at: release)
            #expect(board.columns(of: .red, atHeight: Int(card.midY), of: picture) == Array(Int(card.minX) ..< Int(card.maxX)))
            let stage = try #require(board.state.overlay)
            try await sleepUntil("the pulse is started", snapshot: { stage.startedPulses.count }, condition: { !stage.startedPulses.isEmpty })
            let pulse = try #require(stage.startedPulses.last)
            let list = CGRect(x: 0, y: release.y < 120 ? 0 : 140, width: 300, height: 120)
            #expect(stage.startedPulses.count == 1 && pulse.row == card && pulse.area == list, "\(pulse)")
        }

        /// Held between two lists, half over each: the picture of the card is drawn above both, whole.
        @Test(arguments: Arrangement.allCases) fileprivate func thePictureIsWholeOnItsWayFromListToList(arrangement: Arrangement) async throws {
            let board = try await MouseDrivenBoard([[[1, 2]], [[4]]], arrangement)
            defer { board.close() }
            let point = arrangement == .aboveEachOther ? CGPoint(x: 150, y: 130) : CGPoint(x: 150, y: 60)
            try await board.hold(from: pressOnFirstCard, at: point)
            #expect(board.columns(of: .red, atHeight: Int(point.y)) == Array(120..<180), "\(board.columns(of: .red, atHeight: Int(point.y)))")
            #expect(board.rows(of: .red, atX: 150) == Array(Int(point.y) - 50 ..< Int(point.y) + 50))
            try await board.release(at: point)
        }

        /// A card of 60 by 100 is taken at its middle and held over the other list.
        @Test(arguments: [OwnView.preview, .rowPicturePreview]) fileprivate func aPreviewOfTheAppsOwnIsHeldWhereTheCardWas(own: OwnView) async throws {
            let board = try await MouseDrivenBoard([[[1, 2]], [[4]]], own: own)
            defer { board.close() }
            let point = CGPoint(x: 200, y: 200)
            try await board.hold(from: pressOnFirstCard, at: point)
            #expect(board.state.heldItemID == 1)
            if own == .preview {
                // Held at the same part of it as the card was: its middle.
                #expect(board.columns(of: .green, atHeight: 200) == Array(180..<220), "\(board.columns(of: .green, atHeight: 200))")
                #expect(board.rows(of: .green, atX: 200) == Array(180..<220))
            } else {
                #expect(board.columns(of: .red, atHeight: 200) == Array(170..<230), "\(board.columns(of: .red, atHeight: 200))")
                #expect(board.columns(of: .green, atHeight: 200) == Array(164..<170) + Array(230..<236))
                #expect(board.rows(of: .red, atX: 200) == Array(150..<250))
            }
            let picture = try board.firstPictureAfterRelease(at: point)
            #expect(board.order == [[2], [4, 1]] && board.columns(of: .red, atHeight: 160, of: picture) == Array(68..<128))
            #expect(board.columns(of: .green, atHeight: 200, of: picture).isEmpty)
        }
    }
}
