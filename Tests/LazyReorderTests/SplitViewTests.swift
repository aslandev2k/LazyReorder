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
    var parts: [Int] { self == .columns ? [0, 1] : [0] }
}

/// The room the app has around the container.
@Observable private final class Room {
    var size: CGSize

    init(_ size: CGSize) { self.size = size }
}

private struct Split: View {
    let layout: Layout, model: Model, state: DragState<Int, Int>, room: Room

    var body: some View {
        NavigationSplitView {
            if layout == .columns { list(1) } else { Text("side") }
        } detail: {
            list(0).toolbar { Button("One") {} }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(
            groups: model.parts.map(\.id), pulse: false, move: { model.moves.append($0); $0.apply(to: &model.parts, items: \.items) }, picture: nil, state: state
        ))
        .padding(.leading, room.size.width)
        .padding(.top, room.size.height)
    }

    private func list(_ part: Int) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                LazyReorderForEach(model.parts[part].items, in: part) { item in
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
    let model: Model, state = DragState<Int, Int>(), room: Room
    private let window: NSWindow, host: NSHostingView<Split>

    init(_ layout: Layout, sidebarItems: Int = 200) {
        model = Model([Part(id: 0, items: (0..<200).map { Item(id: $0) }), Part(id: 1, items: (1_000..<1_000 + sidebarItems).map { Item(id: $0) })])
        room = Room(layout == .padded ? CGSize(width: 40, height: 30) : .zero)
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 900, height: 400), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        host = NSHostingView(rootView: Split(layout: layout, model: model, state: state, room: room))
        host.sizingOptions = []
        host.sceneBridgingOptions = [.all]
        window.contentView = host
        wait("the lists are there") { scrollers.count == layout.parts.count && state.stage != nil && !state.links.isEmpty }
    }

    func close() {
        #expect(!window.isVisible)
        window.contentView = nil
    }

    private struct Now: Equatable {
        let drag: Seen, places: [CGPoint], corner: CGPoint?
    }

    private func now() -> Now { Now(drag: Seen(state), places: scrollers.map(\.contentView.bounds.origin), corner: state.stage.map { _ in corner }) }

    private func turn() {
        host.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
    }

    /// Waits until something is so, and the lists have stood still after it.
    func wait(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until isSo: () -> Bool = { true }) {
        turnUntil(what, still: 20, sourceLocation: sourceLocation, seen: now, isSo: isSo, turn: turn)
    }

    /// The same for what is animated.
    func stands(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until isSo: () -> Bool) async throws {
        try await sleepUntil(what, still: 5, sourceLocation: sourceLocation, seen: now, isSo: isSo, turn: host.layoutSubtreeIfNeeded)
    }

    /// The upper left corner of the container in the window.
    var corner: CGPoint { host.convert(state.stage!.bounds, from: state.stage).origin }

    /// From the left, by where each is seen: the one of the detail goes on under the sidebar.
    private var scrollers: [NSScrollView] {
        func find(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(find) }
        func left(_ list: NSScrollView) -> CGFloat { list.convert(list.bounds, to: nil).minX + list.contentInsets.left }
        return find(host).sorted { left($0) < left($1) }
    }

    func list(_ part: Int) -> NSScrollView { part == 0 ? scrollers.last! : scrollers.first! }

    func place(of id: Int) -> (part: Int, index: Int) {
        model.parts.indices.lazy.compactMap { part in self.model.parts[part].items.firstIndex { $0.id == id }.map { (part, $0) } }.first!
    }

    /// Where the list of a part is seen.
    func seen(_ part: Int) -> CGRect {
        let list = list(part), all = state.stage!.convert(list.contentView.bounds, from: list.contentView), inset = list.contentInsets
        return CGRect(x: all.minX + inset.left, y: all.minY + inset.top, width: all.width - inset.left - inset.right, height: all.height - inset.top - inset.bottom)
    }

    /// Where the row of an item is: rows of 40 from the start of what its list holds.
    func row(_ id: Int) -> CGRect {
        let (part, index) = place(of: id), seen = seen(part)
        let top = state.stage!.convert(CGPoint(x: 0, y: CGFloat(index) * 40), from: list(part).documentView).y
        return CGRect(x: seen.minX, y: top, width: seen.width, height: 40)
    }

    /// The items whose rows are seen whole.
    var shown: [Int] { state.links.keys.filter { seen(place(of: $0).part).insetBy(dx: -0.6, dy: -0.6).contains(row($0)) }.sorted() }

    /// The items whose rows say that they are somewhere else, or seen somewhere else.
    var wrong: [Int] {
        state.links.keys.filter { !isSame(state.links[$0]?.row?.frame, row($0)) || !isSame(state.links[$0]?.row?.visible, seen(place(of: $0).part)) }.sorted()
    }

    /// Two movements to the same point: with the second one the row is dimmed and the line there.
    func hold(_ from: CGPoint, _ to: CGPoint) {
        for _ in 0..<2 { state.drag(from: from, to: to, takesPicture: true) }
    }

    func release() {
        state.cancel()
        state.ended(press: state.press)
    }

    /// The steps of a list that scrolls by itself: no display calls for them here.
    func scroll(frames: Int) {
        for _ in 0..<frames where state.stage?.edges.isRunning == true {
            state.stage?.edges.step(seconds: 1 / 120)
            turn()
        }
    }
}

private func isSame(_ one: CGRect?, _ other: CGRect) -> Bool {
    one.map { abs($0.minX - other.minX) < 0.6 && abs($0.minY - other.minY) < 0.6 && abs($0.maxX - other.maxX) < 0.6 && abs($0.maxY - other.maxY) < 0.6 } ?? false
}

extension ShownListTests {
    /// One container around a `NavigationSplitView`. In a column SwiftUI does not find the coordinates of the container and
    /// tells a row its place in the window (macOS 27.3): should that change, the rows here say so.
    @Suite struct SplitViewTests {
        @Test(arguments: Layout.allCases) fileprivate func theRowsSayWhereTheyAre(layout: Layout) {
            let split = SplitWindow(layout)
            defer { split.close() }
            for part in layout.parts { #expect(split.shown.filter { split.place(of: $0).part == part }.count >= 7) }
            #expect(split.wrong.isEmpty, "\(split.wrong)")
        }

        @Test(arguments: Layout.allCases) fileprivate func theItemUnderThePressIsTaken(layout: Layout) {
            let split = SplitWindow(layout)
            defer { split.close() }
            let shown = split.shown
            #expect(shown.count >= 7 * layout.parts.count)
            var wrong: [String] = []
            for id in shown {
                let row = split.row(id), point = CGPoint(x: row.minX + 20, y: row.midY)
                split.hold(point, CGPoint(x: point.x, y: point.y + 1))
                let picture = split.state.stage?.heldLayer?.frame
                if split.state.held != id || picture.map({ abs($0.minY - row.minY - 1) <= 1 }) != true {
                    wrong.append("\(id): holds \(String(describing: split.state.held)), its picture at \(String(describing: picture))")
                }
                split.release()
            }
            #expect(wrong.isEmpty, "\(wrong)")
        }

        @Test(arguments: Layout.allCases) fileprivate func theListScrollsAtBothEdges(layout: Layout) throws {
            let split = SplitWindow(layout)
            defer { split.close() }
            for part in layout.parts {
                let id = try #require(split.shown.filter { split.place(of: $0).part == part }.dropFirst(2).first)
                let row = split.row(id), from = CGPoint(x: row.minX + 20, y: row.midY), seen = split.seen(part)
                let list = split.list(part), start = list.contentView.bounds.minY
                split.hold(from, CGPoint(x: from.x, y: seen.maxY - 3))
                split.scroll(frames: 90)
                #expect(list.contentView.bounds.minY - start > 100, "down in part \(part)")
                split.hold(from, CGPoint(x: from.x, y: seen.minY + 3))
                split.scroll(frames: 1_000)
                #expect(abs(list.contentView.bounds.minY - start) < 0.6, "up in part \(part)")
                split.release()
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
                let (part, index) = split.place(of: drop.beside)
                let before = drop.isAfter ? split.model.parts[part].items[index + 1].id : drop.beside
                split.hold(CGPoint(x: from.minX + 20, y: from.midY), point)
                let line = split.state.line
                split.model.moves = []
                split.state.drop(at: point) { split.model.moves.append($0); $0.apply(to: &split.model.parts, items: \.items) }
                split.state.ended(press: split.state.press)
                split.wait("the rows stand in their new order") { split.state.links[drop.item]?.row != nil }
                #expect(line.map { abs($0.midY - edge) < 0.6 && abs($0.minX - other.minX) < 0.6 } == true, "\(drop): \(String(describing: line)), not at \(edge)")
                #expect(split.model.moves == [LazyReorderMove(item: drop.item, group: part, before: before)], "\(drop)")
                let now = split.row(drop.item)
                #expect(min(abs(now.minY - edge), abs(now.maxY - edge)) < 0.6 && split.wrong.isEmpty, "\(drop): at \(now), wrong \(split.wrong)")
            }
        }

        @Test func anEmptyColumnTakesTheItem() {
            let split = SplitWindow(.columns, sidebarItems: 0)
            defer { split.close() }
            let row = split.row(2), seen = split.seen(1), point = CGPoint(x: seen.midX, y: seen.minY + 16)
            split.hold(CGPoint(x: row.minX + 20, y: row.midY), point)
            #expect(split.state.area.map { seen.insetBy(dx: -0.6, dy: -0.6).contains($0) } == true, "\(String(describing: split.state.area)), seen \(seen)")
            split.state.drop(at: point) { $0.apply(to: &split.model.parts, items: \.items) }
            #expect(split.model.parts[1].items.map(\.id) == [2])
        }

        /// The app moves the container, at once and in an animation, with an item held and with none.
        @Test(arguments: [Layout.detail, .columns], [false, true]) fileprivate func theRowsStayRightWhenTheContainerMoves(layout: Layout, isHeld: Bool) async throws {
            let split = SplitWindow(layout)
            defer { split.close() }
            if isHeld {
                let row = split.row(2), start = CGPoint(x: row.minX + 90, y: row.midY)
                split.hold(start, CGPoint(x: start.x, y: start.y + 130))
                #expect(split.state.held == 2)
            }
            let corner = split.corner
            for (size, isAnimated) in [(CGSize(width: 40, height: 40), false), (CGSize(width: 0, height: 80), true)] {
                withAnimation(isAnimated ? .linear(duration: 0.2) : nil) { split.room.size = size }
                try await split.stands("the container is moved") { abs(split.corner.x - corner.x - size.width) < 0.6 && abs(split.corner.y - corner.y - size.height) < 0.6 }
                #expect(split.wrong.isEmpty, "animated \(isAnimated): \(split.wrong)")
                guard isHeld else { continue }
                // Between the rows, at the one of their edges that is nearest to the pointer.
                let pointer = split.state.pointer.y
                let edge = try #require(split.state.links.keys.flatMap { [split.row($0).minY, split.row($0).maxY] }.min { abs($0 - pointer) < abs($1 - pointer) })
                #expect(split.state.line.map { abs($0.midY - edge) < 0.6 } == true, "animated \(isAnimated): \(String(describing: split.state.line)), not at \(edge)")
            }
            split.release()
        }

        /// SwiftUI tells in no set order, and nothing to a row that comes back to the same place in the window.
        @Test func aPlaceToldInTheWindowFollowsTheContainer() {
            let state = DragState<Int, Int>(), link = DragState<Int, Int>.Link(), space = SpaceLink<Int, Int>()
            func container(x: CGFloat, y: CGFloat) -> DrawnPlace {
                DrawnPlace(frame: CGRect(x: x, y: y, width: 300, height: 400), size: CGSize(width: 300, height: 400))
            }
            let seen = CGRect(x: 40, y: 30, width: 300, height: 400), frame = CGRect(x: 40, y: 110, width: 300, height: 40)
            let told = RowFrame(id: 2, group: 0, frame: frame, visible: seen)
            state.note(order: [0, 1])
            // Before the container is told.
            state.placed(told, link, isInWindow: true)
            state.appeared(2, link)
            state.placed(SpaceFrame(group: 1, frame: frame, visible: seen), space, isInWindow: true)
            state.appeared(1, space)
            state.containerDrawn(at: container(x: 40, y: 30))
            let inside = CGRect(x: 0, y: 80, width: 300, height: 40)
            #expect(link.row?.frame == inside && link.row?.visible == CGRect(x: 0, y: 0, width: 300, height: 400))
            #expect(space.space?.frame == inside && space.space?.visible == CGRect(x: 0, y: 0, width: 300, height: 400))
            // Out of view while the container moves.
            state.disappeared(2, link)
            state.disappeared(1, space)
            state.containerDrawn(at: container(x: 50, y: 70))
            state.appeared(2, link)
            state.appeared(1, space)
            #expect(link.row?.frame == CGRect(x: -10, y: 40, width: 300, height: 40) && space.space?.frame == link.row?.frame)
            // One that is told where it is in the container stays there.
            state.placed(told, link)
            state.containerDrawn(at: container(x: 0, y: 0))
            #expect(link.row == told)
        }
    }
}
