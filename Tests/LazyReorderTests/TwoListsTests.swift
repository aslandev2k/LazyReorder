import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// Which place the pointer means where two lists stand side by side, from plain values.
struct TwoListsRuleTests {
    private typealias Target = DropTarget<Int, String>
    private let bounds = CGRect(x: 0, y: 0, width: 400, height: 400)
    /// 20 points lie between them, and the right one is lower and narrower.
    private let left = CGRect(x: 0, y: 0, width: 240, height: 400), right = CGRect(x: 260, y: 50, width: 140, height: 300)

    /// Rows of 40, from a height on.
    private func rows(_ ids: [Int], _ group: String, in list: CGRect, from top: CGFloat) -> [RowFrame<Int, String>] {
        ids.enumerated().map { RowFrame(id: $1, group: group, frame: CGRect(x: list.minX, y: top + CGFloat($0) * 40, width: list.width, height: 40), viewport: list) }
    }

    private func target(_ x: CGFloat, _ y: CGFloat, _ rows: [RowFrame<Int, String>], _ emptyGroups: [EmptyGroupFrame<String>] = []) -> Target? {
        Target.find(at: CGPoint(x: x, y: y), in: bounds, rows: rows, emptyGroups: emptyGroups)
    }

    @Test func onlyTheListUnderThePointerHasAPlace() {
        // The left one is scrolled by 30, the right one is not.
        let all = rows([1, 2, 3, 4], "a", in: left, from: -30) + rows([11, 12], "b", in: right, from: 50)
        #expect(target(100, 60, all)?.line == CGRect(x: 0, y: 49, width: 240, height: 2))
        #expect(target(300, 60, all)?.line == CGRect(x: 260, y: 50, width: 140, height: 2))
        #expect(target(300, 85, all)?.line == CGRect(x: 260, y: 89, width: 140, height: 2))
        #expect(target(300, 60, all)?.group == "b" && target(239, 60, all)?.group == "a")
        // Between them, and over the right one's column but above and below the list.
        for (x, y) in [(240.0, 60.0), (250, 60), (259, 60), (300, 49), (300, 351)] { #expect(target(x, y, all) == nil, "\(x), \(y)") }
    }

    private func emptyGroup(_ frame: CGRect, content: CGSize?) -> EmptyGroupFrame<String> { EmptyGroupFrame(group: "b", frame: frame, viewport: right, listContentSize: content) }

    @Test func aListWithNothingElseInItIsPaintedAsFarAsItIsSeen() {
        let frame = CGRect(x: 260, y: 50, width: 140, height: 32), own = CGSize(width: 140, height: 32), others = rows([1], "a", in: left, from: 0)
        let whole = emptyGroup(frame, content: own)
        for y in [51.0, 100, 349] { #expect(target(300, y, others, [whole]) == .emptyGroup("b", highlight: right)) }
        #expect(target(300, 40, others, [whole]) == nil && target(100, 60, others, [whole])?.group == "a")
        // A part of the list lies outside of the container.
        let cut = Target.find(at: CGPoint(x: 300, y: 60), in: CGRect(x: 0, y: 0, width: 350, height: 200), rows: others, emptyGroups: [whole])
        #expect(cut?.highlight == CGRect(x: 260, y: 50, width: 90, height: 150))
        // The app's own view may be narrower than the list.
        #expect(target(300, 100, [], [emptyGroup(CGRect(x: 260, y: 50, width: 60, height: 32), content: own)])?.highlight == right)
    }

    @Test func withAnythingElseInTheListOnlyTheSpaceIsPainted() {
        let frame = CGRect(x: 260, y: 50, width: 140, height: 32), own = CGSize(width: 140, height: 32)
        func area(_ emptyGroup: EmptyGroupFrame<String>, _ rows: [RowFrame<Int, String>] = [], _ more: [EmptyGroupFrame<String>] = []) -> CGRect? {
            target(300, 60, rows, [emptyGroup] + more)?.highlight
        }
        #expect(area(emptyGroup(frame, content: nil)) == frame)
        // Something under it.
        #expect(area(emptyGroup(frame, content: CGSize(width: 140, height: 68))) == frame)
        // A heading over it, also when the size does not know of it yet.
        let below = frame.offsetBy(dx: 0, dy: 36)
        #expect(area(emptyGroup(below, content: CGSize(width: 140, height: 68))) == below && area(emptyGroup(below, content: own)) == below)
        // Higher or wider than the list: it scrolls.
        let high = CGRect(x: 260, y: 50, width: 140, height: 500)
        #expect(area(emptyGroup(high, content: high.size)) == CGRect(x: 260, y: 50, width: 140, height: 300))
        #expect(area(emptyGroup(frame, content: CGSize(width: 900, height: 32))) == frame)
        // Beside it in the same list.
        #expect(area(emptyGroup(frame, content: own), rows([7], "c", in: right, from: 200)) == frame)
        #expect(area(emptyGroup(frame, content: own), [], [EmptyGroupFrame(group: "c", frame: frame.offsetBy(dx: 0, dy: 100), viewport: right)]) == frame)
    }
}

/// The drag without any view. Side by side: a with 1 and 2, b with 11 and 12, c with 21, each 100 wide and 20 apart.
struct TwoListsStateTests {
    private struct PlainItem: Identifiable { let id: Int }

    private final class Lists {
        let state = DragState<Int, String>()
        var moves: [LazyReorderMove<Int, String>] = []
        var asked: [String] = []
        private var records: [RowRecord<Int, String>] = []

        /// - Parameter refusing: the groups that take no item. All but a are asked.
        init(refusing: Set<String> = []) {
            state.containerBounds = CGRect(x: 0, y: 0, width: 340, height: 400)
            state.updateGroupOrder(["a", "b", "c"])
            for (number, (group, ids)) in [("a", [1, 2]), ("b", [11, 12]), ("c", [21])].enumerated() {
                let acceptsDrop: ((PlainItem) -> Bool)? = { [unowned self] in asked.append("\($0.id) in \(group)"); return !refusing.contains(group) }
                state.updateItems(GroupItems(ids.map(PlainItem.init)).withAcceptsDrop(acceptsDrop), for: group)
                let list = CGRect(x: CGFloat(number) * 120, y: 0, width: 100, height: 400)
                for (index, id) in ids.enumerated() {
                    let record = RowRecord<Int, String>()
                    records.append(record)
                    state.appeared(id, record)
                    state.placed(RowFrame(id: id, group: group, frame: CGRect(x: list.minX, y: CGFloat(index) * 40, width: 100, height: 40), viewport: list), record)
                }
            }
        }

        /// From the first item of a.
        func movePointer(toX x: CGFloat, _ y: CGFloat) { state.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: x, y: y), takesPicture: true) }
        func hold() { for _ in 0..<2 { movePointer(toX: 10, 12) } }
        func drop(_ x: CGFloat, _ y: CGFloat) { state.drop(at: CGPoint(x: x, y: y)) { self.moves.append($0) } }
        var isDragCleared: Bool { state.heldItemID == nil && state.line == nil && state.highlight == nil && state.heldPicture == nil && records.allSatisfy { $0.isDimmed != true } }
    }

    @Test func aDropInAnotherListIsToldOnce() {
        let lists = Lists()
        lists.hold()
        for x in stride(from: 10.0, through: 150, by: 5) { lists.movePointer(toX: x, 50) }
        #expect(lists.state.line == CGRect(x: 120, y: 39, width: 100, height: 2) && lists.moves.isEmpty)
        lists.drop(150, 50)
        #expect(lists.moves == [MoveEnd(itemID: 1, groupID: "b", nextItemID: 12)] && lists.isDragCleared)
    }

    @Test func aReleaseBetweenTheListsIsNoMove() {
        let lists = Lists()
        lists.hold()
        lists.movePointer(toX: 150, 50)
        #expect(lists.state.line != nil)
        lists.movePointer(toX: 110, 50)
        #expect(lists.state.line == nil && lists.state.heldItemID == 1)
        lists.drop(110, 50)
        #expect(lists.moves.isEmpty && lists.isDragCleared)
    }

    /// Asked when the item comes to a group, also again when it comes back, and at the release: not at the press, and not on
    /// each movement.
    @Test func aGroupIsAskedWhenTheItemComesToItAndAtTheRelease() {
        let lists = Lists(refusing: ["b"])
        lists.hold()
        for y in stride(from: 10.0, through: 390, by: 10) { lists.movePointer(toX: 10, y) }
        #expect(lists.asked.isEmpty)
        for _ in 0..<3 { for x in stride(from: 10.0, through: 330, by: 5) { lists.movePointer(toX: x, 50) } }
        #expect(lists.asked == ["1 in b", "1 in c", "1 in b", "1 in c", "1 in b", "1 in c"] && lists.moves.isEmpty)
        lists.drop(150, 50)
        #expect(lists.asked.count == 7)
        // The next drag asks again.
        lists.hold()
        lists.movePointer(toX: 150, 50)
        #expect(lists.asked.count == 8 && lists.asked.last == "1 in b")
        lists.drop(-1, -1)
    }

    /// Fast, from the first list to the third with one movement over the refusing one.
    @Test func overARefusingListThereIsNoLineAndTheNextOneHasOne() {
        let lists = Lists(refusing: ["b"])
        lists.hold()
        lists.movePointer(toX: 150, 50)
        #expect(lists.state.line == nil && lists.state.highlight == nil && lists.state.heldItemID == 1)
        lists.movePointer(toX: 270, 10)
        #expect(lists.state.line?.minX == 240)
        lists.movePointer(toX: 150, 50)
        #expect(lists.state.line == nil)
        lists.drop(150, 50)
        #expect(lists.moves.isEmpty && lists.isDragCleared)
        // The release is the first that is told of the refusing list.
        lists.hold()
        lists.drop(150, 50)
        #expect(lists.moves.isEmpty && lists.isDragCleared)
        lists.hold()
        lists.drop(270, 10)
        #expect(lists.moves == [MoveEnd(itemID: 1, groupID: "c", nextItemID: 21)])
    }

    @Test func withinItsOwnGroupAnItemIsNeverRefused() {
        let lists = Lists(refusing: ["a", "b", "c"])
        lists.hold()
        lists.movePointer(toX: 10, 75)
        #expect(lists.state.line != nil)
        lists.drop(10, 75)
        #expect(lists.moves == [MoveEnd(itemID: 1, groupID: "a", nextItemID: nil)] && lists.asked.isEmpty)
    }

    /// Its id is given and its empty group is there, but nothing says what the app thinks of it.
    @Test func aGroupNothingIsKnownOfTakesNothing() {
        let lists = Lists(), record = EmptyGroupRecord<Int, String>(), list = CGRect(x: 240, y: 200, width: 100, height: 200)
        lists.state.updateGroupOrder(["a", "b", "c", "d"])
        lists.state.appeared("d", record)
        lists.state.placed(EmptyGroupFrame(group: "d", frame: CGRect(x: 240, y: 250, width: 100, height: 32), viewport: list), record)
        // Out of the list above it, which is as high as the container.
        lists.hold()
        lists.movePointer(toX: 270, 260)
        #expect(lists.state.heldItemID == 1 && lists.state.highlight == nil && lists.state.line == nil)
        lists.state.updateItems(GroupItems([PlainItem]()), for: "d")
        lists.movePointer(toX: 270, 261)
        #expect(lists.state.highlight == CGRect(x: 240, y: 250, width: 100, height: 32))
        lists.drop(-1, -1)
    }

    /// The app is given the item as its group has it: a binding when the group was given bindings.
    @Test func aGroupOfBindingsIsAskedWithABinding() throws {
        let items = GroupItems.read(from: [Binding.constant(PlainItem(id: 1))]).withAcceptsDrop { (item: Binding<PlainItem>) in item.wrappedValue.id == 1 }
        let ask = try #require(items.acceptsDrop)
        #expect(ask(PlainItem(id: 1)) && !ask(PlainItem(id: 2)))
        // A group given a list of bindings gives the item itself, to `acceptsDrop` and to the app's own preview.
        let given = GroupItems.read(from: [Binding.constant(PlainItem(id: 7))])
        #expect(given.id(0) == 7 && (given.item(0) as? PlainItem)?.id == 7)
        // No item of this group's type.
        #expect(ItemTypeMismatch.count == 0)
        #expect(!ask("other") && !ask("another") && ItemTypeMismatch.count == 1, "the app's maker is told once")
        #expect(GroupItems([PlainItem(id: 1)]).withAcceptsDrop(Optional<(PlainItem) -> Bool>.none).acceptsDrop == nil)
    }

    /// `$items.filter { ... }`: the items as they were, also when the app has changed its data since.
    @Test func aListOfBindingsIsReadOnce() {
        var items = (0..<5).map(PlainItem.init)
        let bound = Binding(get: { items }, set: { items = $0 })
        let group = GroupItems<Int>.read(from: bound.filter { _ in true }), part = GroupItems<Int>.read(from: bound.prefix(3))
        items.removeFirst()
        #expect((0..<5).map(group.id) == [0, 1, 2, 3, 4] && (0..<3).map { (part.item($0) as? PlainItem)?.id } == [0, 1, 2])
        items = []
        #expect(group.count == 5 && group.index(of: 4, near: 0) == 4 && (group.item(4) as? PlainItem)?.id == 4)
        #expect(part.count == 3 && part.index(of: 2, near: 0) == 2 && (part.item(2) as? PlainItem)?.id == 2)
    }
}

/// Lists side by side in one container, in a window that is never put on screen: 240 wide, 20 of nothing, 140 wide, more after that.
final class HiddenWindowLists {
    static let size = CGSize(width: 560, height: 400)

    enum Kind { case plain, heading, footer, padding, margins }

    /// What the app says of a drop.
    @Observable final class DropAnswers {
        @ObservationIgnored var refusing: Set<Int> = []
        @ObservationIgnored var asked: [String] = []
        /// Something under the rows, that comes and goes.
        var hasFooter = false
    }

    struct Board: View {
        let model: ListModel
        let state: DragState<Int, Int>
        let kind: Kind
        let dropAnswers: DropAnswers

        var body: some View {
            HStack(spacing: 20) {
                ForEach(model.groups) { group in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if kind == .heading { Color.white.frame(height: 36) }
                            LazyReorderForEach(group.items, in: group.id, acceptsDrop: { dropAnswers.asked.append("\($0.id) in \(group.id)"); return !dropAnswers.refusing.contains(group.id) }) {
                                TestRow(item: $0, model: model)
                            }
                            if kind == .footer || dropAnswers.hasFooter { Color.white.frame(height: 36) }
                        }
                        .padding(kind == .padding ? 8 : 0)
                    }
                    .contentMargins(.vertical, kind == .margins ? 10 : 0)
                    .scrollIndicators(.never)
                    .frame(width: group.id == 0 ? 240 : 140)
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); $0.apply(to: &model.groups, items: \.items) }, preview: nil, state: state
            ))
            .frame(maxWidth: .infinity, alignment: .leading)
            .tint(Color(red: 0, green: 1, blue: 0))
        }
    }

    let model: ListModel
    let state: DragState<Int, Int>
    let dropAnswers: DropAnswers
    let window: NSWindow
    let view: NSView

    convenience init(_ lists: [[Int]], _ kind: Kind = .plain, direction: LayoutDirection = .leftToRight) {
        let model = ListModel(lists.enumerated().map { list, items in ItemGroup(id: list, items: items.map { Item(id: $0) }) })
        let state = DragState<Int, Int>(), dropAnswers = DropAnswers()
        self.init(model, state, dropAnswers, AnyView(Board(model: model, state: state, kind: kind, dropAnswers: dropAnswers).environment(\.layoutDirection, direction)))
    }

    /// Lists of another form, in the same window.
    init(_ model: ListModel, _ state: DragState<Int, Int>, _ dropAnswers: DropAnswers, _ content: AnyView) {
        self.model = model
        self.state = state
        self.dropAnswers = dropAnswers
        window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        view = host
        window.contentView = host
        // A list without the library tells the state nothing: its scroll views have something in them.
        func isThere() -> Bool { !state.rowRecords.isEmpty || !state.emptyGroups.isEmpty || state.overlay == nil && scrollViews.contains { ($0.documentView?.frame.height ?? 0) > 0 } }
        turnUntil("the rows of the new lists are there", stillTurns: 20, snapshot: currentSnapshot, condition: isThere, turn: layOutAndRun)
    }

    func close() {
        #expect(!window.isVisible)
        window.contentView = nil
    }

    private func layOutAndRun() {
        view.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
    }

    private struct ListsSnapshot: Equatable {
        let drag: DragSnapshot, evaluated: Int, moves: Int, scrollOrigins: [CGPoint]
    }

    private func currentSnapshot() -> ListsSnapshot {
        ListsSnapshot(drag: DragSnapshot(state), evaluated: model.rowEvaluationCount, moves: model.moves.count, scrollOrigins: scrollViews.map(\.contentView.bounds.origin))
    }

    /// Waits until the lists have stood still for so many turns. What a test expects of them, it says after that.
    func waitUntilStill(_ turns: Int = 6) { turnUntil(stillTurns: turns, snapshot: currentSnapshot, turn: layOutAndRun) }

    /// Lets what was put off until later run, when nothing tells of it. What the library puts off, it puts off by 8 ms at
    /// most: this is later, and runs in the order of its time.
    func runDelayedWork() async throws {
        try await Task.sleep(for: .milliseconds(20))
        waitUntilStill(2)
    }

    /// Waits for what the library puts off to later.
    func waitForDelayedWork(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until condition: () -> Bool) async throws {
        try await sleepUntil(what, interval: .milliseconds(5), sourceLocation: sourceLocation, snapshot: currentSnapshot, condition: condition, turn: layOutAndRun)
    }

    /// One turn of the main thread: what is shown then is the next frame.
    func turn() {
        view.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0, false)
        view.layoutSubtreeIfNeeded()
    }

    /// Two movements: with the second one the row is dimmed and the line there.
    func hold(from start: CGPoint, at end: CGPoint) { for _ in 0..<2 { state.drag(from: start, to: end, takesPicture: true) } }
    func drop(_ point: CGPoint) { state.drop(at: point) { self.model.moves.append($0); $0.apply(to: &self.model.groups, items: \.items) } }
    var order: [[Int]] { model.groups.map { $0.items.map(\.id) } }

    /// The scroll views from the left.
    var scrollViews: [NSScrollView] {
        func scrollViews(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews) }
        return scrollViews(in: view).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }

    func scroll(_ list: Int, to y: CGFloat) {
        let scrollView = scrollViews[list]
        scrollView.contentView.scroll(to: CGPoint(x: 0, y: y))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        waitUntilStill(2)
    }

    /// One pixel for a point.
    func renderedImage() -> NSBitmapImageRep {
        let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(Self.size.width), pixelsHigh: Int(Self.size.height), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        picture.size = Self.size
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    enum PixelColor { case red, dimmedRed, green, tinted, other }

    static func pixelColor(of picture: NSBitmapImageRep, _ x: Int, _ y: Int) -> PixelColor {
        guard let color = picture.colorAt(x: x, y: y) else { return .other }
        let (r, g, b, a) = (color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
        if g > 0.7, r < 0.6, b < 0.6 { return a > 0.7 ? .green : a > 0.1 ? .tinted : .other }
        if r > 0.7, g < 0.4, b < 0.4 { return a > 0.8 ? .red : a > 0.3 ? .dimmedRed : .other }
        return .other
    }

    /// The area in which a color is found, whatever lies between.
    static func area(of paint: PixelColor, in picture: NSBitmapImageRep) -> CGRect? {
        var area: CGRect?
        for y in 0..<picture.pixelsHigh { for x in 0..<picture.pixelsWide where Self.pixelColor(of: picture, x, y) == paint {
            let pixel = CGRect(x: x, y: y, width: 1, height: 1)
            area = area?.union(pixel) ?? pixel
        } }
        return area
    }
}

/// Item 5 is the red one. Rows are 40 high, the lists 240 and 140 wide at 0, 260 and 420.
@Suite(.serialized) struct HiddenWindowListsTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// All the way across, the picture is whole, one list at most has a line, and the item's own row stays, dimmed.
    @Test func whileItCrossesThePictureIsWholeAndOneListHasALine() {
        let lists = HiddenWindowLists([[5, 1, 2], [11, 12, 13]])
        defer { lists.close() }
        let before = lists.state.rowRecords.compactMapValues(\.row?.frame)
        lists.model.rowEvaluationCount = 0
        for x in stride(from: 20.0, through: 380, by: 40) {
            lists.hold(from: point(20, 20), at: point(x, 150))
            lists.waitUntilStill(1)
            let picture = lists.renderedImage()
            // Taken 20 from its left and top edge, and as wide as in its own list.
            let place = CGRect(x: x - 20, y: 130, width: 240, height: 40).intersection(CGRect(origin: .zero, size: HiddenWindowLists.size))
            // Its first and last rows of pixels but one: the mark of its state is in the middle ones.
            for y in [131, 168] {
                let reds = (0..<Int(HiddenWindowLists.size.width)).filter { HiddenWindowLists.pixelColor(of: picture, $0, y) == .red }
                #expect(reds == Array(Int(place.minX)..<Int(place.maxX)), "at \(x), row \(y)")
            }
            let line = HiddenWindowLists.area(of: .green, in: picture)
            let wanted: CGRect? = x < 240 ? CGRect(x: 0, y: 119, width: 240, height: 2) : x < 260 ? nil : CGRect(x: 260, y: 119, width: 140, height: 2)
            #expect(line.map { [$0.minX, $0.width] } == wanted.map { [$0.minX, $0.width] } && line?.midY == wanted?.midY, "at \(x): \(String(describing: line))")
            #expect(HiddenWindowLists.pixelColor(of: picture, 200, 20) == .dimmedRed)
        }
        #expect(lists.state.rowRecords.compactMapValues(\.row?.frame) == before && lists.model.moves.isEmpty)
        // Its own row is dimmed around what the app gave, which stays as it was.
        #expect(lists.model.rowEvaluationCount == 0)
        lists.drop(point(-1, -1))
    }

    /// Both lists are right in the first picture after the release, there and back.
    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft]) func theFirstPictureAfterADropAcrossIsRight(direction: LayoutDirection) {
        let lists = HiddenWindowLists([[1, 5, 2], [11, 12]], direction: direction)
        defer { lists.close() }
        // From right to left the first list is the right one, and the lists stand at the right edge.
        let wide = lists.state.rowRecords[1]?.row?.frame ?? .zero, narrow = lists.state.rowRecords[11]?.row?.frame ?? .zero
        #expect(wide.width == 240 && narrow.width == 140 && (wide.minX < narrow.minX) == (direction == .leftToRight))
        let shift = direction == .leftToRight ? 0 : HiddenWindowLists.size.width - 400
        func area(_ frame: CGRect, _ y: CGFloat) -> CGRect { CGRect(x: frame.minX + shift, y: y, width: frame.width, height: 40) }
        for number in 0..<6 {
            let isBack = number % 2 == 1
            let start = isBack ? point(narrow.midX, 50) : point(wide.midX, 50), end = isBack ? point(wide.midX, 50) : point(narrow.midX, 50)
            lists.hold(from: start, at: end)
            lists.waitUntilStill(2)
            #expect(lists.state.heldItemID == 5)
            lists.model.rowEvaluationCount = 0
            lists.drop(end)
            lists.turn()
            #expect(lists.order == (isBack ? [[1, 5, 2], [11, 12]] : [[1, 2], [11, 5, 12]]) && lists.model.moves.count == number + 1)
            let picture = lists.renderedImage(), red = HiddenWindowLists.area(of: .red, in: picture), wanted = area(isBack ? wide : narrow, 40)
            #expect(red == wanted, "drop \(number): \(String(describing: red))")
            #expect(HiddenWindowLists.area(of: .green, in: picture) == nil && HiddenWindowLists.area(of: .dimmedRed, in: picture) == nil)
            // Its new row, with its first state and with the one it sets itself.
            #expect(lists.model.rowEvaluationCount <= 2, "\(lists.model.rowEvaluationCount)")
            // In the same picture the others have closed up, or made room.
            #expect(lists.state.rowRecords[2]?.row?.frame.minY == (isBack ? 80 : 40) && lists.state.rowRecords[12]?.row?.frame.minY == (isBack ? 40 : 80))
            lists.waitUntilStill()
        }
    }

    /// One is scrolled, the other is not, and the drop moves neither.
    @Test func eachListHasItsOwnScrollPlace() {
        let lists = HiddenWindowLists([Array(0..<100), Array(100..<200)])
        defer { lists.close() }
        lists.scroll(1, to: 1_010)
        #expect(lists.scrollViews.map(\.contentView.bounds.minY) == [0, 1_010])
        // Item 125 stands at -10 to 30 in the right one, item 127 at 70 to 110.
        lists.hold(from: point(20, 210), at: point(300, 75))
        #expect(lists.state.heldItemID == 5 && lists.state.line == CGRect(x: 260, y: 69, width: 140, height: 2))
        lists.hold(from: point(20, 210), at: point(100, 75))
        #expect(lists.state.line == CGRect(x: 0, y: 79, width: 240, height: 2))
        lists.drop(point(300, 75))
        lists.waitUntilStill()
        #expect(lists.model.moves == [MoveEnd(itemID: 5, groupID: 1, nextItemID: 127)])
        #expect(lists.scrollViews.map(\.contentView.bounds.minY) == [0, 1_010] && lists.state.rowRecords[5]?.row?.frame == CGRect(x: 260, y: 70, width: 140, height: 40))
    }

    /// 10,010 items in one container: only those near the visible part of either list are built, whatever happens.
    @Test func onlyRowsNearTheVisibleAreasAreBuilt() {
        let lists = HiddenWindowLists([Array(0..<10_000), Array(20_000..<20_010)])
        defer { lists.close() }
        // 400 points, 40 for each row, and 10 on the right.
        #expect((20...26).contains(lists.state.rowRecords.count), "\(lists.state.rowRecords.count)")
        lists.hold(from: point(20, 210), at: point(300, 75))
        for y in stride(from: 0.0, through: 40_000, by: 400) { lists.scroll(0, to: y) }
        lists.waitUntilStill()
        #expect(lists.state.heldItemID == 5 && (20...26).contains(lists.state.rowRecords.count), "\(lists.state.rowRecords.count)")
        lists.drop(point(300, 75))
        lists.waitUntilStill()
        #expect(lists.model.groups[1].items[2].id == 5 && (20...27).contains(lists.state.rowRecords.count), "\(lists.state.rowRecords.count)")
    }

    // MARK: An empty list

    /// Nothing in it but the empty group: all of it changes, its margins too. With anything else, padding too, only the
    /// empty group does.
    @Test(arguments: [
        (.plain, CGRect(x: 260, y: 0, width: 140, height: 400)), (.margins, CGRect(x: 260, y: 0, width: 140, height: 400)),
        (.heading, CGRect(x: 260, y: 36, width: 140, height: 32)), (.footer, CGRect(x: 260, y: 0, width: 140, height: 32)),
        (.padding, CGRect(x: 268, y: 8, width: 124, height: 32)),
    ] as [(HiddenWindowLists.Kind, CGRect)]) func anEmptyListChangesItsBackgroundAndTakesTheItem(kind: HiddenWindowLists.Kind, area: CGRect) {
        let lists = HiddenWindowLists([[5, 1], []], kind)
        defer { lists.close() }
        #expect(HiddenWindowLists.area(of: .tinted, in: lists.renderedImage()) == nil)
        // The picture is 240 wide and held near its left edge, low in the list: the area is seen above it.
        lists.hold(from: point(20, 60), at: point(330, 300))
        lists.waitUntilStill(2)
        #expect(lists.state.heldItemID != nil)
        #expect(lists.state.highlight == area && lists.state.line == nil)
        let picture = lists.renderedImage(), seen = HiddenWindowLists.area(of: .tinted, in: picture)
        #expect(seen == area, "\(String(describing: seen))")
        #expect(HiddenWindowLists.area(of: .green, in: picture) == nil)
        lists.drop(point(330, 300))
        lists.turn()
        #expect(lists.model.moves.map(\.destination.groupID) == [1] && lists.model.groups[1].items.count == 1 && lists.state.highlight == nil)
        #expect(HiddenWindowLists.area(of: .tinted, in: lists.renderedImage()) == nil)
    }

    /// The last item leaves its list, which takes it back at once.
    @Test func aListThatBecomesEmptyTakesTheItemBack() {
        let lists = HiddenWindowLists([[5], [11]])
        defer { lists.close() }
        lists.hold(from: point(20, 20), at: point(300, 10))
        lists.drop(point(300, 10))
        lists.waitUntilStill()
        #expect(lists.order == [[], [5, 11]])
        lists.hold(from: point(300, 20), at: point(100, 350))
        #expect(lists.state.heldItemID == 5 && lists.state.highlight == CGRect(x: 0, y: 0, width: 240, height: 400))
        lists.drop(point(100, 350))
        #expect(lists.order == [[5], [11]])
    }

    // MARK: A list that refuses

    @Test(arguments: [[11, 12], []]) func aRefusingListShowsNothingAndTakesNothing(items: [Int]) {
        let lists = HiddenWindowLists([[5, 1], items, [21]])
        defer { lists.close() }
        lists.dropAnswers.refusing = [1]
        for y in stride(from: 20.0, through: 380, by: 20) { lists.hold(from: point(20, 20), at: point(300, y)) }
        lists.waitUntilStill(2)
        #expect(lists.state.heldItemID == 5 && lists.state.line == nil && lists.state.highlight == nil && lists.dropAnswers.asked == ["5 in 1"])
        let picture = lists.renderedImage()
        #expect(HiddenWindowLists.area(of: .green, in: picture) == nil && HiddenWindowLists.area(of: .tinted, in: picture) == nil)
        lists.hold(from: point(20, 20), at: point(450, 10))
        #expect(lists.state.line?.minX == 420)
        lists.drop(point(300, 200))
        #expect(lists.model.moves.isEmpty && lists.dropAnswers.asked == ["5 in 1", "5 in 2", "5 in 1"] && lists.order == [[5, 1], items, [21]])
    }

    /// Taken away and put back, an empty list is shown with nothing evaluated: it still refuses.
    @Test func aRefusingEmptyListThatComesBackStillRefuses() {
        let lists = HiddenWindowLists([[5, 1], []])
        defer { lists.close() }
        lists.dropAnswers.refusing = [1]
        let list = lists.model.groups[1]
        lists.model.groups.remove(at: 1)
        lists.waitUntilStill()
        lists.model.groups.append(list)
        lists.waitUntilStill()
        lists.hold(from: point(20, 20), at: point(300, 100))
        #expect(lists.state.heldItemID == 5 && lists.state.highlight == nil && lists.dropAnswers.asked == ["5 in 1"])
        lists.drop(point(300, 100))
        #expect(lists.model.moves.isEmpty)
    }

    /// The same for a group of one list: a lazy stack keeps its view, and shows it again with nothing evaluated.
    /// One that takes items still does: a group nothing is known of would not.
    @Test(arguments: [0.0, 2_000], [true, false]) func aRefusingEmptyGroupThatComesBackStillRefuses(scrolled: CGFloat, refuses: Bool) {
        struct List: View {
            let model: ListModel
            let state: DragState<Int, Int>
            let refuses: Bool
            var body: some View {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.groups) { group in
                            LazyReorderForEach(group.items, in: group.id, acceptsDrop: { _ in group.id != 1 || !refuses }) { TestRow(item: $0, model: model) }
                        }
                    }
                }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            }
        }
        // 5 at 0 to 40, the empty group at 40 to 72.
        let model = ListModel([ItemGroup(id: 0, items: [Item(id: 5)]), ItemGroup(id: 1, items: []), ItemGroup(id: 2, items: (100..<200).map { Item(id: $0) })])
        let state = DragState<Int, Int>(), host = NSHostingView(rootView: List(model: model, state: state, refuses: refuses))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil }
        host.sizingOptions = []
        window.contentView = host
        func waitUntilStill(_ turns: Int = 6) {
            turnUntil(stillTurns: turns, snapshot: { DragSnapshot(state) }) {
                host.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0.003, false)
            }
        }
        func scroll(_ y: CGFloat) {
            func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
            guard let scrollView = firstScrollView(in: host) else { return }
            scrollView.contentView.scroll(to: CGPoint(x: 0, y: y))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            waitUntilStill()
        }
        waitUntilStill(20)
        scroll(scrolled)
        let group = model.groups.remove(at: 1)
        waitUntilStill()
        #expect(state.groupRecords[1] == nil)
        model.groups.insert(group, at: 1)
        waitUntilStill()
        scroll(0)
        #expect(state.emptyGroups[1]?.emptyGroup?.frame.minY == 40)
        for _ in 0..<2 { state.drag(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 20, y: 55), takesPicture: true) }
        #expect(state.heldItemID == 5 && (state.highlight == nil) == refuses && state.line == nil)
        state.cancel()
    }

    /// The group the item comes from was given `$items.filter { ... }`: a list of bindings, not one binding.
    @Test func anItemOfAListOfBindingsIsAskedAboutAndHasItsPicture() {
        struct Lists: View {
            let model: ListModel
            let state: DragState<Int, Int>
            let dropAnswers: HiddenWindowLists.DropAnswers

            var body: some View {
                @Bindable var model = model
                HStack(spacing: 20) {
                    ScrollView {
                        LazyVStack(spacing: 0) { LazyReorderForEach($model.groups[0].items.filter { $0.wrappedValue.id != 1 }, in: 0) { TestRow(item: $0.wrappedValue, model: model) } }
                    }
                    .frame(width: 240)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            LazyReorderForEach(model.groups[1].items, in: 1, acceptsDrop: { dropAnswers.asked.append("\($0.id) in 1"); return $0.id == 5 }) { TestRow(item: $0, model: model) }
                        }
                    }
                }
                .modifier(ReorderContainer<Item, Int, Color>(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: { _ in Color(red: 1, green: 0, blue: 0) }, state: state))
            }
        }
        let model = ListModel([ItemGroup(id: 0, items: [Item(id: 6), Item(id: 1), Item(id: 5)]), ItemGroup(id: 1, items: [Item(id: 11)])])
        let state = DragState<Int, Int>(), dropAnswers = HiddenWindowLists.DropAnswers()
        let shown = HiddenWindowLists(model, state, dropAnswers, AnyView(Lists(model: model, state: state, dropAnswers: dropAnswers)))
        defer { shown.close() }
        for (y, item, isTaken) in [(20.0, 6, false), (60, 5, true)] {
            for _ in 0..<2 { state.drag(from: point(20, y), to: point(300, 200), takesPicture: false) }
            shown.waitUntilStill(2)
            #expect(state.heldItemID == item && (state.heldPicture?.item as? Item)?.id == item)
            #expect((state.line != nil) == isTaken && dropAnswers.asked.last == "\(item) in 1")
            // Item 6 is white, so only the app's picture is red there.
            #expect(HiddenWindowLists.pixelColor(of: shown.renderedImage(), 400, 210) == .red)
            state.cancel()
            state.dragEnded(pressNumber: state.pressNumber)
        }
        #expect(dropAnswers.asked.count == 2)
    }

    /// The app deletes items of a list of bindings, and the mouse is told of before the view is updated.
    /// - Parameter gone: the held item and all after it, or one before it.
    @Test(arguments: [[5, 6], [1]], [true, false]) func itemsOfAListOfBindingsAreDeletedWhileOneIsHeld(gone: [Int], isUpdated: Bool) async throws {
        struct Lists: View {
            let model: ListModel
            let state: DragState<Int, Int>

            var body: some View {
                @Bindable var model = model
                HStack(spacing: 20) {
                    ScrollView {
                        LazyVStack(spacing: 0) { LazyReorderForEach($model.groups[0].items.filter { _ in true }, in: 0) { TestRow(item: $0.wrappedValue, model: model) } }
                    }
                    .frame(width: 240)
                    ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach(model.groups[1].items, in: 1, acceptsDrop: { $0.id == 5 }) { TestRow(item: $0, model: model) } } }
                }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            }
        }
        // 5 at 80 to 120.
        let model = ListModel([ItemGroup(id: 0, items: [1, 2, 5, 6].map { Item(id: $0) }), ItemGroup(id: 1, items: [Item(id: 11)])]), state = DragState<Int, Int>()
        let shown = HiddenWindowLists(model, state, .init(), AnyView(Lists(model: model, state: state)))
        defer { shown.close() }
        shown.hold(from: point(20, 100), at: point(100, 100))
        #expect(state.heldItemID == 5)
        model.groups[0].items.removeAll { gone.contains($0.id) }
        let left = model.groups[0].items.map(\.id), isHeldGone = gone.contains(5)
        // The first time that the other group is asked: the held item is looked for.
        shown.hold(from: point(20, 100), at: point(300, 10))
        #expect(state.heldItemID == 5 && state.line?.minX == 260)
        if isUpdated {
            try await shown.waitForDelayedWork("what is left has its rows, and the item is let go only if it is gone") { (state.heldItemID == nil) == isHeldGone && state.rowRecords.count == left.count + 1 }
            #expect(state.heldItemID == (isHeldGone ? nil : 5) && (state.line == nil) == isHeldGone)
        }
        shown.drop(point(300, 10))
        // Before the update nobody knows that it is gone, as with a plain array: the app is told, and changes nothing.
        let isTold = !isHeldGone || !isUpdated
        #expect(model.moves == (isTold ? [MoveEnd(itemID: 5, groupID: 1, nextItemID: 11)] : []))
        #expect(shown.order == (isHeldGone ? [left, [11]] : [[2, 6], [5, 11]]))
        shown.waitUntilStill()
        #expect(state.heldItemID == nil && state.line == nil && state.heldPicture == nil)
    }

    /// Its id leaves the ids of the container and comes back. Its empty group, or its row, stays on screen all the time,
    /// with nothing evaluated.
    @Test(arguments: [[], [7]]) func aRefusingGroupWhoseIDComesBackStillRefuses(items: [Int]) {
        struct Lists: View {
            let containerGroupIDs: ContainerGroupIDs
            let content: AnyView
            let state: DragState<Int, Int>
            var body: some View {
                content.modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: containerGroupIDs.ids, showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            }
        }
        for refuses in [true, false] {
            let model = ListModel([ItemGroup(id: 0, items: [Item(id: 5)]), ItemGroup(id: 1, items: items.map { Item(id: $0) })]), state = DragState<Int, Int>(), containerGroupIDs = ContainerGroupIDs()
            // 5 at 0 to 40, the other group from 40 on.
            let list = ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.groups) { group in LazyReorderForEach(group.items, in: group.id, acceptsDrop: { _ in !refuses }) { TestRow(item: $0, model: model) } }
                }
            }
            let shown = HiddenWindowLists(model, state, .init(), AnyView(Lists(containerGroupIDs: containerGroupIDs, content: AnyView(list), state: state)))
            defer { shown.close() }
            containerGroupIDs.ids = [0]
            shown.waitUntilStill()
            #expect(state.groupRecords[1] == nil && (state.emptyGroups[1] != nil || state.rowRecords[7] != nil))
            containerGroupIDs.ids = [0, 1]
            shown.waitUntilStill()
            shown.hold(from: point(20, 20), at: point(20, 55))
            #expect(state.heldItemID == 5 && (state.highlight == nil && state.line == nil) == refuses)
            state.cancel()
        }
    }

    @Observable final class ContainerGroupIDs { var ids = [0, 1] }

    // MARK: Under a pointer that stands still

    /// The app deletes the last item. The pointer does not move after it.
    @Test(arguments: [HiddenWindowLists.Kind.plain, .margins]) func aListEmptiedUnderThePointerIsPaintedWhole(kind: HiddenWindowLists.Kind) async throws {
        let lists = HiddenWindowLists([[5, 1], [11, 12]], kind)
        defer { lists.close() }
        lists.hold(from: point(20, 30), at: point(300, 200))
        // The drag looks for the place once more a little after the press. That must be over, or it would hide what is missing.
        try await lists.runDelayedWork()
        #expect(lists.state.line != nil && lists.state.highlight == nil)
        lists.model.groups[1].items.removeLast()
        lists.waitUntilStill()
        #expect(lists.state.line != nil)
        lists.model.groups[1].items.removeAll()
        lists.waitUntilStill()
        // Its margins too.
        let whole = CGRect(x: 260, y: 0, width: 140, height: 400)
        try await lists.waitForDelayedWork("all of the emptied list is painted") { lists.state.highlight == whole }
        #expect(lists.state.line == nil && lists.state.highlight == whole)
        // And back.
        lists.model.groups[1].items = [Item(id: 11)]
        lists.waitUntilStill()
        try await lists.waitForDelayedWork("the line is back in the list with a row again") { lists.state.line != nil }
        #expect(lists.state.highlight == nil && lists.state.line?.minX == 260)
        lists.drop(point(-1, -1))
    }

    /// Something comes under the empty group, which itself stays where it is, and goes again.
    @Test func whatComesIntoAnEmptyListUnderThePointerIsSeen() async throws {
        let lists = HiddenWindowLists([[5, 1], []])
        defer { lists.close() }
        lists.hold(from: point(20, 20), at: point(300, 200))
        try await lists.runDelayedWork()
        let emptyGroupFrame = CGRect(x: 260, y: 0, width: 140, height: 32), whole = CGRect(x: 260, y: 0, width: 140, height: 400)
        #expect(lists.state.highlight == whole)
        for (hasFooter, area) in [(true, emptyGroupFrame), (false, whole)] {
            lists.dropAnswers.hasFooter = hasFooter
            lists.waitUntilStill()
            try await lists.waitForDelayedWork("the empty group is painted as \(area)") { lists.state.highlight == area }
            #expect(lists.state.highlight == area)
        }
        lists.drop(point(-1, -1))
    }

    // MARK: A list that goes away

    @Test func theItemIsLetGoWhenTheListItCameFromIsTakenAway() async throws {
        let lists = HiddenWindowLists([[5, 1], [11, 12]])
        defer { lists.close() }
        lists.hold(from: point(20, 20), at: point(300, 75))
        #expect(lists.state.line != nil)
        lists.model.groups.removeFirst()
        try await lists.waitForDelayedWork("the item of the list that is gone is let go") { lists.state.heldItemID == nil }
        #expect(lists.state.heldItemID == nil && lists.state.line == nil && lists.state.heldPicture == nil)
        let picture = lists.renderedImage()
        #expect(HiddenWindowLists.area(of: .red, in: picture) == nil && HiddenWindowLists.area(of: .dimmedRed, in: picture) == nil && HiddenWindowLists.area(of: .green, in: picture) == nil)
        lists.drop(point(20, 20))
        #expect(lists.model.moves.isEmpty && lists.order == [[11, 12]])
    }

    /// The next list comes to its place: what was known of the one that is gone must not be in its way.
    @Test func theNextListTakesTheDropWhenTheOneUnderThePointerIsTakenAway() async throws {
        let lists = HiddenWindowLists([[5, 1], [11, 12, 13], [21, 22, 23]])
        defer { lists.close() }
        lists.hold(from: point(20, 20), at: point(300, 75))
        #expect(lists.state.line?.minX == 260)
        lists.model.groups.remove(at: 1)
        try await lists.waitForDelayedWork("the next list is in the place of the one that is gone, and none of its rows are left") {
            lists.state.rowRecords[21]?.row?.frame.minX == 260 && Set(lists.state.rowRecords.keys) == [5, 1, 21, 22, 23]
        }
        #expect(Set(lists.state.rowRecords.keys) == [5, 1, 21, 22, 23], "\(lists.state.rowRecords.keys)")
        // Every place of the list that is there now.
        for (y, line) in [(10.0, 0.0), (35, 40), (75, 80), (115, 120)] {
            lists.hold(from: point(20, 20), at: point(300, y))
            #expect(lists.state.line.map { abs($0.midY - line) <= 1 } == true, "at \(y): \(String(describing: lists.state.line))")
        }
        lists.drop(point(300, 75))
        #expect(lists.model.moves == [MoveEnd(itemID: 5, groupID: 2, nextItemID: 23)])
    }
}

extension HiddenWindowListTests {
    /// The whole way from the mouse, in a window that lies beside every screen.
    @Suite(.serialized) struct DragBetweenListsWithMouseTests {
        /// The press is in one list and the release in another. Both are scroll views of their own.
        @Test func aDragGoesFromOneListToTheOther() async throws {
            let model = ListModel([ItemGroup(id: 0, items: (0..<50).map { Item(id: $0) }), ItemGroup(id: 1, items: [])]), state = DragState<Int, Int>()
            let host = NSHostingView(rootView: HiddenWindowLists.Board(model: model, state: state, kind: .plain, dropAnswers: .init()))
            let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 560, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            // An event tells of no end of its work, and after some nothing is to happen: these turns are its time.
            func waitUntilStill() async throws { try await sleepUntil(stillTurns: 5, snapshot: { DragSnapshot(state) }, turn: host.layoutSubtreeIfNeeded) }
            func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: x, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                try await waitUntilStill()
            }
            try await waitUntilStill()
            // Item 5 into the empty list, then item 6, which stands in its place now, before it.
            for (count, end) in [(1, 300.0), (2, 10)] {
                try await mouse(.leftMouseDown, 40, 220)
                for x in [60.0, 150, 250, 330, 330] { try await mouse(.leftMouseDragged, x, end) }
                #expect(state.heldItemID == (count == 1 ? 5 : 6) && state.highlight == (count == 1 ? CGRect(x: 260, y: 0, width: 140, height: 400) : nil) && (state.line != nil) == (count == 2))
                #expect(model.moves.count == count - 1)
                try await mouse(.leftMouseUp, 330, end)
                #expect(state.heldItemID == nil && state.highlight == nil && state.line == nil && model.moves.count == count)
            }
            #expect(model.groups[1].items.map(\.id) == [6, 5] && model.groups[0].items.count == 48)
        }
    }
}
