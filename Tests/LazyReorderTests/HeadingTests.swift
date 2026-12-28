import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// How high the headings are, and how often what is in one was evaluated.
@Observable private final class Headings {
    var height: CGFloat = 36
    @ObservationIgnored var headingEvaluationCount = 0
}

/// A list whose headings stay in view, each one blue, with rows of 40. With two lists side by side the groups are one each.
private struct PinnedList: View {
    let model: ListModel, state: DragState<Int, Int>, headings: Headings
    var margin: CGFloat = 0
    var side: CGFloat = 0
    var isSideBySide = false
    var showsDropPulse = false
    /// The heading is a button then.
    var click: (() -> Void)?

    var body: some View {
        Group {
            if isSideBySide {
                HStack(spacing: 0) { ForEach(model.groups) { list([$0]) } }
            } else {
                list(model.groups)
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state
        ))
        .tint(Color(red: 0, green: 1, blue: 0))
        .environment(\._accessibilityReduceMotion, false)
    }

    private func list(_ groups: [ItemGroup]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                ForEach(groups) { group in
                    Section {
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    } header: {
                        LazyReorderHeading(of: group.id) {
                            let _ = headings.headingEvaluationCount += 1
                            let color = Color(red: 0, green: 0, blue: 1).frame(height: headings.height)
                            if let click { Button(action: click) { color }.buttonStyle(.plain) } else { color }
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .contentMargins(.vertical, margin, for: .scrollContent)
        .contentMargins(.horizontal, side, for: .scrollContent)
    }
}

/// A list in the detail of a split view, with one container around it all. A row there is told of in the window.
private struct PinnedColumn: View {
    let model: ListModel, state: DragState<Int, Int>

    var body: some View {
        NavigationSplitView {
            Text("side")
        } detail: {
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    Section {
                        LazyReorderForEach(model.groups[0].items, in: 0) { TestRow(item: $0, model: model) }
                    } header: {
                        LazyReorderHeading(of: 0) { Color(red: 0, green: 0, blue: 1).frame(height: 36) }
                    }
                }
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: [0], showsDropPulse: false, move: { model.moves.append($0); $0.apply(to: &model.groups, items: \.items) }, preview: nil, state: state
        ))
    }
}

private struct PinnedSingle: View {
    let model: ListModel, state: DragState<Int, LazyReorderSingleGroup>

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    LazyReorderForEach(model.groups[0].items) { TestRow(item: $0, model: model) }
                } header: {
                    LazyReorderHeading { Color(red: 0, green: 0, blue: 1).frame(height: 36) }
                }
            }
        }
        .modifier(ReorderContainer<Item, LazyReorderSingleGroup, EmptyView>(groupIDs: [LazyReorderSingleGroup()], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }
}

/// Headings that stay in view. A heading is 36 high and a row 40. So in a list scrolled by 200 the row of item 4 stands
/// at -4 to 36, right under the heading, and that of item 5, the red one, right below it.
@Suite(.serialized) struct HeadingTests {
    private typealias Move = LazyReorderMove<Int, Int>

    private static func model(_ first: Int = 20) -> ListModel {
        ListModel([ItemGroup(id: 0, items: (0..<first).map { Item(id: $0) }), ItemGroup(id: 1, items: (100..<130).map { Item(id: $0) })])
    }

    private func pinned(_ model: ListModel = model(), at offset: CGFloat = 0, margin: CGFloat = 0, headings: Headings = Headings()) -> HiddenWindowList {
        let list = HiddenWindowList(model) { PinnedList(model: $0, state: $1, headings: headings, margin: margin) }
        list.scroll(to: offset)
        list.waitUntilStill()
        return list
    }

    private func frame(_ item: Int, in list: HiddenWindowList) -> CGRect? { list.state.rowRecords[item]?.row?.frame }

    /// The list at the right of two side by side.
    private func rightScrollView(of list: HiddenWindowList) throws -> NSScrollView {
        func scrollViews(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
        return try #require(scrollViews(in: list.view).max { $0.convert(CGPoint.zero, to: nil).x < $1.convert(CGPoint.zero, to: nil).x })
    }

    private func scroll(_ scrollView: NSScrollView, to y: CGFloat, in list: HiddenWindowList) {
        // With margins at the sides it stands at another place across than 0.
        scrollView.contentView.scroll(to: CGPoint(x: scrollView.contentView.bounds.minX, y: y))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        list.waitUntilStill()
    }

    /// The item is let go here. What the app is told of it.
    private func drop(_ point: CGPoint, in list: HiddenWindowList) -> [Move] {
        list.drop(point)
        list.turn()
        list.waitUntilStill()
        return list.model.moves
    }

    private func cancelDrag(in list: HiddenWindowList) {
        list.state.cancel()
        list.state.dragEnded(pressNumber: list.state.pressNumber)
        list.waitUntilStill()
    }

    @Test func aPressOnAPinnedHeadingTakesNothing() {
        let list = pinned(at: 200)
        defer { list.close() }
        #expect(frame(4, in: list) == CGRect(x: 0, y: -4, width: 300, height: 40), "item 4 lies under the heading")
        list.hold(from: CGPoint(x: 40, y: 12), at: CGPoint(x: 40, y: 200))
        #expect(list.state.heldItemID == nil && list.state.heldPicture == nil && list.state.line == nil && list.state.overlay?.shownPictureLayer == nil)
        #expect(drop(CGPoint(x: 40, y: 200), in: list).isEmpty)
    }

    /// In a margin the list is seen above the heading too: a press there takes the row that is seen, one on the heading
    /// takes nothing.
    @Test func aPressInAMarginAboveTheHeadingTakesTheRowThere() throws {
        // The list is seen from 30 on, and item 4 stands at 26 to 66: all but 4 points of it under the heading.
        let list = pinned(at: 170, margin: 30)
        defer { list.close() }
        #expect(frame(4, in: list)?.minY == 26 && list.state.rowRecords[4]?.row?.viewport?.minY == 30)
        list.hold(from: CGPoint(x: 40, y: 45), at: CGPoint(x: 40, y: 200))
        #expect(list.state.heldItemID == nil, "on the heading")
        cancelDrag(in: list)
        list.hold(from: CGPoint(x: 40, y: 28), at: CGPoint(x: 40, y: 200))
        let layer = try #require(list.state.overlay?.shownPictureLayer)
        #expect(list.state.heldItemID == 4 && list.state.heldPicture?.size.height == 4 && layer.frame.height == 4, "\(layer.frame)")
        #expect(try !hasBlue(list))
        cancelDrag(in: list)
    }

    @Test func aPressRightBelowItTakesTheRow() {
        // Item 4 at 16 to 56: the upper half of it under the heading.
        let list = pinned(at: 180)
        defer { list.close() }
        list.hold(from: CGPoint(x: 40, y: 40), at: CGPoint(x: 40, y: 200))
        #expect(list.state.heldItemID == 4)
        #expect(list.state.heldPicture?.size.height == 20 && list.state.heldPicture?.grabPoint.y == 4)
        cancelDrag(in: list)
    }

    @Test(arguments: [12, 30, 40] as [CGFloat]) func overAPinnedHeadingThePlaceIsRightBelowIt(y: CGFloat) {
        for (offset, before) in [(200, 5), (0, 0)] as [(CGFloat, Int)] {
            let list = pinned(at: offset)
            defer { list.close() }
            let item = 8, row = frame(item, in: list)!
            list.hold(from: CGPoint(x: 40, y: row.midY), at: CGPoint(x: 40, y: y))
            // At the start the heading covers no row, and the place below it is the first one.
            #expect(list.state.line?.midY == 37, "\(offset): \(String(describing: list.state.line))")
            #expect(drop(CGPoint(x: 40, y: y), in: list) == [MoveEnd(itemID: item, groupID: 0, nextItemID: before)], "\(offset)")
        }
    }

    /// A pointer in the margin above the heading means the place below it too.
    @Test func overTheMarginAboveAHeadingThePlaceIsBelowTheHeading() {
        // Seen from 30 on, the heading to 66: item 5 stands right below it.
        let list = pinned(at: 170, margin: 30)
        defer { list.close() }
        #expect(frame(5, in: list)?.minY == 66)
        list.hold(from: CGPoint(x: 40, y: 246), at: CGPoint(x: 40, y: 10))
        #expect(list.state.line?.midY == 67, "\(String(describing: list.state.line))")
        #expect(drop(CGPoint(x: 40, y: 10), in: list) == [MoveEnd(itemID: 9, groupID: 0, nextItemID: 5)])
    }

    @Test func theLineIsNeverUnderAHeading() {
        let list = pinned(at: 160)
        defer { list.close() }
        let start = CGPoint(x: 40, y: frame(8, in: list)!.midY)
        list.hold(from: start, at: CGPoint(x: 40, y: 200))
        // Through a row and a half, and on to where the heading of the next group pushes this one out.
        for offset in Array(stride(from: 160, through: 220, by: 5)) + Array(stride(from: 800, through: 836, by: 4)) as [CGFloat] {
            list.scroll(to: offset)
            list.waitUntilStill(2)
            // Where the heading of the next group has come to the top it is the one that covers.
            let below: CGFloat = offset >= 835 ? 36 : min(36, 836 - offset)
            for y in [2, 12, 30, 36, 40, 56] as [CGFloat] {
                list.hold(from: start, at: CGPoint(x: 40, y: y))
                #expect((list.state.line?.minY ?? -1) >= below, "at \(offset), \(y): \(String(describing: list.state.line))")
            }
        }
        cancelDrag(in: list)
    }

    /// Whether the picture that is held has something of a heading in it.
    private func hasBlue(_ list: HiddenWindowList) throws -> Bool {
        let picture = NSBitmapImageRep(cgImage: try #require(list.state.overlay?.shownPicture))
        return (0..<picture.pixelsHigh).contains { y in
            picture.colorAt(x: picture.pixelsWide / 2, y: y).map { $0.blueComponent > 0.7 && $0.redComponent < 0.5 } ?? false
        }
    }

    @Test func thePictureHasNothingOfTheHeading() throws {
        let list = pinned(at: 180)
        defer { list.close() }
        #expect(frame(4, in: list)?.minY == 16)
        list.hold(from: CGPoint(x: 40, y: 45), at: CGPoint(x: 40, y: 200))
        let layer = try #require(list.state.overlay?.shownPictureLayer)
        // Held at the same point of the row: 9 below the heading, at 200.
        #expect(list.state.heldItemID == 4 && layer.frame.height == 20 && layer.frame.minY == 191, "\(layer.frame)")
        #expect(try !hasBlue(list))
        cancelDrag(in: list)
    }

    enum From: CaseIterable { case below, above, anotherList }

    @Test(arguments: From.allCases) func anItemDroppedThereIsSeenBelowTheHeading(from: From) throws {
        let model = Self.model(), headings = Headings(), red = 5
        let list = HiddenWindowList(model) { PinnedList(model: $0, state: $1, headings: headings, isSideBySide: from == .anotherList) }
        defer { list.close() }
        let x: CGFloat, expected: MoveEnd<Int, Int>, start: CGPoint
        switch from {
        case .below:
            // Item 0 lies under the heading, the red one far below.
            list.scroll(to: 40)
            list.waitUntilStill()
            (x, expected, start) = (40, MoveEnd(itemID: red, groupID: 0, nextItemID: 1), CGPoint(x: 40, y: frame(red, in: list)!.midY))
            list.hold(from: start, at: CGPoint(x: x, y: 12))
        case .above:
            (x, expected, start) = (40, MoveEnd(itemID: red, groupID: 0, nextItemID: 15), CGPoint(x: 40, y: frame(red, in: list)!.midY))
            list.hold(from: start, at: CGPoint(x: x, y: 300))
            list.scroll(to: 600)
            list.waitUntilStill()
            #expect(frame(14, in: list)?.minY == -4 && (frame(red, in: list)?.maxY ?? 0) <= 0)
            list.hold(from: start, at: CGPoint(x: x, y: 12))
        case .anotherList:
            // Item 100 is partly under the heading: the red one lands there, and the list has to scroll for it.
            scroll(try rightScrollView(of: list), to: 10, in: list)
            #expect(frame(100, in: list)?.minY == 26)
            (x, expected, start) = (200, MoveEnd(itemID: red, groupID: 1, nextItemID: 100), CGPoint(x: 40, y: frame(red, in: list)!.midY))
            list.hold(from: start, at: CGPoint(x: x, y: 12))
        }
        #expect(list.state.line?.midY == 37, "\(String(describing: list.state.line))")
        #expect(drop(CGPoint(x: x, y: 12), in: list) == [expected])
        #expect(list.pixelRows(of: .red, x: 290) == 36...75, "\(String(describing: list.pixelRows(of: .red, x: 290))), row \(String(describing: frame(red, in: list)))")
    }

    /// Held on the heading the pointer is near the upper edge all the same: the list scrolls up, also one that the
    /// pointer comes to right on its heading.
    @Test(arguments: [false, true]) func theListScrollsWhileTheItemIsHeldOnItsHeading(isFromAnotherList: Bool) throws {
        let model = Self.model(), headings = Headings()
        let list = HiddenWindowList(model) { PinnedList(model: $0, state: $1, headings: headings, isSideBySide: isFromAnotherList) }
        defer { list.close() }
        let scrollView = isFromAnotherList ? try rightScrollView(of: list) : try #require(list.scrollView)
        scroll(scrollView, to: 200, in: list)
        // Item 5: right below the heading of its list, or where it was at the start of the one at the left.
        let row = try #require(frame(5, in: list))
        list.hold(from: CGPoint(x: 40, y: row.midY), at: CGPoint(x: isFromAnotherList ? 200 : 40, y: 12))
        let edges = try #require(list.state.overlay?.edgeScroller)
        #expect(edges.isRunning && scrollView.contentView.bounds.minY == 200)
        for _ in 0..<240 where edges.isRunning {
            edges.step(seconds: 1 / 120)
            list.turn()
        }
        #expect(scrollView.contentView.bounds.minY == 0, "\(scrollView.contentView.bounds.minY)")
        #expect(list.state.line?.midY == 37, "\(String(describing: list.state.line))")
        cancelDrag(in: list)
    }

    /// In a margin beside its own row the line is at that row, and not across the heading.
    @Test func inAMarginAtTheSideTheLineOfItsOwnRowIsBelowTheHeading() throws {
        let model = Self.model(), headings = Headings()
        let list = HiddenWindowList(model) { PinnedList(model: $0, state: $1, headings: headings, side: 20) }
        defer { list.close() }
        scroll(try #require(list.scrollView), to: 180, in: list)
        // Item 4 at 16 to 56, the upper half of it under the heading. At 10 across the list is in its margin.
        let row = try #require(list.state.rowRecords[4]?.row)
        #expect(abs(row.frame.minY - 16) < 0.6 && abs(row.frame.minX - 20) < 0.6 && (row.viewport?.minX ?? 0) > 10, "row \(row.frame), seen \(String(describing: row.viewport))")
        list.hold(from: CGPoint(x: 40, y: 40), at: CGPoint(x: 10, y: 20))
        #expect(list.state.heldItemID == 4 && list.state.line?.midY == 37, "\(String(describing: list.state.line))")
        #expect(drop(CGPoint(x: 10, y: 20), in: list).isEmpty)
    }

    /// The own row in the margin above the list: the line is at it, above or below a heading as the row is seen.
    @Test func inTheMarginAboveTheLineOfItsOwnRowIsNotUnderAHeading() {
        func line(_ model: ListModel, at offset: CGFloat, press: CGFloat, to y: CGFloat) -> CGFloat? {
            let list = pinned(model, at: offset, margin: 30)
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: press), at: CGPoint(x: 40, y: y))
            let line = list.state.line?.midY
            #expect(drop(CGPoint(x: 40, y: y), in: list).isEmpty, "its own place")
            return line
        }
        // Item 4 at 26 to 66: seen in 4 points above the heading, at 30 to 66.
        #expect(line(Self.model(), at: 170, press: 28, to: 29) == 26)
        // At its start the list has nothing above the heading: the first row is below it.
        #expect(line(Self.model(), at: -30, press: 86, to: 10) == 67)
        // The heading is pushed up into the margin, to 20 to 56, over item 2 at 16 to 56. The pointer is on it.
        #expect(line(Self.model(3), at: 100, press: 18, to: 25) == 57)
    }

    @Test func aButtonInAPinnedHeadingIsClicked() async throws {
        let model = Self.model(), state = DragState<Int, Int>(), headings = Headings()
        var clicks = 0
        let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: PinnedList(model: model, state: state, headings: headings, click: { clicks += 1 }))
        host.sizingOptions = []
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.orderOut(nil) }
        #expect(window.screen == nil)
        func waitUntilStill() async throws {
            try await sleepUntil(stillTurns: 5, snapshot: { DragSnapshot(state) }, condition: { !state.rowRecords.isEmpty }, turn: host.layoutSubtreeIfNeeded)
        }
        try await waitUntilStill()
        func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView(in:)).first }
        let list = try #require(firstScrollView(in: host))
        list.contentView.scroll(to: CGPoint(x: 0, y: 200))
        list.reflectScrolledClipView(list.contentView)
        try await waitUntilStill()
        #expect(state.rowRecords[4]?.row?.frame.minY == -4, "item 4 lies under the heading")
        // A shaky click.
        for (type, y) in [(.leftMouseDown, 12), (.leftMouseDragged, 14), (.leftMouseUp, 14)] as [(NSEvent.EventType, CGFloat)] {
            window.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
            )))
            try await waitUntilStill()
        }
        try await sleepUntil("the button is clicked", snapshot: { clicks }, condition: { clicks == 1 })
        #expect(state.heldItemID == nil && model.moves.isEmpty)
    }

    @Test func thePulseIsNotOverTheHeading() throws {
        let model = Self.model(), headings = Headings()
        let list = HiddenWindowList(model) { PinnedList(model: $0, state: $1, headings: headings, showsDropPulse: true) }
        defer { list.close() }
        list.scroll(to: 200)
        list.waitUntilStill()
        let stage = try #require(list.state.overlay)
        // Where its clip starts, as the list sees it: the band can't be seen above that.
        func top() throws -> CGFloat { stage.convertFromLayer(try #require(list.state.pulses[8]?.band.clipLayer).frame).minY }
        // Held back until the end of the test: else a window that is not shown throws the pulse away.
        CATransaction.begin()
        defer { CATransaction.commit() }
        list.state.startPulse(around: 8, since: CACurrentMediaTime())
        #expect(try top() == 36, "its row is in mid view, and the list is cut at the heading all the same")
        // Its row goes under the heading with its upper half.
        list.scroll(to: 340)
        list.waitUntilStill(2)
        #expect(frame(8, in: list)?.minY == 16)
        #expect(try top() == 36)
        #expect(stage.startedPulses.last.map { $0.area.minY } == 36)
    }

    @Test func whileOneHeadingPushesAnotherTheLowerEdgeCounts() {
        let list = pinned(Self.model(3), at: 150)
        defer { list.close() }
        // The first heading is pushed out, and is at -30 to 6. The next one is in the list, at 6 to 42.
        #expect(frame(2, in: list)?.minY == -34 && frame(100, in: list)?.minY == 42)
        list.hold(from: CGPoint(x: 40, y: 3), at: CGPoint(x: 40, y: 200))
        #expect(list.state.heldItemID == nil, "item 2 lies under it")
        cancelDrag(in: list)
        let start = CGPoint(x: 40, y: frame(104, in: list)!.midY)
        list.hold(from: start, at: CGPoint(x: 40, y: 3))
        #expect(list.state.line?.midY == 7, "\(String(describing: list.state.line))")
        // The next one has come to the top, at 1 to 37: from then on it is the one that covers.
        list.scroll(to: 155)
        list.waitUntilStill()
        list.hold(from: start, at: CGPoint(x: 40, y: 12))
        #expect(list.state.line?.midY == 38, "\(String(describing: list.state.line))")
        #expect(drop(CGPoint(x: 40, y: 12), in: list) == [MoveEnd(itemID: 104, groupID: 1, nextItemID: 100)])
    }

    /// The end of the group above and the start of the one below, as with a heading that is not known.
    @Test func aHeadingInMidViewChangesNothing() {
        let list = pinned(Self.model(3))
        defer { list.close() }
        let start = CGPoint(x: 40, y: frame(104, in: list)!.midY)
        for (y, line) in [(165, 156), (185, 192)] as [(CGFloat, CGFloat)] {
            list.hold(from: start, at: CGPoint(x: 40, y: y))
            #expect(list.state.line?.midY == line, "at \(y): \(String(describing: list.state.line))")
        }
        cancelDrag(in: list)
    }

    @Test func aHeadingThatChangesItsHeightMovesThePlace() throws {
        let headings = Headings(), list = pinned(at: 200, headings: headings)
        defer { list.close() }
        list.hold(from: CGPoint(x: 40, y: frame(8, in: list)!.midY), at: CGPoint(x: 40, y: 12))
        #expect(list.state.line?.midY == 37)
        headings.height = 60
        list.wait("the heading is higher") { list.state.headings.headingFrames.contains { $0.frame.minY == 0 && $0.frame.height == 60 } }
        // Where the rows stand then is for SwiftUI to say. The place is right below the new lower edge.
        let row = try #require(list.state.rowRecords.values.compactMap(\.row?.frame).filter { $0.minY <= 60 && $0.maxY > 60 }.first)
        let line = max(61, 60 < row.midY ? row.minY : row.maxY)
        #expect(list.state.line?.midY == line, "\(String(describing: list.state.line)), row \(row)")
        cancelDrag(in: list)
    }

    @Test func aPointerMoveEvaluatesNoHeading() {
        let headings = Headings(), list = pinned(at: 200, headings: headings)
        defer { list.close() }
        let start = CGPoint(x: 40, y: frame(8, in: list)!.midY), evaluated = headings.headingEvaluationCount
        #expect(evaluated > 0)
        for y in [12, 60, 200, 20, 300] as [CGFloat] {
            list.hold(from: start, at: CGPoint(x: 40, y: y))
            list.waitUntilStill(2)
        }
        #expect(list.state.line != nil && headings.headingEvaluationCount == evaluated, "\(headings.headingEvaluationCount - evaluated)")
        cancelDrag(in: list)
    }

    @Test func aHeadingOfAListWithoutGroupsTakesNoPressEither() {
        let state = DragState<Int, LazyReorderSingleGroup>(), model = Self.model()
        let list = HiddenWindowList(model) { model, _ in PinnedSingle(model: model, state: state) }
        defer { list.close() }
        list.wait("the rows are there") { !state.rowRecords.isEmpty }
        list.scroll(to: 200)
        list.wait("item 4 is under the heading") { state.rowRecords[4]?.row?.frame.minY == -4 }
        for _ in 0..<2 { state.drag(from: CGPoint(x: 40, y: 12), to: CGPoint(x: 40, y: 200), takesPicture: true) }
        #expect(state.heldItemID == nil)
        state.drop(at: CGPoint(x: 40, y: 200)) { _ in }
        for _ in 0..<2 { state.drag(from: CGPoint(x: 40, y: 56), to: CGPoint(x: 40, y: 200), takesPicture: true) }
        #expect(state.heldItemID == 5)
        state.cancel()
    }

    /// The place of the heading and of the rows is told in the window here, and counted from the container.
    @Test func aHeadingInAColumnOfASplitViewTakesNoPress() throws {
        let model = Self.model(), state = DragState<Int, Int>()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 400), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: PinnedColumn(model: model, state: state))
        host.sizingOptions = []
        host.sceneBridgingOptions = [.all]
        window.contentView = host
        defer { window.contentView = nil }
        func wait(_ what: Comment, until isSo: () -> Bool) {
            turnUntil(what, stillTurns: 20, snapshot: { DragSnapshot(state) }, condition: isSo) {
                host.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0.003, false)
            }
        }
        wait("the list is there") { state.overlay != nil && state.rowRecords[0]?.row?.viewport != nil }
        func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView(in:)).first }
        let list = try #require(firstScrollView(in: host)), visibleArea = try #require(state.rowRecords[0]?.row?.viewport)
        // Item 4 comes to 4 above the upper edge, right under the heading.
        let distance = try #require(state.rowRecords[4]?.row?.frame).minY - (visibleArea.minY - 4)
        list.contentView.scroll(to: CGPoint(x: list.contentView.bounds.minX, y: list.contentView.bounds.minY + distance))
        list.reflectScrolledClipView(list.contentView)
        wait("item 4 is under the heading") { state.rowRecords[4]?.row.map { abs($0.frame.minY - (visibleArea.minY - 4)) < 0.6 } ?? false }
        let onHeading = CGPoint(x: visibleArea.midX, y: visibleArea.minY + 12)
        func hold(from start: CGPoint, at end: CGPoint) { for _ in 0..<2 { state.drag(from: start, to: end, takesPicture: true) } }
        hold(from: onHeading, at: CGPoint(x: visibleArea.midX, y: visibleArea.minY + 200))
        #expect(state.heldItemID == nil)
        state.drop(at: onHeading) { _ in }
        hold(from: CGPoint(x: visibleArea.midX, y: try #require(state.rowRecords[8]?.row?.frame).midY), at: onHeading)
        #expect(state.heldItemID == 8 && state.line.map { abs($0.midY - (visibleArea.minY + 37)) < 0.6 } == true, "\(String(describing: state.line)), seen \(visibleArea)")
        state.drop(at: onHeading) { model.moves.append($0) }
        #expect(model.moves == [MoveEnd(itemID: 8, groupID: 0, nextItemID: 5)])
    }

    // MARK: The rule, with plain values

    private let view = CGRect(x: 0, y: 0, width: 300, height: 400)

    private func heading(_ y: CGFloat, height: CGFloat = 36, in visible: CGRect? = nil) -> HeadingFrame {
        HeadingFrame(frame: CGRect(x: 0, y: y, width: 300, height: height), viewport: visible ?? view)
    }

    @Test func aHeadingCoversFromTheUpperEdgeDownToItsOwnLowerEdge() {
        func top(_ headings: [HeadingFrame]) -> CGFloat { HeadingCover.areaBelowHeadings(view, of: view, under: headings).minY }
        #expect(top([]) == 0 && top([heading(0)]) == 36 && top([heading(1)]) == 37 && top([heading(2)]) == 0, "in mid view from 2 on")
        #expect(top([heading(-20), heading(16)]) == 16 && top([heading(-35), heading(1)]) == 37 && top([heading(1), heading(-35)]) == 37)
        #expect(top([heading(-50)]) == 0, "all of it is above")
        // As much of the list is left as an item needs to be seen.
        #expect(top([heading(0, height: 500)]) == 392)
        #expect(top([heading(0, in: view.offsetBy(dx: 300, dy: 0))]) == 0, "of another list")
        // With margins: what is above the lower edge of the heading goes, and nothing when none covers.
        let visible = CGRect(x: 0, y: 30, width: 300, height: 340), all = view
        #expect(HeadingCover.areaBelowHeadings(all, of: visible, under: [heading(30, in: visible)]) == CGRect(x: 0, y: 66, width: 300, height: 334))
        #expect(HeadingCover.areaBelowHeadings(all, of: visible, under: []) == all)
    }

    @Test func thePartAroundAPointEndsAtTheHeadings() {
        let visible = CGRect(x: 0, y: 30, width: 300, height: 340), row = CGRect(x: 0, y: 10, width: 300, height: 80)
        func part(_ y: CGFloat, _ headings: [HeadingFrame]) -> CGRect { HeadingCover.areaBetweenHeadings(row, around: y, of: visible, without: headings) }
        #expect(part(20, [heading(30, in: visible)]) == CGRect(x: 0, y: 10, width: 300, height: 20))
        #expect(part(70, [heading(30, in: visible)]) == CGRect(x: 0, y: 66, width: 300, height: 24))
        #expect(part(20, []) == row && part(20, [heading(30, in: view)]) == row, "of another list")
    }

    /// A list in another one that scrolls, each with a heading at its upper edge: the inner one is the one under the pointer.
    @Test func ofListsInEachOtherTheInnerOneCounts() throws {
        let inner = CGRect(x: 0, y: 100, width: 300, height: 200)
        let row = RowFrame(id: 1, group: 1, frame: CGRect(x: 0, y: 130, width: 300, height: 40), viewport: inner)
        for headings in [[heading(0), heading(100, in: inner)], [heading(100, in: inner), heading(0)]] {
            let line = DropTarget<Int, Int>.find(at: CGPoint(x: 40, y: 112), in: view, rows: [row], emptyGroups: [], headings: headings)?.line
            #expect(line?.midY == 137, "\(String(describing: line))")
        }
    }

    /// An empty group that a heading lies over is painted below it, and takes nothing when too little is left.
    @Test func anEmptyGroupUnderAHeadingIsPaintedBelowIt() {
        func area(emptyGroupAt y: CGFloat) -> CGRect? {
            let emptyGroup = EmptyGroupFrame(group: 1, frame: CGRect(x: 0, y: y, width: 300, height: 32), viewport: view)
            return DropTarget<Int, Int>.find(at: CGPoint(x: 40, y: 12), in: view, rows: [], emptyGroups: [emptyGroup], headings: [heading(0)])?.highlight
        }
        #expect(area(emptyGroupAt: 16) == CGRect(x: 0, y: 36, width: 300, height: 12))
        #expect(area(emptyGroupAt: 6) == nil, "2 points of it are seen")
    }
}
