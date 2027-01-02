import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What the taps on the cards told.
final class CardTaps { var ids: [Int] = [] }

@Observable final class CardListSettings {
    var listAxis: Axis
    var layoutDirection = LayoutDirection.leftToRight
    init(_ listAxis: Axis) { self.listAxis = listAxis }
}

/// A card 100 high, or 60, 80 or 100 high where the cards differ. Item 1 is red, the others are white. Card 2 takes a
/// double click, the others a click.
struct Card: View {
    let item: Item
    let width: CGFloat
    let taps: CardTaps
    let hasHandle: Bool
    let hasOwnHeight: Bool

    var body: some View {
        (item.id == 1 ? Color(red: 1, green: 0, blue: 0) : Color.white)
            .frame(width: item.width ?? width, height: hasOwnHeight ? CGFloat(60 + 20 * (item.id % 3)) : 100)
            .overlay(alignment: .topTrailing) {
                if hasHandle { Color.black.frame(width: 20, height: 20).lazyReorderHandle() }
            }
            .onTapGesture(count: item.id == 2 ? 2 : 1) { taps.ids.append(item.id) }
            .contextMenu { Button("Menu of \(item.id)") {} }
    }
}

struct CardList: View {
    let model: ListModel
    let state: DragState<Int, Int>
    let settings: CardListSettings
    let taps: CardTaps
    let cardWidth: CGFloat, spacing: CGFloat
    let hasHandles: Bool, showsDropPulse: Bool, hasCardsOfManyHeights: Bool
    let allowsMove: ((Item, LazyReorderMove<Int, Int>) -> Bool)?

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: spacing) {
                LazyReorderForEach(model.groups[0].items, in: 0, canDrag: { !$0.isLocked }) {
                    Card(item: $0, width: cardWidth, taps: taps, hasHandle: hasHandles, hasOwnHeight: hasCardsOfManyHeights)
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: [0], listAxis: settings.listAxis, showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) }, allowsMove: allowsMove,
            preview: nil, state: state
        ))
        .tint(Color(red: 0, green: 1, blue: 0))
        .environment(\.layoutDirection, settings.layoutDirection)
    }
}

/// A horizontal list in a window of 300 by 400 that lies beside every screen, with mouse events. As it is here by default
/// it runs from left to right, and its cards are 60 wide with 8 between them, halfway down: card `i` is from `68 * i` on,
/// from 150 to 250 high. From right to left all of that is mirrored.
struct MouseDrivenCardList {
    let model: ListModel
    let window: MouseDrivenWindow
    let settings: CardListSettings
    let taps = CardTaps()
    var state: DragState<Int, Int> { window.state }

    init(
        listAxis: Axis = .horizontal, lockedItemID: Int? = nil, cardWidth: CGFloat = 60, spacing: CGFloat = 8, hasHandles: Bool = false, showsDropPulse: Bool = false,
        hasCardsOfManyHeights: Bool = false, allowsMove: ((Item, LazyReorderMove<Int, Int>) -> Bool)? = nil, layoutDirection: LayoutDirection = .leftToRight, cardCount: Int = 40
    ) async throws {
        let model = ListModel([ItemGroup(id: 0, items: (0..<cardCount).map { Item(id: $0, isLocked: $0 == lockedItemID) })])
        let settings = CardListSettings(listAxis), state = DragState<Int, Int>(), taps = self.taps
        self.model = model
        self.settings = settings
        settings.layoutDirection = layoutDirection
        window = MouseDrivenWindow(state) {
            CardList(
                model: model, state: state, settings: settings, taps: taps, cardWidth: cardWidth, spacing: spacing, hasHandles: hasHandles, showsDropPulse: showsDropPulse,
                hasCardsOfManyHeights: hasCardsOfManyHeights, allowsMove: allowsMove
            )
        }
        try await window.waitUntilStill()
    }

    var itemIDs: [Int] { model.groups[0].items.map(\.id) }
    var nextItemIDs: [Int?] { model.moves.map(\.destination.nextItemID) }

    /// Takes a card, where it is by default the red one in its middle, and holds it at a point.
    func hold(from start: CGPoint = CGPoint(x: 98, y: 200), at point: CGPoint) async throws {
        try await window.send(.leftMouseDown, start)
        try await window.send(.leftMouseDragged, point)
        try await window.send(.leftMouseDragged, point)
    }

    func release(at point: CGPoint) async throws { try await window.send(.leftMouseUp, point) }

    private func event(_ type: NSEvent.EventType, _ point: CGPoint, clickCount: Int) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.host.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: clickCount, pressure: type == .leftMouseUp ? 0 : 1
        )).withItsButton()
    }

    func doubleClick(_ point: CGPoint) async throws {
        for clickCount in [1, 2] {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] { NSApplication.shared.sendEvent(try event(type, point, clickCount: clickCount)) }
        }
        try await window.waitUntilStill()
    }

    /// Lets go, and gives the first picture with the new order.
    func firstPictureAfterRelease(at point: CGPoint) throws -> NSBitmapImageRep {
        NSApplication.shared.sendEvent(try event(.leftMouseUp, point, clickCount: 1))
        turnUntil("the app is told of the move", snapshot: { model.moves.count }, condition: { !model.moves.isEmpty }, turn: turn)
        return picture()
    }

    func turn() {
        window.host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
        window.host.layoutSubtreeIfNeeded()
    }

    func picture() -> NSBitmapImageRep { HiddenWindowList.renderedImage(of: window.host) }

    /// Where a color is seen from left to right, at a height that is by default above a picture that is held at 240.
    func pixels(of paint: HiddenWindowList.PixelColor, atHeight y: Int = 170, of picture: NSBitmapImageRep? = nil) -> [Int] {
        let picture = picture ?? self.picture()
        return (0..<picture.pixelsWide).filter { HiddenWindowList.color(x: $0, y: y, of: picture) == paint }
    }

    /// The same from top to bottom.
    func pixels(of paint: HiddenWindowList.PixelColor, atX x: Int) -> [Int] {
        let picture = picture()
        return (0..<picture.pixelsHigh).filter { HiddenWindowList.color(x: x, y: $0, of: picture) == paint }
    }

    func close() { window.close() }
}

/// In the suite of the other lists, so that they take turns: there is one mouse, and two drags at once end each other.
extension HiddenWindowListTests {
    struct HorizontalListTests {
        /// Over the left half of card 3 the place is before it, over the right half after it.
        @Test(arguments: [(230.0, 200.0, 3), (250.0, 268.0, 4)]) func theLineStandsUprightOnTheSideOfTheCardThatItsHalfSays(x: CGFloat, middle: CGFloat, nextItemID: Int) async throws {
            let list = try await MouseDrivenCardList()
            defer { list.close() }
            try await list.hold(at: CGPoint(x: x, y: 240))
            #expect(list.state.heldItemID == 1)
            #expect(list.state.drawnLine == CGRect(x: middle - 1, y: 150, width: 2, height: 100))
            // Whole pixels across, and as high as the cards: its round ends may be pale.
            #expect(list.pixels(of: .green) == [Int(middle) - 1, Int(middle)])
            let green = list.pixels(of: .green, atX: Int(middle) - 1)
            #expect((150...151).contains(green.first ?? 0) && (248...249).contains(green.last ?? 0), "\(green)")
            #expect(list.pixels(of: .dimmedRed) == Array(68..<128))
            let stage = try #require(list.state.overlay), picture = try #require(stage.shownPictureLayer)
            #expect(stage.convertFromLayer(picture.frame) == CGRect(x: x - 30, y: 190, width: 60, height: 100))
            try await list.release(at: CGPoint(x: x, y: 240))
            #expect(list.nextItemIDs == [nextItemID])
        }

        @Test func theFirstPictureAfterADropShowsTheNewOrderAndThePulseIsAroundTheCard() async throws {
            let list = try await MouseDrivenCardList(showsDropPulse: true)
            defer { list.close() }
            try await list.hold(at: CGPoint(x: 250, y: 240))
            let picture = try list.firstPictureAfterRelease(at: CGPoint(x: 250, y: 240))
            #expect(list.itemIDs.prefix(5) == [0, 2, 3, 1, 4])
            #expect(list.pixels(of: .red, of: picture) == Array(204..<264))
            #expect(list.pixels(of: .dimmedRed, of: picture).isEmpty && list.pixels(of: .green, of: picture).isEmpty)
            #expect(list.state.overlay?.shownPictureLayer == nil)
            try await sleepUntil("the pulse is started", snapshot: { list.state.overlay?.startedPulses.count }, condition: { list.state.overlay?.startedPulses.count == 1 })
            let pulse = try #require(list.state.overlay?.startedPulses.first)
            #expect(pulse.row == CGRect(x: 204, y: 150, width: 60, height: 100) && pulse.area == CGRect(x: 0, y: 0, width: 300, height: 400), "\(pulse)")
        }

        /// Card 0, left of all that is looked at, gets wider in an animation of the app.
        @Test func theLineAndTheDimmedCardFollowACardWhoseWidthTheAppAnimates() async throws {
            let list = try await MouseDrivenCardList()
            defer { list.close() }
            try await list.hold(at: CGPoint(x: 250, y: 240))
            let layer = try #require(list.state.overlay?.shownPictureLayer), picture = layer.frame
            let progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { list.model.groups[0].items[0].width = 100 }
            // Card 3 starts at 204 and what card 0 has got more. The pointer at 250 is left or right of its middle.
            for (fraction, shift, middle) in [(0.25, 10, 278), (0.5, 20, 220), (0.75, 30, 230), (1, 40, 240)] {
                progress.fraction.withLock { $0 = fraction }
                try await sleepUntil(
                    "card 0 is \(60 + shift) wide and the line follows", stillTurns: 3, snapshot: { DragSnapshot(list.state) },
                    condition: { list.pixels(of: .dimmedRed).first == 68 + shift && list.pixels(of: .green) == [middle - 1, middle] }, turn: list.turn
                )
                #expect(list.pixels(of: .dimmedRed) == Array(68 + shift ..< 128 + shift))
            }
            #expect(list.state.overlay?.shownPictureLayer === layer && layer.frame == picture)
        }

        /// Card 0, left of the one with the pulse, gets wider in an animation of the app. A pulse is over soon, so each step
        /// of that animation has one of its own.
        @Test func thePulseGoesAlongWithItsCardAndIsCutOffAtTheSidesOfTheList() async throws {
            let list = try await MouseDrivenCardList()
            defer { list.close() }
            let stage = try #require(list.state.overlay), progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { list.model.groups[0].items[0].width = 100 }
            for (fraction, shift) in [(0.5, 20), (1.0, 40)] {
                list.state.startPulse(around: 1, since: CACurrentMediaTime())
                let clip = try #require(list.state.pulses[1]?.band.clipLayer), band = try #require(clip.sublayers?.first)
                #expect(stage.convertFromLayer(clip.frame) == CGRect(x: 0, y: -12, width: 300, height: 424))
                progress.fraction.withLock { $0 = fraction }
                // In list space the top of a row is its left side.
                try await sleepUntil(
                    "card 0 is \(60 + shift) wide", interval: .milliseconds(2), snapshot: { list.state.rowRecords[1]?.row?.frame },
                    condition: { list.state.rowRecords[1]?.row?.frame.minY == CGFloat(68 + shift) }, turn: list.window.host.layoutSubtreeIfNeeded
                )
                #expect(clip.superlayer != nil, "the pulse is still there")
                #expect(stage.convertFromLayer(CGRect(origin: clip.convert(band.position, to: stage.layer), size: .zero)).origin == CGPoint(x: 98 + CGFloat(shift), y: 200))
            }
        }

        /// Let go over the right half of the locked card, above its middle.
        @Test func aLockedCardIsNotTakenAndOthersMovePastIt() async throws {
            let list = try await MouseDrivenCardList(lockedItemID: 3)
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 234, y: 200), at: CGPoint(x: 30, y: 240))
            #expect(list.state.heldItemID == nil && list.state.drawnLine == nil)
            try await list.release(at: CGPoint(x: 30, y: 240))
            try await list.hold(at: CGPoint(x: 250, y: 160))
            try await list.release(at: CGPoint(x: 250, y: 160))
            #expect(list.nextItemIDs == [4] && list.itemIDs.prefix(5) == [0, 2, 3, 1, 4])
        }

        /// The handle is at the top right of each card.
        @Test func withAHandleOnlyTheHandleTakesTheCard() async throws {
            let list = try await MouseDrivenCardList(hasHandles: true)
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 78, y: 240), at: CGPoint(x: 250, y: 240))
            #expect(list.state.heldItemID == nil)
            try await list.release(at: CGPoint(x: 250, y: 240))
            try await list.hold(from: CGPoint(x: 118, y: 160), at: CGPoint(x: 250, y: 240))
            #expect(list.state.heldItemID == 1)
            try await list.release(at: CGPoint(x: 250, y: 240))
            #expect(list.nextItemIDs == [4])
        }

        @Test func aRefusedPlaceShowsNoLineAndMovesNothing() async throws {
            let list = try await MouseDrivenCardList(allowsMove: { _, move in move.destination.nextItemID != 3 })
            defer { list.close() }
            try await list.hold(at: CGPoint(x: 230, y: 240))
            #expect(list.state.heldItemID == 1 && list.state.drawnLine == nil && list.pixels(of: .green).isEmpty)
            try await list.release(at: CGPoint(x: 230, y: 240))
            #expect(list.model.moves.isEmpty)
            try await list.hold(at: CGPoint(x: 250, y: 240))
            #expect(list.state.drawnLine?.midX == 268)
            try await list.release(at: CGPoint(x: 250, y: 240))
            #expect(list.nextItemIDs == [4])
        }

        @Test(arguments: [true, false]) func escOrADropOutsideMovesNothing(isEsc: Bool) async throws {
            let list = try await MouseDrivenCardList()
            defer { list.close() }
            try await list.hold(at: CGPoint(x: 250, y: 240))
            #expect(list.state.drawnLine == CGRect(x: 267, y: 150, width: 2, height: 100))
            if isEsc {
                try MouseDrivenCancelList.press(MouseDrivenCancelList.escapeKeyCode, in: try #require(list.window.host.window))
                #expect(list.state.heldItemID == nil && list.state.overlay?.shownPictureLayer == nil)
            } else {
                try await list.window.send(.leftMouseDragged, CGPoint(x: 150, y: 450))
            }
            #expect(list.state.drawnLine == nil)
            try await list.release(at: CGPoint(x: 150, y: 450))
            #expect(list.model.moves.isEmpty && list.state.heldItemID == nil && list.pixels(of: .red) == Array(68..<128))
        }

        @Test func aClickADoubleClickAndAMenuAreTheCardsAndADragFromThereStillMovesIt() async throws {
            let list = try await MouseDrivenCardList()
            defer { list.close() }
            try await list.window.click(CGPoint(x: 98, y: 200))
            try await list.window.wait("the click is told", until: { list.taps.ids == [1] })
            try await list.doubleClick(CGPoint(x: 166, y: 200))
            try await list.window.wait("the double click is told", until: { list.taps.ids == [1, 2] })
            #expect(try list.window.menu(at: CGPoint(x: 98, y: 200)) == ["Menu of 1"])
            #expect(list.state.heldItemID == nil && list.model.moves.isEmpty)
            try await list.hold(at: CGPoint(x: 250, y: 240))
            try await list.release(at: CGPoint(x: 250, y: 240))
            #expect(list.nextItemIDs == [4] && list.taps.ids == [1, 2])
        }

        /// Cards 80 wide with no space: card 3 is cut off at the right side.
        @Test func atTheCutOffEndOfTheListTheLineIsMovedInAndTheCardLandsThere() async throws {
            let list = try await MouseDrivenCardList(cardWidth: 80, spacing: 0)
            defer { list.close() }
            try await list.hold(from: CGPoint(x: 40, y: 200), at: CGPoint(x: 299, y: 240))
            // Moved in, so that all of it is seen.
            #expect(list.state.drawnLine == CGRect(x: 298, y: 150, width: 2, height: 100))
            try await list.release(at: CGPoint(x: 299, y: 240))
            #expect(list.nextItemIDs == [4])
        }

        /// After a drop the library shows a row that is out of sight by scrolling.
        @Test func aHorizontalListIsScrolledAcrossAndNeverUpOrDown() async throws {
            let list = try await MouseDrivenCardList()
            defer { list.close() }
            try await list.hold(at: CGPoint(x: 150, y: 240))
            let edges = try #require(list.state.overlay?.edgeScroller)
            // In list space: 100 points to the right of what is seen.
            edges.scrollToShow(CGRect(x: 150, y: 320, width: 100, height: 80), in: try #require(edges.scrolledList))
            #expect(list.window.scrollView?.contentView.bounds.origin == CGPoint(x: 100, y: 0))
            try await list.release(at: CGPoint(x: 150, y: 240))
        }

        /// Cards of many heights stand around one middle, as a `LazyHStack` puts them.
        @Test(arguments: [Axis.vertical, .horizontal], [false, true])
        func theAppIsToldWhenItsItemsStandSideBySideAndListAxisWasLeftOut(listAxis: Axis, hasCardsOfManyHeights: Bool) async throws {
            let list = try await MouseDrivenCardList(listAxis: listAxis, hasCardsOfManyHeights: hasCardsOfManyHeights)
            defer { list.close() }
            // It is said a while after the cards were seen so.
            await list.state.itemsSideBySideCheck?.value
            #expect(list.state.hasWarnedOfItemsSideBySide == (listAxis == .vertical))
        }

        @Test func aListThatRunsDownwardIsNotSaidToStandSideBySide() {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.scroll(to: 3_000)
            list.waitUntilStill()
            #expect(list.state.itemsSideBySideCheck == nil && !list.state.hasWarnedOfItemsSideBySide)
        }

        @Test func aListThatChangesItsAxisLetsGoOfTheHeldCard() async throws {
            let list = try await MouseDrivenCardList()
            defer { list.close() }
            try await list.hold(at: CGPoint(x: 250, y: 240))
            list.settings.listAxis = .vertical
            try await list.window.wait("the card is let go", until: { list.state.heldItemID == nil })
            #expect(list.state.drawnLine == nil && list.state.overlay?.shownPictureLayer == nil)
            try await list.release(at: CGPoint(x: 250, y: 240))
            #expect(list.model.moves.isEmpty)
        }
    }
}
