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
        ids.enumerated().map { RowFrame(id: $1, group: group, frame: CGRect(x: list.minX, y: top + CGFloat($0) * 40, width: list.width, height: 40), visible: list) }
    }

    private func target(_ x: CGFloat, _ y: CGFloat, _ rows: [RowFrame<Int, String>], _ spaces: [SpaceFrame<String>] = []) -> Target? {
        Target.find(at: CGPoint(x: x, y: y), in: bounds, rows: rows, spaces: spaces)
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

    private func space(_ frame: CGRect, content: CGSize?) -> SpaceFrame<String> { SpaceFrame(group: "b", frame: frame, visible: right, content: content) }

    @Test func aListWithNothingElseInItIsPaintedAsFarAsItIsSeen() {
        let frame = CGRect(x: 260, y: 50, width: 140, height: 32), own = CGSize(width: 140, height: 32), others = rows([1], "a", in: left, from: 0)
        let whole = space(frame, content: own)
        for y in [51.0, 100, 349] { #expect(target(300, y, others, [whole]) == .emptyGroup("b", area: right)) }
        #expect(target(300, 40, others, [whole]) == nil && target(100, 60, others, [whole])?.group == "a")
        // A part of the list lies outside of the container.
        let cut = Target.find(at: CGPoint(x: 300, y: 60), in: CGRect(x: 0, y: 0, width: 350, height: 200), rows: others, spaces: [whole])
        #expect(cut?.area == CGRect(x: 260, y: 50, width: 90, height: 150))
        // The app's own view may be narrower than the list.
        #expect(target(300, 100, [], [space(CGRect(x: 260, y: 50, width: 60, height: 32), content: own)])?.area == right)
    }

    @Test func withAnythingElseInTheListOnlyTheSpaceIsPainted() {
        let frame = CGRect(x: 260, y: 50, width: 140, height: 32), own = CGSize(width: 140, height: 32)
        func area(_ space: SpaceFrame<String>, _ rows: [RowFrame<Int, String>] = [], _ more: [SpaceFrame<String>] = []) -> CGRect? { target(300, 60, rows, [space] + more)?.area }
        #expect(area(space(frame, content: nil)) == frame)
        // Something under it.
        #expect(area(space(frame, content: CGSize(width: 140, height: 68))) == frame)
        // A heading over it, also when the size does not know of it yet.
        let below = frame.offsetBy(dx: 0, dy: 36)
        #expect(area(space(below, content: CGSize(width: 140, height: 68))) == below && area(space(below, content: own)) == below)
        // Higher or wider than the list: it scrolls.
        let high = CGRect(x: 260, y: 50, width: 140, height: 500)
        #expect(area(space(high, content: high.size)) == CGRect(x: 260, y: 50, width: 140, height: 300))
        #expect(area(space(frame, content: CGSize(width: 900, height: 32))) == frame)
        // Beside it in the same list.
        #expect(area(space(frame, content: own), rows([7], "c", in: right, from: 200)) == frame)
        #expect(area(space(frame, content: own), [], [SpaceFrame(group: "c", frame: frame.offsetBy(dx: 0, dy: 100), visible: right)]) == frame)
    }
}

/// The drag without any view. Side by side: a with 1 and 2, b with 11 and 12, c with 21, each 100 wide and 20 apart.
struct TwoListsStateTests {
    private struct Thing: Identifiable { let id: Int }

    private final class Lists {
        let state = DragState<Int, String>()
        var moves: [LazyReorderMove<Int, String>] = []
        var asked: [String] = []
        private var links: [RowLink<Int, String>] = []

        /// - Parameter refusing: the groups that take no item. All but a are asked.
        init(refusing: Set<String> = []) {
            state.bounds = CGRect(x: 0, y: 0, width: 340, height: 400)
            state.note(order: ["a", "b", "c"])
            for (number, (group, ids)) in [("a", [1, 2]), ("b", [11, 12]), ("c", [21])].enumerated() {
                let canDrop: ((Thing) -> Bool)? = { [unowned self] in asked.append("\($0.id) in \(group)"); return !refusing.contains(group) }
                state.note(GroupItems(ids.map(Thing.init)).taking(canDrop), for: group)
                let list = CGRect(x: CGFloat(number) * 120, y: 0, width: 100, height: 400)
                for (index, id) in ids.enumerated() {
                    let link = RowLink<Int, String>()
                    links.append(link)
                    state.appeared(id, link)
                    state.placed(RowFrame(id: id, group: group, frame: CGRect(x: list.minX, y: CGFloat(index) * 40, width: 100, height: 40), visible: list), link)
                }
            }
        }

        /// From the first item of a.
        func drag(_ x: CGFloat, _ y: CGFloat) { state.drag(from: CGPoint(x: 10, y: 10), to: CGPoint(x: x, y: y), takesPicture: true) }
        func hold() { for _ in 0..<2 { drag(10, 12) } }
        func drop(_ x: CGFloat, _ y: CGFloat) { state.drop(at: CGPoint(x: x, y: y)) { self.moves.append($0) } }
        var isClean: Bool { state.held == nil && state.line == nil && state.area == nil && state.picture == nil && links.allSatisfy { $0.isDimmed != true } }
    }

    @Test func aDropInAnotherListIsToldOnce() {
        let lists = Lists()
        lists.hold()
        for x in stride(from: 10.0, through: 150, by: 5) { lists.drag(x, 50) }
        #expect(lists.state.line == CGRect(x: 120, y: 39, width: 100, height: 2) && lists.moves.isEmpty)
        lists.drop(150, 50)
        #expect(lists.moves == [LazyReorderMove(item: 1, group: "b", before: 12)] && lists.isClean)
    }

    @Test func aReleaseBetweenTheListsIsNoMove() {
        let lists = Lists()
        lists.hold()
        lists.drag(150, 50)
        #expect(lists.state.line != nil)
        lists.drag(110, 50)
        #expect(lists.state.line == nil && lists.state.held == 1)
        lists.drop(110, 50)
        #expect(lists.moves.isEmpty && lists.isClean)
    }

    /// Asked when the item comes to a group, not at the press, not on each movement, and not again when it comes back.
    @Test func eachGroupIsAskedOnceForEachDrag() {
        let lists = Lists(refusing: ["b"])
        lists.hold()
        for y in stride(from: 10.0, through: 390, by: 10) { lists.drag(10, y) }
        #expect(lists.asked.isEmpty)
        for _ in 0..<3 { for x in stride(from: 10.0, through: 330, by: 5) { lists.drag(x, 50) } }
        #expect(lists.asked == ["1 in b", "1 in c"] && lists.moves.isEmpty)
        lists.drop(150, 50)
        #expect(lists.asked.count == 2)
        // The next drag asks again.
        lists.hold()
        lists.drag(150, 50)
        #expect(lists.asked == ["1 in b", "1 in c", "1 in b"])
        lists.drop(-1, -1)
    }

    /// Fast, from the first list to the third with one movement over the refusing one.
    @Test func overARefusingListThereIsNoLineAndTheNextOneHasOne() {
        let lists = Lists(refusing: ["b"])
        lists.hold()
        lists.drag(150, 50)
        #expect(lists.state.line == nil && lists.state.area == nil && lists.state.held == 1)
        lists.drag(270, 10)
        #expect(lists.state.line?.minX == 240)
        lists.drag(150, 50)
        #expect(lists.state.line == nil)
        lists.drop(150, 50)
        #expect(lists.moves.isEmpty && lists.isClean)
        // The release is the first that is told of the refusing list.
        lists.hold()
        lists.drop(150, 50)
        #expect(lists.moves.isEmpty && lists.isClean)
        lists.hold()
        lists.drop(270, 10)
        #expect(lists.moves == [LazyReorderMove(item: 1, group: "c", before: 21)])
    }

    @Test func withinItsOwnGroupAnItemIsNeverRefused() {
        let lists = Lists(refusing: ["a", "b", "c"])
        lists.hold()
        lists.drag(10, 75)
        #expect(lists.state.line != nil)
        lists.drop(10, 75)
        #expect(lists.moves == [LazyReorderMove(item: 1, group: "a", before: nil)] && lists.asked.isEmpty)
    }

    /// Its id is given and its space is there, but nothing says what the app thinks of it.
    @Test func aGroupNothingIsKnownOfTakesNothing() {
        let lists = Lists(), link = SpaceLink<Int, String>(), list = CGRect(x: 240, y: 200, width: 100, height: 200)
        lists.state.note(order: ["a", "b", "c", "d"])
        lists.state.appeared("d", link)
        lists.state.placed(SpaceFrame(group: "d", frame: CGRect(x: 240, y: 250, width: 100, height: 32), visible: list), link)
        // Out of the list above it, which is as high as the container.
        lists.hold()
        lists.drag(270, 260)
        #expect(lists.state.held == 1 && lists.state.area == nil && lists.state.line == nil)
        lists.state.note(GroupItems([Thing]()), for: "d")
        lists.drag(270, 261)
        #expect(lists.state.area == CGRect(x: 240, y: 250, width: 100, height: 32))
        lists.drop(-1, -1)
    }

    /// The app is given the item as its group has it: a binding when the group was given bindings.
    @Test func aGroupOfBindingsIsAskedWithABinding() throws {
        let items = GroupItems.of([Binding.constant(Thing(id: 1))]).taking { (item: Binding<Thing>) in item.wrappedValue.id == 1 }
        let ask = try #require(items.canTake)
        #expect(ask(Thing(id: 1)) && !ask(Thing(id: 2)))
        // A group given a list of bindings gives the item itself, to a rule and to the app's own picture.
        let given = GroupItems.of([Binding.constant(Thing(id: 7))])
        #expect(given.id(0) == 7 && (given.item(0) as? Thing)?.id == 7)
        // No item of this group's type.
        #expect(OtherType.count == 0)
        #expect(!ask("other") && !ask("another") && OtherType.count == 1, "the app's maker is told once")
        #expect(GroupItems([Thing(id: 1)]).taking(Optional<(Thing) -> Bool>.none).canTake == nil)
    }

    /// `$items.filter { ... }`: the items as they were, also when the app has changed its data since.
    @Test func aListOfBindingsIsReadOnce() {
        var things = (0..<5).map(Thing.init)
        let bound = Binding(get: { things }, set: { things = $0 })
        let group = GroupItems<Int>.of(bound.filter { _ in true }), part = GroupItems<Int>.of(bound.prefix(3))
        things.removeFirst()
        #expect((0..<5).map(group.id) == [0, 1, 2, 3, 4] && (0..<3).map { (part.item($0) as? Thing)?.id } == [0, 1, 2])
        things = []
        #expect(group.count == 5 && group.index(of: 4, near: 0) == 4 && (group.item(4) as? Thing)?.id == 4)
        #expect(part.count == 3 && part.index(of: 2, near: 0) == 2 && (part.item(2) as? Thing)?.id == 2)
    }
}

/// Lists side by side in one container, in a window that is never put on screen: 240 wide, 20 of nothing, 140 wide, more after that.
final class ShownBoard {
    static let size = CGSize(width: 560, height: 400)

    enum Kind { case plain, heading, footer, padding, margins }

    /// What the app says of a drop.
    @Observable final class Rule {
        @ObservationIgnored var refusing: Set<Int> = []
        @ObservationIgnored var asked: [String] = []
        /// Something under the rows, that comes and goes.
        var hasFooter = false
    }

    struct Board: View {
        let model: Model
        let state: DragState<Int, Int>
        let kind: Kind
        let rule: Rule

        var body: some View {
            HStack(spacing: 20) {
                ForEach(model.parts) { part in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if kind == .heading { Color.white.frame(height: 36) }
                            LazyReorderForEach(part.items, in: part.id, canDrop: { rule.asked.append("\($0.id) in \(part.id)"); return !rule.refusing.contains(part.id) }) {
                                TestRow(item: $0, model: model)
                            }
                            if kind == .footer || rule.hasFooter { Color.white.frame(height: 36) }
                        }
                        .padding(kind == .padding ? 8 : 0)
                    }
                    .contentMargins(.vertical, kind == .margins ? 10 : 0)
                    .scrollIndicators(.never)
                    .frame(width: part.id == 0 ? 240 : 140)
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(
                groups: model.parts.map(\.id), pulse: false, move: { model.moves.append($0); $0.apply(to: &model.parts, items: \.items) }, picture: nil, state: state
            ))
            .frame(maxWidth: .infinity, alignment: .leading)
            .tint(Color(red: 0, green: 1, blue: 0))
        }
    }

    let model: Model
    let state: DragState<Int, Int>
    let rule: Rule
    let window: NSWindow
    let view: NSView

    convenience init(_ lists: [[Int]], _ kind: Kind = .plain, direction: LayoutDirection = .leftToRight) {
        let model = Model(lists.enumerated().map { list, items in Part(id: list, items: items.map { Item(id: $0) }) })
        let state = DragState<Int, Int>(), rule = Rule()
        self.init(model, state, rule, AnyView(Board(model: model, state: state, kind: kind, rule: rule).environment(\.layoutDirection, direction)))
    }

    /// Lists of another form, in the same window.
    init(_ model: Model, _ state: DragState<Int, Int>, _ rule: Rule, _ content: AnyView) {
        self.model = model
        self.state = state
        self.rule = rule
        window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        view = host
        window.contentView = host
        // A list without the library tells the state nothing: its scroll views have something in them.
        func isThere() -> Bool { !state.links.isEmpty || !state.spaces.isEmpty || state.stage == nil && scrollers.contains { ($0.documentView?.frame.height ?? 0) > 0 } }
        turnUntil("the rows of the new lists are there", still: 20, seen: seen, isSo: isThere, turn: layOutAndRun)
    }

    func close() {
        #expect(!window.isVisible)
        window.contentView = nil
    }

    private func layOutAndRun() {
        view.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0.003, false)
    }

    private struct Now: Equatable {
        let drag: Seen, evaluated: Int, moves: Int, places: [CGPoint]
    }

    private func seen() -> Now {
        Now(drag: Seen(state), evaluated: model.rowsEvaluated, moves: model.moves.count, places: scrollers.map(\.contentView.bounds.origin))
    }

    /// Waits until the lists have stood still for so many turns. What a test expects of them, it says after that.
    func settle(_ turns: Int = 6) { turnUntil(still: turns, seen: seen, turn: layOutAndRun) }

    /// Lets what was put off until later run, when nothing tells of it. What the library puts off, it puts off by 8 ms at
    /// most: this is later, and runs in the order of its time.
    func rest() async throws {
        try await Task.sleep(for: .milliseconds(20))
        settle(2)
    }

    /// Waits for what the library puts off to later.
    func wait(_ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until isTrue: () -> Bool) async throws {
        try await sleepUntil(what, every: .milliseconds(5), sourceLocation: sourceLocation, seen: seen, isSo: isTrue, turn: layOutAndRun)
    }

    /// One turn of the main thread: what is shown then is the next frame.
    func turn() {
        view.layoutSubtreeIfNeeded()
        CFRunLoopRunInMode(.defaultMode, 0, false)
        view.layoutSubtreeIfNeeded()
    }

    /// Two movements: with the second one the row is dimmed and the line there.
    func drag(_ from: CGPoint, _ to: CGPoint) { for _ in 0..<2 { state.drag(from: from, to: to, takesPicture: true) } }
    func drop(_ point: CGPoint) { state.drop(at: point) { self.model.moves.append($0); $0.apply(to: &self.model.parts, items: \.items) } }
    var order: [[Int]] { model.parts.map { $0.items.map(\.id) } }

    /// The scroll views from the left.
    var scrollers: [NSScrollView] {
        func find(_ view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(find) }
        return find(view).sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
    }

    func scroll(_ list: Int, to y: CGFloat) {
        let scroller = scrollers[list]
        scroller.contentView.scroll(to: CGPoint(x: 0, y: y))
        scroller.reflectScrolledClipView(scroller.contentView)
        settle(2)
    }

    /// One pixel for a point.
    func picture() -> NSBitmapImageRep {
        let picture = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(Self.size.width), pixelsHigh: Int(Self.size.height), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        picture.size = Self.size
        view.cacheDisplay(in: view.bounds, to: picture)
        return picture
    }

    enum Paint { case red, pale, green, tinted, other }

    static func paint(_ picture: NSBitmapImageRep, _ x: Int, _ y: Int) -> Paint {
        guard let color = picture.colorAt(x: x, y: y) else { return .other }
        let (r, g, b, a) = (color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
        if g > 0.7, r < 0.6, b < 0.6 { return a > 0.7 ? .green : a > 0.1 ? .tinted : .other }
        if r > 0.7, g < 0.4, b < 0.4 { return a > 0.8 ? .red : a > 0.3 ? .pale : .other }
        return .other
    }

    /// The area in which a color is found, whatever lies between.
    static func area(_ paint: Paint, in picture: NSBitmapImageRep) -> CGRect? {
        var area: CGRect?
        for y in 0..<picture.pixelsHigh { for x in 0..<picture.pixelsWide where Self.paint(picture, x, y) == paint {
            let pixel = CGRect(x: x, y: y, width: 1, height: 1)
            area = area?.union(pixel) ?? pixel
        } }
        return area
    }
}

/// Item 5 is the red one. Rows are 40 high, the lists 240 and 140 wide at 0, 260 and 420.
@Suite(.serialized) struct ShownBoardTests {
    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    /// All the way across, the picture is whole, one list at most has a line, and the item's own row stays, dimmed.
    @Test func whileItCrossesThePictureIsWholeAndOneListHasALine() {
        let board = ShownBoard([[5, 1, 2], [11, 12, 13]])
        defer { board.close() }
        let before = board.state.links.compactMapValues(\.row?.frame)
        board.model.rowsEvaluated = 0
        for x in stride(from: 20.0, through: 380, by: 40) {
            board.drag(point(20, 20), point(x, 150))
            board.settle(1)
            let picture = board.picture()
            // Taken 20 from its left and top edge, and as wide as in its own list.
            let place = CGRect(x: x - 20, y: 130, width: 240, height: 40).intersection(CGRect(origin: .zero, size: ShownBoard.size))
            // Its first and last rows of pixels but one: the mark of its state is in the middle ones.
            for y in [131, 168] {
                let reds = (0..<Int(ShownBoard.size.width)).filter { ShownBoard.paint(picture, $0, y) == .red }
                #expect(reds == Array(Int(place.minX)..<Int(place.maxX)), "at \(x), row \(y)")
            }
            let line = ShownBoard.area(.green, in: picture)
            let wanted: CGRect? = x < 240 ? CGRect(x: 0, y: 119, width: 240, height: 2) : x < 260 ? nil : CGRect(x: 260, y: 119, width: 140, height: 2)
            #expect(line.map { [$0.minX, $0.width] } == wanted.map { [$0.minX, $0.width] } && line?.midY == wanted?.midY, "at \(x): \(String(describing: line))")
            #expect(ShownBoard.paint(picture, 200, 20) == .pale)
        }
        #expect(board.state.links.compactMapValues(\.row?.frame) == before && board.model.moves.isEmpty)
        // Its own row is dimmed around what the app gave, which stays as it was.
        #expect(board.model.rowsEvaluated == 0)
        board.drop(point(-1, -1))
    }

    /// Both lists are right in the first picture after the release, there and back.
    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft]) func theFirstPictureAfterADropAcrossIsRight(direction: LayoutDirection) {
        let board = ShownBoard([[1, 5, 2], [11, 12]], direction: direction)
        defer { board.close() }
        // From right to left the first list is the right one, and the board stands at the right edge.
        let wide = board.state.links[1]?.row?.frame ?? .zero, narrow = board.state.links[11]?.row?.frame ?? .zero
        #expect(wide.width == 240 && narrow.width == 140 && (wide.minX < narrow.minX) == (direction == .leftToRight))
        let shift = direction == .leftToRight ? 0 : ShownBoard.size.width - 400
        func area(_ frame: CGRect, _ y: CGFloat) -> CGRect { CGRect(x: frame.minX + shift, y: y, width: frame.width, height: 40) }
        for number in 0..<6 {
            let isBack = number % 2 == 1
            let start = isBack ? point(narrow.midX, 50) : point(wide.midX, 50), end = isBack ? point(wide.midX, 50) : point(narrow.midX, 50)
            board.drag(start, end)
            board.settle(2)
            #expect(board.state.held == 5)
            board.model.rowsEvaluated = 0
            board.drop(end)
            board.turn()
            #expect(board.order == (isBack ? [[1, 5, 2], [11, 12]] : [[1, 2], [11, 5, 12]]) && board.model.moves.count == number + 1)
            let picture = board.picture(), red = ShownBoard.area(.red, in: picture), wanted = area(isBack ? wide : narrow, 40)
            #expect(red == wanted, "drop \(number): \(String(describing: red))")
            #expect(ShownBoard.area(.green, in: picture) == nil && ShownBoard.area(.pale, in: picture) == nil)
            // Its new row, with its first state and with the one it sets itself.
            #expect(board.model.rowsEvaluated <= 2, "\(board.model.rowsEvaluated)")
            // In the same picture the others have closed up, or made room.
            #expect(board.state.links[2]?.row?.frame.minY == (isBack ? 80 : 40) && board.state.links[12]?.row?.frame.minY == (isBack ? 40 : 80))
            board.settle()
        }
    }

    /// One is scrolled, the other is not, and the drop moves neither.
    @Test func eachListHasItsOwnScrollPlace() {
        let board = ShownBoard([Array(0..<100), Array(100..<200)])
        defer { board.close() }
        board.scroll(1, to: 1_010)
        #expect(board.scrollers.map(\.contentView.bounds.minY) == [0, 1_010])
        // Item 125 stands at -10 to 30 in the right one, item 127 at 70 to 110.
        board.drag(point(20, 210), point(300, 75))
        #expect(board.state.held == 5 && board.state.line == CGRect(x: 260, y: 69, width: 140, height: 2))
        board.drag(point(20, 210), point(100, 75))
        #expect(board.state.line == CGRect(x: 0, y: 79, width: 240, height: 2))
        board.drop(point(300, 75))
        board.settle()
        #expect(board.model.moves == [LazyReorderMove(item: 5, group: 1, before: 127)])
        #expect(board.scrollers.map(\.contentView.bounds.minY) == [0, 1_010] && board.state.links[5]?.row?.frame == CGRect(x: 260, y: 70, width: 140, height: 40))
    }

    /// 10,010 items in one container: only those near the visible part of either list are built, whatever happens.
    @Test func onlyRowsNearTheVisibleAreasAreBuilt() {
        let board = ShownBoard([Array(0..<10_000), Array(20_000..<20_010)])
        defer { board.close() }
        // 400 points, 40 for each row, and 10 on the right.
        #expect((20...26).contains(board.state.links.count), "\(board.state.links.count)")
        board.drag(point(20, 210), point(300, 75))
        for y in stride(from: 0.0, through: 40_000, by: 400) { board.scroll(0, to: y) }
        board.settle()
        #expect(board.state.held == 5 && (20...26).contains(board.state.links.count), "\(board.state.links.count)")
        board.drop(point(300, 75))
        board.settle()
        #expect(board.model.parts[1].items[2].id == 5 && (20...27).contains(board.state.links.count), "\(board.state.links.count)")
    }

    // MARK: An empty list

    /// Nothing in it but the empty group: all of it changes, its margins too. With anything else, padding too, only the space of the group does.
    @Test(arguments: [
        (.plain, CGRect(x: 260, y: 0, width: 140, height: 400)), (.margins, CGRect(x: 260, y: 0, width: 140, height: 400)),
        (.heading, CGRect(x: 260, y: 36, width: 140, height: 32)), (.footer, CGRect(x: 260, y: 0, width: 140, height: 32)),
        (.padding, CGRect(x: 268, y: 8, width: 124, height: 32)),
    ] as [(ShownBoard.Kind, CGRect)]) func anEmptyListChangesItsBackgroundAndTakesTheItem(kind: ShownBoard.Kind, area: CGRect) {
        let board = ShownBoard([[5, 1], []], kind)
        defer { board.close() }
        #expect(ShownBoard.area(.tinted, in: board.picture()) == nil)
        // The picture is 240 wide and held near its left edge, low in the list: the area is seen above it.
        board.drag(point(20, 60), point(330, 300))
        board.settle(2)
        #expect(board.state.held != nil)
        #expect(board.state.area == area && board.state.line == nil)
        let picture = board.picture(), seen = ShownBoard.area(.tinted, in: picture)
        #expect(seen == area, "\(String(describing: seen))")
        #expect(ShownBoard.area(.green, in: picture) == nil)
        board.drop(point(330, 300))
        board.turn()
        #expect(board.model.moves.map(\.group) == [1] && board.model.parts[1].items.count == 1 && board.state.area == nil)
        #expect(ShownBoard.area(.tinted, in: board.picture()) == nil)
    }

    /// The last item leaves its list, which takes it back at once.
    @Test func aListThatBecomesEmptyTakesTheItemBack() {
        let board = ShownBoard([[5], [11]])
        defer { board.close() }
        board.drag(point(20, 20), point(300, 10))
        board.drop(point(300, 10))
        board.settle()
        #expect(board.order == [[], [5, 11]])
        board.drag(point(300, 20), point(100, 350))
        #expect(board.state.held == 5 && board.state.area == CGRect(x: 0, y: 0, width: 240, height: 400))
        board.drop(point(100, 350))
        #expect(board.order == [[5], [11]])
    }

    // MARK: A list that refuses

    @Test(arguments: [[11, 12], []]) func aRefusingListShowsNothingAndTakesNothing(items: [Int]) {
        let board = ShownBoard([[5, 1], items, [21]])
        defer { board.close() }
        board.rule.refusing = [1]
        for y in stride(from: 20.0, through: 380, by: 20) { board.drag(point(20, 20), point(300, y)) }
        board.settle(2)
        #expect(board.state.held == 5 && board.state.line == nil && board.state.area == nil && board.rule.asked == ["5 in 1"])
        let picture = board.picture()
        #expect(ShownBoard.area(.green, in: picture) == nil && ShownBoard.area(.tinted, in: picture) == nil)
        board.drag(point(20, 20), point(450, 10))
        #expect(board.state.line?.minX == 420)
        board.drop(point(300, 200))
        #expect(board.model.moves.isEmpty && board.rule.asked == ["5 in 1", "5 in 2"] && board.order == [[5, 1], items, [21]])
    }

    /// Taken away and put back, an empty list is shown with nothing evaluated: it still refuses.
    @Test func aRefusingEmptyListThatComesBackStillRefuses() {
        let board = ShownBoard([[5, 1], []])
        defer { board.close() }
        board.rule.refusing = [1]
        let list = board.model.parts[1]
        board.model.parts.remove(at: 1)
        board.settle()
        board.model.parts.append(list)
        board.settle()
        board.drag(point(20, 20), point(300, 100))
        #expect(board.state.held == 5 && board.state.area == nil && board.rule.asked == ["5 in 1"])
        board.drop(point(300, 100))
        #expect(board.model.moves.isEmpty)
    }

    /// The same for a group of one list: a lazy stack keeps its view, and shows it again with nothing evaluated.
    /// One that takes items still does: a group nothing is known of would not.
    @Test(arguments: [0.0, 2_000], [true, false]) func aRefusingEmptyGroupThatComesBackStillRefuses(scrolled: CGFloat, refuses: Bool) {
        struct List: View {
            let model: Model
            let state: DragState<Int, Int>
            let refuses: Bool
            var body: some View {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.parts) { part in
                            LazyReorderForEach(part.items, in: part.id, canDrop: { _ in part.id != 1 || !refuses }) { TestRow(item: $0, model: model) }
                        }
                    }
                }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groups: model.parts.map(\.id), pulse: false, move: { _ in }, picture: nil, state: state))
            }
        }
        // 5 at 0 to 40, the empty group at 40 to 72.
        let model = Model([Part(id: 0, items: [Item(id: 5)]), Part(id: 1, items: []), Part(id: 2, items: (100..<200).map { Item(id: $0) })])
        let state = DragState<Int, Int>(), host = NSHostingView(rootView: List(model: model, state: state, refuses: refuses))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil }
        host.sizingOptions = []
        window.contentView = host
        func settle(_ turns: Int = 6) {
            turnUntil(still: turns, seen: { Seen(state) }) {
                host.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0.003, false)
            }
        }
        func scroll(_ y: CGFloat) {
            func find(_ view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first }
            guard let scroller = find(host) else { return }
            scroller.contentView.scroll(to: CGPoint(x: 0, y: y))
            scroller.reflectScrolledClipView(scroller.contentView)
            settle()
        }
        settle(20)
        scroll(scrolled)
        let group = model.parts.remove(at: 1)
        settle()
        #expect(state.groups[1] == nil)
        model.parts.insert(group, at: 1)
        settle()
        scroll(0)
        #expect(state.spaces[1]?.space?.frame.minY == 40)
        for _ in 0..<2 { state.drag(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 20, y: 55), takesPicture: true) }
        #expect(state.held == 5 && (state.area == nil) == refuses && state.line == nil)
        state.cancel()
    }

    /// The group the item comes from was given `$items.filter { ... }`: a list of bindings, not one binding.
    @Test func anItemOfAListOfBindingsIsAskedAboutAndHasItsPicture() {
        struct Lists: View {
            let model: Model
            let state: DragState<Int, Int>
            let rule: ShownBoard.Rule

            var body: some View {
                @Bindable var model = model
                HStack(spacing: 20) {
                    ScrollView {
                        LazyVStack(spacing: 0) { LazyReorderForEach($model.parts[0].items.filter { $0.wrappedValue.id != 1 }, in: 0) { TestRow(item: $0.wrappedValue, model: model) } }
                    }
                    .frame(width: 240)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            LazyReorderForEach(model.parts[1].items, in: 1, canDrop: { rule.asked.append("\($0.id) in 1"); return $0.id == 5 }) { TestRow(item: $0, model: model) }
                        }
                    }
                }
                .modifier(ReorderContainer<Item, Int, Color>(groups: [0, 1], pulse: false, move: { _ in }, picture: { _ in Color(red: 1, green: 0, blue: 0) }, state: state))
            }
        }
        let model = Model([Part(id: 0, items: [Item(id: 6), Item(id: 1), Item(id: 5)]), Part(id: 1, items: [Item(id: 11)])])
        let state = DragState<Int, Int>(), rule = ShownBoard.Rule()
        let shown = ShownBoard(model, state, rule, AnyView(Lists(model: model, state: state, rule: rule)))
        defer { shown.close() }
        for (y, item, isTaken) in [(20.0, 6, false), (60, 5, true)] {
            for _ in 0..<2 { state.drag(from: point(20, y), to: point(300, 200), takesPicture: false) }
            shown.settle(2)
            #expect(state.held == item && (state.picture?.item as? Item)?.id == item)
            #expect((state.line != nil) == isTaken && rule.asked.last == "\(item) in 1")
            // Item 6 is white, so only the app's picture is red there.
            #expect(ShownBoard.paint(shown.picture(), 400, 210) == .red)
            state.cancel()
            state.ended(press: state.press)
        }
        #expect(rule.asked.count == 2)
    }

    /// The app deletes items of a list of bindings, and the mouse is told of before the view is updated.
    /// - Parameter gone: the held item and all after it, or one before it.
    @Test(arguments: [[5, 6], [1]], [true, false]) func itemsOfAListOfBindingsAreDeletedWhileOneIsHeld(gone: [Int], isUpdated: Bool) async throws {
        struct Lists: View {
            let model: Model
            let state: DragState<Int, Int>

            var body: some View {
                @Bindable var model = model
                HStack(spacing: 20) {
                    ScrollView {
                        LazyVStack(spacing: 0) { LazyReorderForEach($model.parts[0].items.filter { _ in true }, in: 0) { TestRow(item: $0.wrappedValue, model: model) } }
                    }
                    .frame(width: 240)
                    ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach(model.parts[1].items, in: 1, canDrop: { $0.id == 5 }) { TestRow(item: $0, model: model) } } }
                }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0, 1], pulse: false, move: { _ in }, picture: nil, state: state))
            }
        }
        // 5 at 80 to 120.
        let model = Model([Part(id: 0, items: [1, 2, 5, 6].map { Item(id: $0) }), Part(id: 1, items: [Item(id: 11)])]), state = DragState<Int, Int>()
        let shown = ShownBoard(model, state, .init(), AnyView(Lists(model: model, state: state)))
        defer { shown.close() }
        shown.drag(point(20, 100), point(100, 100))
        #expect(state.held == 5)
        model.parts[0].items.removeAll { gone.contains($0.id) }
        let left = model.parts[0].items.map(\.id), isHeldGone = gone.contains(5)
        // The first time that the other group is asked: the held item is looked for.
        shown.drag(point(20, 100), point(300, 10))
        #expect(state.held == 5 && state.line?.minX == 260)
        if isUpdated {
            try await shown.wait("what is left has its rows, and the item is let go only if it is gone") { (state.held == nil) == isHeldGone && state.links.count == left.count + 1 }
            #expect(state.held == (isHeldGone ? nil : 5) && (state.line == nil) == isHeldGone)
        }
        shown.drop(point(300, 10))
        // Before the update nobody knows that it is gone, as with a plain array: the app is told, and changes nothing.
        let isTold = !isHeldGone || !isUpdated
        #expect(model.moves == (isTold ? [LazyReorderMove(item: 5, group: 1, before: 11)] : []))
        #expect(shown.order == (isHeldGone ? [left, [11]] : [[2, 6], [5, 11]]))
        shown.settle()
        #expect(state.held == nil && state.line == nil && state.picture == nil)
    }

    /// Its id leaves the ids of the container and comes back. Its space, or its row, stays on screen all the time, with
    /// nothing evaluated.
    @Test(arguments: [[], [7]]) func aRefusingGroupWhoseIDComesBackStillRefuses(items: [Int]) {
        struct Lists: View {
            let named: Named
            let content: AnyView
            let state: DragState<Int, Int>
            var body: some View {
                content.modifier(ReorderContainer<Item, Int, EmptyView>(groups: named.ids, pulse: false, move: { _ in }, picture: nil, state: state))
            }
        }
        for refuses in [true, false] {
            let model = Model([Part(id: 0, items: [Item(id: 5)]), Part(id: 1, items: items.map { Item(id: $0) })]), state = DragState<Int, Int>(), named = Named()
            // 5 at 0 to 40, the other group from 40 on.
            let list = ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.parts) { part in LazyReorderForEach(part.items, in: part.id, canDrop: { _ in !refuses }) { TestRow(item: $0, model: model) } }
                }
            }
            let shown = ShownBoard(model, state, .init(), AnyView(Lists(named: named, content: AnyView(list), state: state)))
            defer { shown.close() }
            named.ids = [0]
            shown.settle()
            #expect(state.groups[1] == nil && (state.spaces[1] != nil || state.links[7] != nil))
            named.ids = [0, 1]
            shown.settle()
            shown.drag(point(20, 20), point(20, 55))
            #expect(state.held == 5 && (state.area == nil && state.line == nil) == refuses)
            state.cancel()
        }
    }

    @Observable final class Named { var ids = [0, 1] }

    // MARK: Under a pointer that stands still

    /// The app deletes the last item. The pointer does not move after it.
    @Test(arguments: [ShownBoard.Kind.plain, .margins]) func aListEmptiedUnderThePointerIsPaintedWhole(kind: ShownBoard.Kind) async throws {
        let board = ShownBoard([[5, 1], [11, 12]], kind)
        defer { board.close() }
        board.drag(point(20, 30), point(300, 200))
        // The drag looks for the place once more a little after the press. That must be over, or it would hide what is missing.
        try await board.rest()
        #expect(board.state.line != nil && board.state.area == nil)
        board.model.parts[1].items.removeLast()
        board.settle()
        #expect(board.state.line != nil)
        board.model.parts[1].items.removeAll()
        board.settle()
        // Its margins too.
        let whole = CGRect(x: 260, y: 0, width: 140, height: 400)
        try await board.wait("all of the emptied list is painted") { board.state.area == whole }
        #expect(board.state.line == nil && board.state.area == whole)
        // And back.
        board.model.parts[1].items = [Item(id: 11)]
        board.settle()
        try await board.wait("the line is back in the list with a row again") { board.state.line != nil }
        #expect(board.state.area == nil && board.state.line?.minX == 260)
        board.drop(point(-1, -1))
    }

    /// Something comes under the empty group, which itself stays where it is, and goes again.
    @Test func whatComesIntoAnEmptyListUnderThePointerIsSeen() async throws {
        let board = ShownBoard([[5, 1], []])
        defer { board.close() }
        board.drag(point(20, 20), point(300, 200))
        try await board.rest()
        let space = CGRect(x: 260, y: 0, width: 140, height: 32), whole = CGRect(x: 260, y: 0, width: 140, height: 400)
        #expect(board.state.area == whole)
        for (hasFooter, area) in [(true, space), (false, whole)] {
            board.rule.hasFooter = hasFooter
            board.settle()
            try await board.wait("the empty group is painted as \(area)") { board.state.area == area }
            #expect(board.state.area == area)
        }
        board.drop(point(-1, -1))
    }

    // MARK: A list that goes away

    @Test func theListTheItemCameFromIsTakenAway() async throws {
        let board = ShownBoard([[5, 1], [11, 12]])
        defer { board.close() }
        board.drag(point(20, 20), point(300, 75))
        #expect(board.state.line != nil)
        board.model.parts.removeFirst()
        try await board.wait("the item of the list that is gone is let go") { board.state.held == nil }
        #expect(board.state.held == nil && board.state.line == nil && board.state.picture == nil)
        let picture = board.picture()
        #expect(ShownBoard.area(.red, in: picture) == nil && ShownBoard.area(.pale, in: picture) == nil && ShownBoard.area(.green, in: picture) == nil)
        board.drop(point(20, 20))
        #expect(board.model.moves.isEmpty && board.order == [[11, 12]])
    }

    /// The next list comes to its place: what was known of the one that is gone must not be in its way.
    @Test func theListUnderThePointerIsTakenAway() async throws {
        let board = ShownBoard([[5, 1], [11, 12, 13], [21, 22, 23]])
        defer { board.close() }
        board.drag(point(20, 20), point(300, 75))
        #expect(board.state.line?.minX == 260)
        board.model.parts.remove(at: 1)
        try await board.wait("the next list is in the place of the one that is gone, and none of its rows are left") {
            board.state.links[21]?.row?.frame.minX == 260 && Set(board.state.links.keys) == [5, 1, 21, 22, 23]
        }
        #expect(Set(board.state.links.keys) == [5, 1, 21, 22, 23], "\(board.state.links.keys)")
        // Every place of the list that is there now.
        for (y, line) in [(10.0, 0.0), (35, 40), (75, 80), (115, 120)] {
            board.drag(point(20, 20), point(300, y))
            #expect(board.state.line.map { abs($0.midY - line) <= 1 } == true, "at \(y): \(String(describing: board.state.line))")
        }
        board.drop(point(300, 75))
        #expect(board.model.moves == [LazyReorderMove(item: 5, group: 2, before: 23)])
    }
}

extension ShownListTests {
    /// The whole way from the mouse, in a window that lies beside every screen.
    @Suite(.serialized) struct AcrossWithTheMouseTests {
        /// The press is in one list and the release in another. Both are scroll views of their own.
        @Test func aDragGoesFromOneListToTheOther() async throws {
            let model = Model([Part(id: 0, items: (0..<50).map { Item(id: $0) }), Part(id: 1, items: [])]), state = DragState<Int, Int>()
            let host = NSHostingView(rootView: ShownBoard.Board(model: model, state: state, kind: .plain, rule: .init()))
            let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 560, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            host.sizingOptions = []
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            // An event tells of no end of its work, and after some nothing is to happen: these turns are its time.
            func settle() async throws { try await sleepUntil(still: 5, seen: { Seen(state) }, turn: host.layoutSubtreeIfNeeded) }
            func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: x, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                try await settle()
            }
            try await settle()
            // Item 5 into the empty list, then item 6, which stands in its place now, before it.
            for (count, end) in [(1, 300.0), (2, 10)] {
                try await mouse(.leftMouseDown, 40, 220)
                for x in [60.0, 150, 250, 330, 330] { try await mouse(.leftMouseDragged, x, end) }
                #expect(state.held == (count == 1 ? 5 : 6) && state.area == (count == 1 ? CGRect(x: 260, y: 0, width: 140, height: 400) : nil) && (state.line != nil) == (count == 2))
                #expect(model.moves.count == count - 1)
                try await mouse(.leftMouseUp, 330, end)
                #expect(state.held == nil && state.area == nil && state.line == nil && model.moves.count == count)
            }
            #expect(model.parts[1].items.map(\.id) == [6, 5] && model.parts[0].items.count == 48)
        }
    }
}
