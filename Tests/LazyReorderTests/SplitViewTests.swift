import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Where the container stands around a `NavigationSplitView`.
private enum Layout: CaseIterable {
    /// A list in the detail, under a toolbar.
    case detail
    /// The same, with the container 40 from the left of the window and 30 from its top.
    case padded
    /// A list in each column.
    case columns

    /// Of the model: the list in the detail, and the one in the sidebar if there is one.
    var groupIndices: [Int] { self == .columns ? [0, 1] : [0] }
}

/// The room the app has around the container.
@Observable private final class ContainerPadding {
    var leading: CGFloat
    var top: CGFloat

    init(leading: CGFloat, top: CGFloat) { (self.leading, self.top) = (leading, top) }
}

private struct Split: View {
    let layout: Layout, model: ListModel, state: DragState<Int, Int>, containerPadding: ContainerPadding

    var body: some View {
        NavigationSplitView {
            if layout == .columns { list(1) } else { Text("side") }
        } detail: {
            list(0).toolbar { Button("One") {} }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); $0.apply(to: &model.groups, items: \.items) }, preview: nil, state: state
        ))
        .padding(.leading, containerPadding.leading)
        .padding(.top, containerPadding.top)
    }

    private func list(_ groupIndex: Int) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                LazyReorderForEach(model.groups[groupIndex].items, in: groupIndex) { item in
                    Text("\(item.id)").frame(maxWidth: .infinity).frame(height: 40)
                }
            }
        }
    }
}

/// A split view in a window that is never shown, 900 by 400, whose content goes under its title bar, as with a sidebar in an
/// app. The list in the detail has the items from 0 on, the one in the sidebar those from 1,000 on. Where a row is, AppKit
/// alone says it here, in the container.
private final class SplitWindow {
    let model: ListModel, state = DragState<Int, Int>(), containerPadding: ContainerPadding
    private let window: NSWindow, host: NSHostingView<Split>

    init(_ layout: Layout, sidebarItems: Int = 200) {
        model = ListModel([ItemGroup(id: 0, items: (0..<200).map { Item(id: $0) }), ItemGroup(id: 1, items: (1_000..<1_000 + sidebarItems).map { Item(id: $0) })])
        containerPadding = ContainerPadding(leading: layout == .padded ? 40 : 0, top: layout == .padded ? 30 : 0)
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 400), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        host = NSHostingView(rootView: Split(layout: layout, model: model, state: state, containerPadding: containerPadding))
        host.sizingOptions = []
        host.sceneBridgingOptions = [.all]
        window.contentView = host
        wait("the lists are there") { scrollViews.count == layout.groupIndices.count && state.overlay != nil && !state.rowRecords.isEmpty }
    }

    func close() {
        #expect(!window.isVisible)
        window.contentView = nil
    }

    private struct SplitViewSnapshot: Equatable {
        let drag: DragSnapshot, places: [CGPoint], corner: CGPoint?
    }

    private func currentSnapshot() -> SplitViewSnapshot {
        SplitViewSnapshot(drag: DragSnapshot(state), places: scrollViews.map(\.contentView.bounds.origin), corner: state.overlay.map { _ in corner })
    }

    private func turn() {
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
    }

    /// Waits until something is so, and the lists have stood still after it.
    func wait(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool = { true }) {
        turnUntil(what, stillTurns: 20, sourceLocation: sourceLocation, snapshot: currentSnapshot, condition: condition, turn: turn)
    }

    /// The same for what is animated.
    func waitUntilStill(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) async throws {
        try await sleepUntil(what, stillTurns: 5, sourceLocation: sourceLocation, snapshot: currentSnapshot, condition: condition, turn: host.layoutSubtreeIfNeeded)
    }

    /// The upper left corner of the container in the window.
    var corner: CGPoint { host.convert(state.overlay!.bounds, from: state.overlay).origin }

    /// From the left, by where each is seen: the one of the detail goes on under the sidebar.
    private var scrollViews: [NSScrollView] {
        func scrollViews(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
        func left(_ list: NSScrollView) -> CGFloat { list.convert(list.bounds, to: nil).minX + list.contentInsets.left }
        return scrollViews(in: host).sorted { left($0) < left($1) }
    }

    func list(_ groupIndex: Int) -> NSScrollView { groupIndex == 0 ? scrollViews.last! : scrollViews.first! }

    func position(of id: Int) -> (groupIndex: Int, index: Int) {
        model.groups.indices.lazy.compactMap { groupIndex in self.model.groups[groupIndex].items.firstIndex { $0.id == id }.map { (groupIndex, $0) } }.first!
    }

    /// Where the list of a group is seen.
    func visibleArea(_ groupIndex: Int) -> CGRect {
        let list = list(groupIndex), all = state.overlay!.convert(list.contentView.bounds, from: list.contentView), inset = list.contentInsets
        return CGRect(x: all.minX + inset.left, y: all.minY + inset.top, width: all.width - inset.left - inset.right, height: all.height - inset.top - inset.bottom)
    }

    /// Where the row of an item is: rows of 40 from the start of what its list holds.
    func row(_ id: Int) -> CGRect {
        let (groupIndex, index) = position(of: id), visible = visibleArea(groupIndex)
        let top = state.overlay!.convert(CGPoint(x: 0, y: CGFloat(index) * 40), from: list(groupIndex).documentView).y
        return CGRect(x: visible.minX, y: top, width: visible.width, height: 40)
    }

    /// The items whose rows are seen whole.
    var shown: [Int] { state.rowRecords.keys.filter { visibleArea(position(of: $0).groupIndex).insetBy(dx: -0.6, dy: -0.6).contains(row($0)) }.sorted() }

    /// The items whose rows say that they are somewhere else, or seen somewhere else.
    var itemsWithWrongFrames: [Int] {
        state.rowRecords.keys.filter { !isSame(state.rowRecords[$0]?.row?.frame, row($0)) || !isSame(state.rowRecords[$0]?.row?.viewport, visibleArea(position(of: $0).groupIndex)) }.sorted()
    }

    /// Two movements to the same point: with the second one the row is dimmed and the line there.
    func hold(from start: CGPoint, at end: CGPoint) {
        for _ in 0..<2 { state.drag(from: start, to: end, takesPicture: true) }
    }

    func cancelDrag() {
        state.cancel()
        state.dragEnded(pressNumber: state.pressNumber)
    }

    /// The steps of a list that scrolls by itself: no display calls for them here.
    func runEdgeScroll(frames: Int) {
        for _ in 0..<frames where state.overlay?.edgeScroller.isRunning == true {
            state.overlay?.edgeScroller.step(seconds: 1 / 120)
            turn()
        }
    }
}

private func isSame(_ one: CGRect?, _ other: CGRect) -> Bool {
    one.map { abs($0.minX - other.minX) < 0.6 && abs($0.minY - other.minY) < 0.6 && abs($0.maxX - other.maxX) < 0.6 && abs($0.maxY - other.maxY) < 0.6 } ?? false
}

extension HiddenWindowListTests {
    /// One container around a `NavigationSplitView`. In a column SwiftUI does not find the coordinates of the container and
    /// tells a row its place in the window (macOS 27.3): should that change, the rows here say so.
    @Suite struct SplitViewTests {
        @Test(arguments: Layout.allCases) fileprivate func theRowsSayWhereTheyAre(layout: Layout) {
            let split = SplitWindow(layout)
            defer { split.close() }
            for groupIndex in layout.groupIndices { #expect(split.shown.filter { split.position(of: $0).groupIndex == groupIndex }.count >= 7) }
            #expect(split.itemsWithWrongFrames.isEmpty, "\(split.itemsWithWrongFrames)")
        }

        @Test(arguments: Layout.allCases) fileprivate func theItemUnderThePressIsTaken(layout: Layout) {
            let split = SplitWindow(layout)
            defer { split.close() }
            let shown = split.shown
            #expect(shown.count >= 7 * layout.groupIndices.count)
            var wrong: [String] = []
            for id in shown {
                let row = split.row(id), point = CGPoint(x: row.minX + 20, y: row.midY)
                split.hold(from: point, at: CGPoint(x: point.x, y: point.y + 1))
                let picture = split.state.overlay?.shownPictureLayer?.frame
                if split.state.heldItemID != id || picture.map({ abs($0.minY - row.minY - 1) <= 1 }) != true {
                    wrong.append("\(id): holds \(String(describing: split.state.heldItemID)), its picture at \(String(describing: picture))")
                }
                split.cancelDrag()
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }

        @Test(arguments: Layout.allCases) fileprivate func theListScrollsAtBothEdges(layout: Layout) throws {
            let split = SplitWindow(layout)
            defer { split.close() }
            for groupIndex in layout.groupIndices {
                let id = try #require(split.shown.filter { split.position(of: $0).groupIndex == groupIndex }.dropFirst(2).first)
                let row = split.row(id), from = CGPoint(x: row.minX + 20, y: row.midY), seen = split.visibleArea(groupIndex)
                let list = split.list(groupIndex), start = list.contentView.bounds.minY
                split.hold(from: from, at: CGPoint(x: from.x, y: seen.maxY - 3))
                split.runEdgeScroll(frames: 90)
                #expect(list.contentView.bounds.minY - start > 100, "down in group \(groupIndex)")
                split.hold(from: from, at: CGPoint(x: from.x, y: seen.minY + 3))
                split.runEdgeScroll(frames: 1_000)
                #expect(abs(list.contentView.bounds.minY - start) < 0.6, "up in group \(groupIndex)")
                split.cancelDrag()
                split.wait("the lists stand still")
            }
        }

        @Test(arguments: Layout.allCases) fileprivate func aDropLandsWhereTheLineIs(layout: Layout) {
            let split = SplitWindow(layout)
            defer { split.close() }
            // Over the lower half of a row it goes after that one, over the upper half before it.
            var drops = [(item: 1, beside: 4, isAfter: true), (item: 6, beside: 2, isAfter: false)]
            // And from one column to the other.
            if layout == .columns { drops += [(item: 2, beside: 1_003, isAfter: true), (item: 1_005, beside: 5, isAfter: false)] }
            for drop in drops {
                let from = split.row(drop.item), other = split.row(drop.beside)
                let edge = drop.isAfter ? other.maxY : other.minY, point = CGPoint(x: other.minX + 20, y: drop.isAfter ? edge - 8 : edge + 8)
                let (groupIndex, index) = split.position(of: drop.beside)
                let before = drop.isAfter ? split.model.groups[groupIndex].items[index + 1].id : drop.beside
                split.hold(from: CGPoint(x: from.minX + 20, y: from.midY), at: point)
                let line = split.state.line
                split.model.moves = []
                split.state.drop(at: point) { split.model.moves.append($0); $0.apply(to: &split.model.groups, items: \.items) }
                split.state.dragEnded(pressNumber: split.state.pressNumber)
                split.wait("the rows stand in their new order") { split.state.rowRecords[drop.item]?.row != nil }
                #expect(line.map { abs($0.midY - edge) < 0.6 && abs($0.minX - other.minX) < 0.6 } == true, "\(drop): \(String(describing: line)), not at \(edge)")
                #expect(split.model.moves == [LazyReorderMove(itemID: drop.item, groupID: groupIndex, nextItemID: before)], "\(drop)")
                let now = split.row(drop.item)
                #expect(min(abs(now.minY - edge), abs(now.maxY - edge)) < 0.6 && split.itemsWithWrongFrames.isEmpty, "\(drop): at \(now), wrong \(split.itemsWithWrongFrames)")
            }
        }

        @Test func anEmptyColumnTakesTheItem() {
            let split = SplitWindow(.columns, sidebarItems: 0)
            defer { split.close() }
            let row = split.row(2), seen = split.visibleArea(1), point = CGPoint(x: seen.midX, y: seen.minY + 16)
            split.hold(from: CGPoint(x: row.minX + 20, y: row.midY), at: point)
            #expect(split.state.highlight.map { seen.insetBy(dx: -0.6, dy: -0.6).contains($0) } == true, "\(String(describing: split.state.highlight)), seen \(seen)")
            split.state.drop(at: point) { $0.apply(to: &split.model.groups, items: \.items) }
            #expect(split.model.groups[1].items.map(\.id) == [2])
        }

        /// The app moves the container, at once and in an animation, with an item held and with none.
        @Test(arguments: [Layout.detail, .columns], [false, true]) fileprivate func theRowsStayRightWhenTheContainerMoves(layout: Layout, isHeld: Bool) async throws {
            let split = SplitWindow(layout)
            defer { split.close() }
            if isHeld {
                let row = split.row(2), start = CGPoint(x: row.minX + 90, y: row.midY)
                split.hold(from: start, at: CGPoint(x: start.x, y: start.y + 130))
                #expect(split.state.heldItemID == 2)
            }
            let corner = split.corner
            for (padding, isAnimated) in [(CGSize(width: 40, height: 40), false), (CGSize(width: 0, height: 80), true)] {
                withAnimation(isAnimated ? .linear(duration: 0.2) : nil) { (split.containerPadding.leading, split.containerPadding.top) = (padding.width, padding.height) }
                try await split.waitUntilStill("the container is moved") { abs(split.corner.x - corner.x - padding.width) < 0.6 && abs(split.corner.y - corner.y - padding.height) < 0.6 }
                #expect(split.itemsWithWrongFrames.isEmpty, "animated \(isAnimated): \(split.itemsWithWrongFrames)")
                guard isHeld else { continue }
                // Between the rows, at the one of their edges that is nearest to the pointer.
                let pointer = split.state.pointer.y
                let edge = try #require(split.state.rowRecords.keys.flatMap { [split.row($0).minY, split.row($0).maxY] }.min { abs($0 - pointer) < abs($1 - pointer) })
                #expect(split.state.line.map { abs($0.midY - edge) < 0.6 } == true, "animated \(isAnimated): \(String(describing: split.state.line)), not at \(edge)")
            }
            split.cancelDrag()
        }

        /// SwiftUI tells in no set order, and nothing to a row that comes back to the same place in the window.
        @Test func aPlaceToldInTheWindowFollowsTheContainer() {
            let state = DragState<Int, Int>(), record = DragState<Int, Int>.Record(), emptyGroup = EmptyGroupRecord<Int, Int>()
            func container(x: CGFloat, y: CGFloat) -> DrawnPlace {
                DrawnPlace(frame: CGRect(x: x, y: y, width: 300, height: 400), size: CGSize(width: 300, height: 400))
            }
            let seen = CGRect(x: 40, y: 30, width: 300, height: 400), frame = CGRect(x: 40, y: 110, width: 300, height: 40)
            let told = RowFrame(id: 2, group: 0, frame: frame, viewport: seen)
            state.updateGroupOrder([0, 1])
            // Before the container is told.
            state.placed(told, record, isInWindow: true)
            state.appeared(2, record)
            state.placed(EmptyGroupFrame(group: 1, frame: frame, viewport: seen), emptyGroup, isInWindow: true)
            state.appeared(1, emptyGroup)
            state.containerDrawn(at: container(x: 40, y: 30))
            let inside = CGRect(x: 0, y: 80, width: 300, height: 40)
            #expect(record.row?.frame == inside && record.row?.viewport == CGRect(x: 0, y: 0, width: 300, height: 400))
            #expect(emptyGroup.emptyGroup?.frame == inside && emptyGroup.emptyGroup?.viewport == CGRect(x: 0, y: 0, width: 300, height: 400))
            // Out of view while the container moves.
            state.disappeared(2, record)
            state.disappeared(1, emptyGroup)
            state.containerDrawn(at: container(x: 50, y: 70))
            state.appeared(2, record)
            state.appeared(1, emptyGroup)
            #expect(record.row?.frame == CGRect(x: -10, y: 40, width: 300, height: 40) && emptyGroup.emptyGroup?.frame == record.row?.frame)
            // One that is told where it is in the container stays there.
            state.placed(told, record)
            state.containerDrawn(at: container(x: 0, y: 0))
            #expect(record.row == told)
        }
    }
}
