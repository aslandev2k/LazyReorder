import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What lies over the upper and lower margin of a list.
enum OverMargins: String, CaseIterable, Sendable {
    /// A bar of the app that the list makes room for.
    case inset
    /// One that simply lies over it, all of the margin or half of it.
    case overlay, half
}

/// Something that floats over each margin, away from the edge of the list.
enum Floating: String, CaseIterable, Sendable {
    /// As wide as the list, 8 points from its edge, 40 high: from 8 to 48, and from 352 to 392.
    case bar
    /// Round, 44 wide and high, 24 points from the edge and from the right side: from 24 to 68, and from 332 to 376,
    /// from x 232 to 276 in a list 300 wide.
    case button
    /// 30 wide, at the right side, over all of the height.
    case strip
    /// 60 wide and 20 high, 30 points from the edge: from 30 to 50, and from 350 to 370. In the middle of the list, or
    /// 2 points from its right side.
    case middle, side

    var isAtSide: Bool { self == .side || self == .button || self == .strip }
}

/// A list of one group with 60 points of margin above and below, 300 wide and 400 high.
private struct MarginList: View {
    let model: Model
    let state: DragState<Int, Int>
    var over: OverMargins?
    var floating: Floating?
    var isScrollDisabled = false
    var spacing: CGFloat = 0
    var picture: ((Item) -> Color)?

    var body: some View {
        let list = ScrollView {
            LazyVStack(spacing: spacing) {
                LazyReorderForEach(model.parts[0].items, in: 0, canDrag: { !$0.isLocked }) { TestRow(item: $0, model: model) }
            }
        }
        .contentMargins(.vertical, 60)
        .scrollIndicators(.never)
        covered(list)
            .overlay(alignment: floating?.isAtSide == true ? .topTrailing : .top) { float(.top) }
            .overlay(alignment: floating?.isAtSide == true ? .bottomTrailing : .bottom) { float(.bottom) }
            .modifier(ReorderContainer<Item, Int, Color>(groups: [0], pulse: true, move: { model.moves.append($0); model.onMove(model, $0) }, picture: picture, state: state))
            .tint(Color(red: 0, green: 1, blue: 0))
            .scrollDisabled(isScrollDisabled)
    }

    @ViewBuilder private func float(_ edge: Edge.Set) -> some View {
        switch floating {
        case nil: EmptyView()
        case .bar: Color.gray.frame(height: 40).padding(edge, 8)
        case .button: Circle().fill(.gray).frame(width: 44, height: 44).padding(24)
        case .strip: Color.gray.frame(width: 30)
        case .middle: Capsule().fill(.gray).frame(width: 60, height: 20).padding(edge, 30)
        case .side: Capsule().fill(.gray).frame(width: 60, height: 20).padding(edge, 30).padding(.trailing, 2)
        }
    }

    @ViewBuilder private func covered(_ list: some View) -> some View {
        switch over {
        case nil: list
        case .inset:
            list.safeAreaInset(edge: .top, spacing: 0) { Color.gray.frame(height: 60) }
                .safeAreaInset(edge: .bottom, spacing: 0) { Color.gray.frame(height: 60) }
        case .overlay, .half:
            let height: CGFloat = over == .half ? 30 : 60
            list.overlay(alignment: .top) { Color.gray.frame(height: height) }
                .overlay(alignment: .bottom) { Color.gray.frame(height: height) }
        }
    }
}

/// Two lists above each other, each 200 high, with 40 points of margin.
private struct StackedLists: View {
    let model: Model
    let state: DragState<Int, Int>

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.parts) { part in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(part.items, in: part.id, canDrag: { !$0.isLocked }) { TestRow(item: $0, model: model) }
                    }
                }
                .contentMargins(.vertical, 40)
                .scrollIndicators(.never)
                .frame(height: 200)
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0, 1], pulse: false, move: { _ in }, picture: nil, state: state))
    }
}

/// Groups with 60 points of margin above and below. An empty one shows a view 200 high.
private struct MarginSpaces: View {
    let model: Model
    let state: DragState<Int, Int>

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.parts) { part in
                    LazyReorderForEach(part.items, in: part.id) { TestRow(item: $0, model: model) } empty: { Color.blue.frame(height: 200) }
                }
            }
        }
        .contentMargins(.vertical, 60)
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(groups: model.parts.map(\.id), pulse: false, move: { _ in }, picture: nil, state: state))
    }
}

extension ShownListTests {
    /// Rows are seen in the margins of a list too: they are taken there, with all that is seen of them.
    @Suite struct MarginDragTests {
        /// With the list at 4,010 row `100 + k` starts at `40 k - 10`: rows are seen from 0 to 400, between the margins from 60 to 340.
        private func margins(
            _ over: OverMargins? = nil, floating: Floating? = nil, isScrollDisabled: Bool = false, items: [Item]? = nil, picture: ((Item) -> Color)? = nil,
            place: CGFloat = 4_010, spacing: CGFloat = 0, width: CGFloat = 300
        ) -> ShownList {
            let model = Model([Part(id: 0, items: items ?? (0..<200).map { Item(id: $0) })])
            let list = ShownList(model) { MarginList(model: $0, state: $1, over: over, floating: floating, isScrollDisabled: isScrollDisabled, spacing: spacing, picture: picture) }
            if width != 300 {
                list.window.setContentSize(CGSize(width: width, height: 400))
                list.settle(20)
            }
            list.scroll(to: place)
            list.settle()
            return list
        }

        private func edges(_ list: ShownList) throws -> EdgeScroller { try #require(list.state.stage).edges }
        private func place(_ list: ShownList) -> CGFloat { list.scroller?.contentView.bounds.minY ?? -1 }

        private struct Taken: Equatable {
            let item: Int
            /// What is seen of its row, from the upper edge of that.
            let top: CGFloat, height: CGFloat
        }

        /// What a press takes, with the picture: where the part of the row in it starts and how high it is. Let go again.
        private func press(_ list: ShownList, _ point: CGPoint, takesPicture: Bool = true) -> Taken? {
            list.drag(point, CGPoint(x: point.x, y: 200), takesPicture: takesPicture)
            defer {
                list.state.cancel()
                list.state.ended(press: list.state.press)
                list.settle(1)
            }
            guard let item = list.state.held, let picture = list.state.picture else { return nil }
            return Taken(item: item, top: point.y - picture.grip.y, height: picture.size.height)
        }

        private func isNear(_ taken: Taken?, _ item: Int, from top: CGFloat, to bottom: CGFloat, within: CGFloat = 0.5) -> Bool {
            taken.map { $0.item == item && abs($0.top - top) <= within && abs($0.top + $0.height - bottom) <= within } ?? false
        }

        /// The row under each point, with all of it that is in the list.
        @Test func aRowIsTakenFromEveryPartThatIsSeen() {
            let list = margins()
            defer { list.close() }
            let points: [CGFloat] = [0, 5, 29.5, 30.5, 45, 59.5, 60, 65, 130, 310, 338, 339.5, 340, 345, 350.5, 370, 389.5, 390.5, 399.5]
            for y in points {
                let row = Int((y + 10) / 40), top = CGFloat(row) * 40 - 10
                let taken = press(list, CGPoint(x: 40, y: y))
                #expect(isNear(taken, 100 + row, from: max(0, top), to: min(400, top + 40)), "at \(y): \(taken as Any)")
            }
        }

        /// The picture of an app's own is as large as what is seen of the row, and held at the same point of it.
        @Test(arguments: [5, 45, 65, 345, 370] as [CGFloat]) func anAppsOwnPictureIsHeldAlike(y: CGFloat) {
            let list = margins(picture: { _ in Color.blue })
            defer { list.close() }
            let row = Int((y + 10) / 40), top = CGFloat(row) * 40 - 10
            let taken = press(list, CGPoint(x: 40, y: y), takesPicture: false)
            #expect(isNear(taken, 100 + row, from: max(0, top), to: min(400, top + 40)), "\(taken as Any)")
        }

        /// Item 5 is red, at 30 to 70 or at 330 to 370: the picture is all red, and so are both of its ends on screen.
        @Test(arguments: [(170.0, 45.0), (170, 65), (-130, 345), (-130, 335)]) func thePictureAndTheDimmedRowShowAllOfIt(at: (place: CGFloat, y: CGFloat)) throws {
            let list = margins(place: at.place)
            defer { list.close() }
            let top: CGFloat = at.y < 200 ? 30 : 330
            list.drag(CGPoint(x: 40, y: at.y), CGPoint(x: 40, y: 200))
            #expect(list.state.held == 5)
            let image = NSBitmapImageRep(cgImage: try #require(list.state.stage?.heldImage)), scale = image.pixelsWide / 300
            #expect(image.pixelsHigh == 40 * scale, "\(image.pixelsHigh)")
            for y in [1, 10 * scale, 30 * scale, image.pixelsHigh - 2] {
                let color = try #require(image.colorAt(x: image.pixelsWide - 10, y: y))
                #expect(color.redComponent > 0.7 && color.greenComponent < 0.4 && color.alphaComponent > 0.8, "\(y): \(color)")
            }
            // The line is where the item would land, away from the row.
            #expect(list.rows(.pale) == Int(top)...Int(top) + 39, "\(list.rows(.pale) as Any)")
        }

        @Test(arguments: OverMargins.allCases) func whatLiesOverAMarginTakesNothingAndEndsThePicture(over: OverMargins) throws {
            // With bars that the list makes room for, its margins are between 60 and 340 too, and rows are placed from 60.
            let list = margins(over, place: over == .inset ? 3_950 : 4_010)
            defer { list.close() }
            let edge: CGFloat = over == .half ? 30 : 60
            // With a bar that the list makes room for, the row beside the upper one starts at 50, the last one ends at 350.
            let offset = place(list)
            for y in [1, edge - 1, 401 - edge, 399] {
                #expect(press(list, CGPoint(x: 40, y: y)) == nil, "under a bar at \(y)")
                #expect(try edges(list).seenList == nil, "nothing is left of the press at \(y)")
            }
            for y in [edge + 1, edge + 5, 399 - edge, 395 - edge] {
                let row = Int((y + offset) / 40), top = CGFloat(row) * 40 - offset
                let taken = press(list, CGPoint(x: 40, y: y))
                #expect(isNear(taken, row, from: max(edge, top), to: min(400 - edge, top + 40)), "beside the bar at \(y): \(taken as Any)")
            }
        }

        /// How often the window is asked: at the press, and then at further movements of the same drag.
        private func searches(_ list: ShownList, _ y: CGFloat) throws -> (atThePress: Int, later: Int) {
            let edges = try edges(list), before = edges.searches, start = CGPoint(x: 40, y: y)
            list.state.drag(from: start, to: CGPoint(x: 40, y: y + 5), takesPicture: true)
            #expect(list.state.held != nil)
            let atThePress = edges.searches - before
            // Where it was taken, and between the margins.
            for to in [y + 5, y, 200, 100] as [CGFloat] { list.drag(start, CGPoint(x: 40, y: to)) }
            let later = edges.searches - before - atThePress
            list.state.cancel()
            list.state.ended(press: list.state.press)
            return (atThePress, later)
        }

        /// The list is looked for once in a drag. Only a press on a row that lies in a margin asks what is over that: at each
        /// height that is looked at, in steps of 8 points, and only on the sides the row reaches into. Across a list 300 wide
        /// a height takes 13 places, across a wide one 24.
        @Test(arguments: [(300, [66, 66, 66, 40, 92]), (1_000, [121, 121, 121, 73, 169])] as [(CGFloat, [Int])])
        func theWindowIsAskedNoMoreOftenThanNeeded(width: CGFloat, expected: [Int]) throws {
            let list = margins(width: width)
            defer { list.close() }
            // Between the margins: as before, nothing at the press and one search as soon as the row is dimmed.
            let between = try searches(list, 200)
            #expect(between.atThePress == 0 && between.later == 1, "\(between)")
            var counts: [Int] = []
            for y in [15, 45, 65, 345, 370] as [CGFloat] {
                let margin = try searches(list, y)
                #expect(margin.later == 0, "at \(y): \(margin)")
                counts.append(margin.atThePress)
            }
            // The one for the list, and for the rows from -10 to 30, 30 to 70 (pressed in the margin and beside it), 310 to
            // 350 and 350 to 390.
            #expect(counts == expected, "\(counts)")
        }

        /// Beside the round button: between the margins and in one, below it and at its height.
        @Test(arguments: [(300, [80, 138, 15]), (1_000, [163, 261, 27])] as [(CGFloat, [Int])])
        func aPressBesideARoundButtonAsksThisOften(width: CGFloat, expected: [Int]) throws {
            let list = margins(floating: .button, place: 4_000, width: width)
            defer { list.close() }
            let counts = try [325, 390, 345].map { try searches(list, $0).atThePress }
            #expect(counts == expected, "\(counts)")
        }

        @Test func aPressBesideAFloatingBarAsksThisOften() throws {
            let list = margins(floating: .bar, place: 4_000)
            defer { list.close() }
            let margin = try searches(list, 55)
            // From between the margins into one the list is looked at again, as before.
            #expect(margin.atThePress == 81 && margin.later == 1, "\(margin)")
        }

        /// Into the upper and into the lower margin, with nothing there and beside the round button.
        @Test(arguments: [(300, [104, 104, 66, 66]), (1_000, [192, 192, 138, 138])] as [(CGFloat, [Int])])
        func aPulseThatReachesIntoAMarginAsksThisOften(width: CGFloat, expected: [Int]) async throws {
            var counts: [Int] = []
            for floating in [nil, Floating.button] {
                for isLow in [false, true] {
                    let dropped = try await droppedAcross(isLow: isLow, floating: floating, width: width)
                    defer { dropped.list.close() }
                    #expect(dropped.atTheDrop == 0)
                    counts.append(dropped.ofThePulse)
                }
            }
            #expect(counts == expected, "\(counts)")
        }

        /// A list with no margins has rows that are cut off at its edges. Nothing is asked about margins it does not have.
        @Test func aRowThatIsCutOffWithNoMarginsAsksOnce() throws {
            let list = ShownList(.long())
            defer { list.close() }
            list.scroll(to: 4_010)
            list.settle()
            let edges = try edges(list), before = edges.searches
            list.drag(CGPoint(x: 40, y: 5), CGPoint(x: 40, y: 200))
            #expect(list.state.held != nil && edges.searches - before == 1 && (list.state.picture?.size.height ?? 40) < 40)
            list.state.cancel()
        }

        /// A locked item, and one with a handle beside it, are no other in a margin.
        @Test func locksAndHandlesHoldInAMargin() throws {
            var items = (0..<200).map { Item(id: $0) }
            items[101].isLocked = true
            let locked = margins(items: items)
            defer { locked.close() }
            #expect(press(locked, CGPoint(x: 40, y: 45)) == nil)
            #expect(try edges(locked).seenList == nil, "nothing is left of the press")
            #expect(press(locked, CGPoint(x: 40, y: 5))?.item == 100)

            let state = DragState<Int, Int>()
            let handled = ShownList(Model([Part(id: 0, items: (0..<200).map { Item(id: $0) })])) { model, _ in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(model.parts[0].items, in: 0) { _ in
                            HStack(spacing: 0) {
                                Spacer()
                                Color.gray.frame(width: 40, height: 40).lazyReorderHandle()
                            }
                        }
                    }
                }
                .contentMargins(.vertical, 60)
                .scrollIndicators(.never)
                .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0], pulse: false, move: { _ in }, picture: nil, state: state))
            }
            defer { handled.close() }
            handled.scroll(to: 4_010)
            handled.settle()
            for (x, isTaken) in [(40.0, false), (280, true)] {
                state.drag(from: CGPoint(x: x, y: 45), to: CGPoint(x: x, y: 200), takesPicture: true)
                #expect(state.held == (isTaken ? 101 : nil) && (!isTaken || state.picture?.size.height == 40), "at \(x)")
                state.cancel()
                state.ended(press: state.press)
            }
        }

        /// A row may scroll something of its own: the list is still the one it is in.
        @Test func aRowThatScrollsSomethingItselfIsTakenFromAMargin() {
            let state = DragState<Int, Int>()
            let list = ShownList(Model([])) { _, _ in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach((0..<200).map { Item(id: $0) }, in: 0) { item in
                            ScrollView(.horizontal) { Text(String(repeating: "\(item.id) ", count: 200)).fixedSize() }.frame(height: 40)
                        }
                    }
                }
                .contentMargins(.vertical, 60)
                .scrollIndicators(.never)
                .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0], pulse: false, move: { _ in }, picture: nil, state: state))
            }
            defer { list.close() }
            list.scroll(to: 4_010)
            list.settle()
            for y in [5, 45, 370] as [CGFloat] {
                state.drag(from: CGPoint(x: 40, y: y), to: CGPoint(x: 40, y: 200), takesPicture: true)
                #expect(state.held == 100 + Int((y + 10) / 40) && (state.picture?.size.height ?? 0) >= 30, "at \(y): \(state.held as Any)")
                state.cancel()
                state.ended(press: state.press)
            }
        }

        /// Where two lists meet, the rows that one has built beyond its edge lie where the other one is seen.
        @Test func whereTwoListsMeetTheRowOfTheListUnderThePressIsTaken() throws {
            let state = DragState<Int, Int>()
            let model = Model([Part(id: 0, items: (500..<600).map { Item(id: $0) }), Part(id: 1, items: (0..<100).map { Item(id: $0) })])
            let list = ShownList(model) { model, _ in StackedLists(model: model, state: state) }
            defer { list.close() }
            func scrollers(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollers) }
            let lists = scrollers(list.view).sorted { $0.convert($0.bounds, to: list.view).minY < $1.convert($1.bounds, to: list.view).minY }
            #expect(lists.count == 2)
            // The upper list has built a row beyond the edge they share: there a row of each lies under the pointer.
            for (scroller, y) in zip(lists, [1_020, 1_010] as [CGFloat]) {
                scroller.contentView.scroll(to: CGPoint(x: 0, y: y))
                scroller.reflectScrolledClipView(scroller.contentView)
            }
            list.settle()
            func under(_ y: CGFloat) -> [Int] { state.links.values.compactMap(\.row).filter { $0.frame.minY <= y && $0.frame.maxY > y }.map(\.id).sorted() }
            #expect(under(210) == [25, 530], "\(under(210))")
            func press(_ y: CGFloat) -> (item: Int?, height: CGFloat?) {
                state.drag(from: CGPoint(x: 40, y: y), to: CGPoint(x: 40, y: 100), takesPicture: true)
                defer {
                    state.cancel()
                    state.ended(press: state.press)
                    list.settle(1)
                }
                return (state.held, state.picture?.size.height)
            }
            // The lower margin of the upper list, and the upper one of the lower list.
            let upper = press(185), lower = press(210)
            #expect(upper.item == 530 && upper.height == 20, "\(upper)")
            #expect(lower.item == 25 && lower.height == 30, "\(lower)")
            // Refused: locked by now. The list of that press is forgotten.
            list.model.parts[1].items[25].isLocked = true
            list.settle()
            state.drag(from: CGPoint(x: 40, y: 210), to: CGPoint(x: 40, y: 300), takesPicture: true)
            #expect(state.held == nil && state.stage?.edges.seenList == nil, "\(state.held as Any)")
            state.ended(press: state.press)
            // The next drag, in the other list, knows nothing of it.
            state.drag(from: CGPoint(x: 40, y: 10), to: CGPoint(x: 40, y: 100), takesPicture: true)
            list.settle()
            state.drag(from: CGPoint(x: 40, y: 10), to: CGPoint(x: 40, y: 100), takesPicture: true)
            #expect(state.held == 525 && state.stage?.edges.seenList?.minY == 0 && state.stage?.edges.isInFirstList == true, "\(state.held as Any)")
            state.cancel()
        }

        @Test func aToolbarTakesNoPressAndNoLine() throws {
            let state = DragState<Int, Int>()
            let rows = ScrollView {
                LazyVStack(spacing: 0) {
                    LazyReorderForEach((0..<200).map { Item(id: $0) }, in: 0) { Text("\($0.id)").frame(maxWidth: .infinity).frame(height: 40) }
                }
            }
            // Around both, and on under the toolbar, as the list is: so the toolbar lies over a part of the container.
            let list = NavigationSplitView { Text("side") } detail: { rows.contentMargins(.vertical, 60).toolbar { Button("One") {} } }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0], pulse: false, move: { _ in }, picture: nil, state: state))
                .ignoresSafeArea()
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: list)
            host.sizingOptions = []
            host.sceneBridgingOptions = [.all]
            window.contentView = host
            defer { window.contentView = nil }
            func settle() {
                turnUntil("the list is placed", still: 20, seen: { Seen(state) }, isSo: { !state.links.isEmpty }) { host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
            }
            settle()
            func scrollers(_ view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollers) }
            let stage = try #require(state.stage)
            let scroller = try #require(scrollers(host).first { ($0.documentView?.frame.height ?? 0) > 2_000 }), clip = scroller.contentView
            clip.scroll(to: CGPoint(x: 0, y: 4_010))
            scroller.reflectScrolledClipView(clip)
            settle()
            // Below the toolbar, where the list is seen with its margin.
            let top = stage.convert(clip.bounds, from: clip).minY + scroller.safeAreaInsets.top
            let x = stage.convert(clip.bounds, from: clip).midX
            #expect(top > 20 && scroller.contentInsets.top == scroller.safeAreaInsets.top + 60)
            state.drag(from: CGPoint(x: x, y: top - 5), to: CGPoint(x: x, y: 200), takesPicture: true)
            #expect(state.held == nil && stage.edges.seenList == nil, "\(state.held as Any)")
            state.ended(press: state.press)
            let start = CGPoint(x: x, y: top + 3)
            state.drag(from: start, to: CGPoint(x: x, y: 200), takesPicture: true)
            let picture = try #require(state.picture), row = try #require(state.held.flatMap { state.links[$0]?.row?.frame })
            #expect(abs(start.y - picture.grip.y - max(top, row.minY)) <= 0.5, "\(picture.grip) \(row), seen from \(top)")
            #expect(abs(start.y - picture.grip.y + picture.size.height - row.maxY) <= 0.5)
            state.cancel()
            state.ended(press: state.press)
            // With a row that starts 10 points under the toolbar, held and moved toward its start: the line stays below.
            clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + row.minY - (top - 10)))
            scroller.reflectScrolledClipView(clip)
            settle()
            for _ in 0..<2 { state.drag(from: CGPoint(x: x, y: top + 5), to: CGPoint(x: x, y: top + 1), takesPicture: true) }
            let held = try #require(state.held.flatMap { state.links[$0]?.row?.frame }), line = try #require(state.line)
            #expect(abs(held.minY - (top - 10)) <= 0.5, "\(held), seen from \(top)")
            #expect(abs(line.minY - top) <= 0.5, "\(line), seen from \(top)")
            state.cancel()
        }

        // MARK: A drop where it was taken

        /// Rows wholly and half in the upper margin, then in the lower one, each pressed in the margin.
        @Test(arguments: [15, 35, 45, 55, 345, 370] as [CGFloat], [false, true]) func aDropWhereItWasTakenMovesNothing(y: CGFloat, isScrollDisabled: Bool) {
            for isFarAway in [false, true] {
                let list = margins(isScrollDisabled: isScrollDisabled)
                defer { list.close() }
                let order = list.model.parts[0].items.map(\.id), start = CGPoint(x: 40, y: y), item = 100 + Int((y + 10) / 40)
                list.drag(start, CGPoint(x: 40, y: y + 5))
                #expect(list.state.held == item)
                if isFarAway {
                    list.drag(start, CGPoint(x: 40, y: 200))
                    list.drag(start, start)
                }
                // Before or after its own row, also in a margin, as far as the list is seen.
                let row = list.state.links[item]?.row?.frame ?? .null, pointer = isFarAway ? y : y + 5
                let line = min(max(pointer < row.midY ? row.minY : row.maxY, 1), 399)
                #expect(abs((list.state.line?.midY ?? -1) - line) < 0.6, "the line at \(list.state.line as Any), not at \(line)")
                list.drop(start)
                list.turn()
                #expect(list.model.moves.isEmpty, "far away first: \(isFarAway), told \(list.model.moves)")
                #expect(list.model.parts[0].items.map(\.id) == order)
                #expect(list.state.held == nil && list.state.line == nil && list.state.picture == nil && list.state.stage?.heldLayer == nil)
                #expect(list.state.links.values.allSatisfy { $0.isDimmed != true })
            }
        }

        /// Over another row in a margin it is as at the edge of the rows between the margins.
        @Test(arguments: [(200, 15, 105, 102), (15, 345, 100, 109), (370, 45, 109, 102)] as [(CGFloat, CGFloat, Int, Int)])
        func aDropOverAnotherRowInAMarginIsToldAsAtItsEdge(from: CGFloat, to: CGFloat, item: Int, before: Int) {
            let list = margins()
            defer { list.close() }
            list.drag(CGPoint(x: 40, y: from), CGPoint(x: 40, y: to))
            list.drop(CGPoint(x: 40, y: to))
            #expect(list.model.moves == [LazyReorderMove(item: item, group: 0, before: before)], "\(list.model.moves)")
        }

        /// The empty group under the pointer wins over the held item's own row above it, also in the margin.
        @Test func anEmptyGroupInAMarginTakesTheItem() {
            let model = Model([Part(id: 0, items: (0..<20).map { Item(id: $0) }), Part(id: 1, items: [])])
            let list = ShownList(model) { MarginSpaces(model: $0, state: $1) }
            defer { list.close() }
            // Row 19 from 290 to 330, the empty group from there to 530, the margin from 340.
            list.scroll(to: 470)
            list.settle()
            let start = CGPoint(x: 40, y: 310), point = CGPoint(x: 40, y: 370)
            list.drag(start, point)
            #expect(list.state.held == 19 && list.state.links[19]?.row?.frame.maxY == 330)
            list.drop(point)
            #expect(list.model.moves == [LazyReorderMove(item: 19, group: 1, before: nil)], "\(list.model.moves)")
        }

        private func item(_ list: ShownList, at top: CGFloat) throws -> Int {
            try #require(list.state.links.first { $0.value.row.map { abs($0.frame.minY - top) <= 0.5 } == true }?.key, "no row at \(top)")
        }

        /// Drops and expects that nothing moved, with the line at a height before.
        private func dropsOnItsPlace(_ list: ShownList, _ point: CGPoint, line: CGFloat) {
            let order = list.model.parts[0].items.map(\.id)
            #expect(abs((list.state.line?.midY ?? -1) - line) < 0.6, "the line at \(list.state.line as Any), not at \(line)")
            list.drop(point)
            list.turn()
            #expect(list.model.moves.isEmpty && list.model.parts[0].items.map(\.id) == order, "told \(list.model.moves)")
        }

        /// Rows 8 points apart, one half in a margin: the space beside it, nearer to it than to the next one, is its place too.
        @Test(arguments: [false, true]) func theSpaceBesideTheItemsRowMeansItsPlace(isLow: Bool) throws {
            let list = margins(place: isLow ? 4_822 : 4_818, spacing: 8)
            defer { list.close() }
            let item = try item(list, at: isLow ? 370 : -10), start = CGPoint(x: 40, y: isLow ? 372 : 28), point = CGPoint(x: 40, y: isLow ? 367 : 33)
            list.drag(start, point)
            #expect(list.state.held == item)
            dropsOnItsPlace(list, point, line: isLow ? 366 : 34)
        }

        @Test(arguments: [false, true]) func theEmptyMarginBeyondTheEndOfTheListIsThePlaceOfTheRowThere(isLow: Bool) throws {
            // At the start the first row is at 60, at the end the last one ends at 340.
            let list = margins(place: isLow ? 7_660 : -60)
            defer { list.close() }
            let item = isLow ? 199 : 0, start = CGPoint(x: 40, y: isLow ? 320 : 80), point = CGPoint(x: 40, y: isLow ? 390 : 10)
            list.drag(start, point)
            #expect(list.state.held == item)
            dropsOnItsPlace(list, point, line: isLow ? 340 : 60)
        }

        /// A bar that the list makes room for lies from 0 to 60, and from 340: the line is never on it.
        @Test(arguments: [false, true]) func theLineStaysBesideABarTheListMakesRoomFor(isLow: Bool) throws {
            // A row there is from 50 to 90, or from 310 to 350.
            let list = margins(.inset, place: isLow ? 3_970 : 3_990)
            defer { list.close() }
            let start = CGPoint(x: 40, y: isLow ? 330 : 70), point = CGPoint(x: 40, y: isLow ? 335 : 65)
            list.drag(start, point)
            #expect(try list.state.held == item(list, at: isLow ? 310 : 50))
            let line = try #require(list.state.line)
            #expect(line.minY >= 60 && line.maxY <= 340, "on a bar: \(line)")
            dropsOnItsPlace(list, point, line: isLow ? 339 : 61)
        }

        // MARK: What floats over a margin

        /// Whether the picture that is shown has only rows in it, at the columns where something floats.
        private func isOnlyRows(_ list: ShownList) throws -> Bool {
            let image = NSBitmapImageRep(cgImage: try #require(list.state.stage?.heldImage)), scale = image.pixelsWide / 300
            return (0..<image.pixelsHigh).allSatisfy { y in
                [150, 250, 270].allSatisfy { x in
                    image.colorAt(x: x * scale, y: y).map { $0.redComponent > 0.9 && $0.greenComponent > 0.9 && $0.blueComponent > 0.9 } ?? false
                }
            }
        }

        /// With the list at 4,000 row `100 + k` starts at `40 k`.
        private func pressFloating(_ floating: Floating, _ y: CGFloat, from top: CGFloat, to bottom: CGFloat) throws {
            let list = margins(floating: floating, place: 4_000)
            defer { list.close() }
            let item = 100 + Int(y / 40), point = CGPoint(x: 40, y: y)
            list.drag(point, CGPoint(x: 40, y: 200))
            #expect(list.state.held == item, "at \(y)")
            let picture = try #require(list.state.picture, "at \(y)")
            #expect(picture.grip.y.isFinite && picture.grip.y >= -0.5 && picture.grip.y <= picture.size.height + 0.5, "at \(y): \(picture.grip) in \(picture.size)")
            #expect(abs(y - picture.grip.y - top) <= 0.5 && abs(y - picture.grip.y + picture.size.height - bottom) <= 0.5, "at \(y): from \(y - picture.grip.y), \(picture.size.height) high")
            #expect(try isOnlyRows(list), "something that floats is in the picture at \(y)")
            list.state.cancel()
        }

        @Test(arguments: [(4, 0, 8), (55, 48, 80), (70, 48, 80), (330, 320, 352), (345, 320, 352), (396, 392, 400)] as [(CGFloat, CGFloat, CGFloat)])
        func theFloatingBarIsNotInThePicture(y: CGFloat, top: CGFloat, bottom: CGFloat) throws {
            try pressFloating(.bar, y, from: top, to: bottom)
        }

        @Test(arguments: [Floating.middle, .side], [(10, 0, 30), (55, 50, 80), (70, 50, 80), (330, 320, 350), (345, 320, 350), (380, 370, 400)] as [(CGFloat, CGFloat, CGFloat)])
        func aNarrowThingThatFloatsIsNotInThePicture(floating: Floating, press: (y: CGFloat, top: CGFloat, bottom: CGFloat)) throws {
            try pressFloating(floating, press.y, from: press.top, to: press.bottom)
        }

        /// Rows wholly and half in each margin, pressed at the height of the thing and beside it: the row is taken, and the
        /// picture has the pressed point in it, and then also what floats there.
        @Test(arguments: [Floating.middle, .side], [(35, 0, 40), (45, 40, 80), (355, 320, 360), (365, 360, 400)] as [(CGFloat, CGFloat, CGFloat)])
        func besideAFloatingThingAtItsHeight(floating: Floating, press: (y: CGFloat, top: CGFloat, bottom: CGFloat)) throws {
            let list = margins(floating: floating, place: 4_000)
            defer { list.close() }
            let point = CGPoint(x: 40, y: press.y)
            list.drag(point, CGPoint(x: 40, y: 200))
            #expect(list.state.held == 100 + Int(press.y / 40), "at \(press.y)")
            let picture = try #require(list.state.picture, "at \(press.y)")
            #expect(picture.grip.y.isFinite && picture.grip.y >= 0 && picture.grip.y <= picture.size.height, "\(picture.grip) in \(picture.size)")
            #expect(isNear(Taken(item: 0, top: press.y - picture.grip.y, height: picture.size.height), 0, from: press.top, to: press.bottom))
            list.state.cancel()
        }

        @Test(arguments: [Floating.middle, .side], [35, 45, 355, 365] as [CGFloat]) func aPressOnAFloatingThingTakesNothing(floating: Floating, y: CGFloat) throws {
            let list = margins(floating: floating, place: 4_000)
            defer { list.close() }
            #expect(press(list, CGPoint(x: floating == .middle ? 150 : 260, y: y)) == nil)
            #expect(try edges(list).seenList == nil, "nothing is left of the press")
        }

        /// The round button is 44 wide at the right side. Rows pressed beside it, above or below its height, end at it: up
        /// to the last points of its round edge. Between the margins nothing is asked, so it may be in the picture there.
        /// Pressed at its height the picture has what lies beside the pressed point.
        @Test(arguments: [
            (325, 108, 320, 340), (390, 109, 376, 400), (10, 100, 0, 24), (75, 101, 60, 80), (345, 108, 320, 360), (45, 101, 40, 80),
        ] as [(CGFloat, Int, CGFloat, CGFloat)])
        func aRoundButtonIsNotInThePicture(y: CGFloat, item: Int, top: CGFloat, bottom: CGFloat) {
            let list = margins(floating: .button, place: 4_000)
            defer { list.close() }
            let taken = press(list, CGPoint(x: 40, y: y))
            #expect(isNear(taken, item, from: top, to: bottom, within: 2), "at \(y): \(taken as Any)")
        }

        /// A strip over all of the height: a row half in a margin, pressed between the margins, is whole in the picture.
        @Test(arguments: [(65, 101, 30, 70), (320, 108, 310, 350), (35, 101, 30, 70)] as [(CGFloat, Int, CGFloat, CGFloat)])
        func aRowBesideAStripIsWholeInThePicture(y: CGFloat, item: Int, top: CGFloat, bottom: CGFloat) {
            let list = margins(floating: .strip)
            defer { list.close() }
            let taken = press(list, CGPoint(x: 40, y: y))
            #expect(isNear(taken, item, from: top, to: bottom), "at \(y): \(taken as Any)")
        }

        // MARK: A row that was scrolled into a margin

        /// Step by step, as with the wheel: the row is taken there as one that was built there.
        @Test(arguments: [false, true]) func aRowThatIsScrolledIntoAMarginIsTaken(isLow: Bool) {
            let list = margins(place: isLow ? 4_070 : 3_950)
            defer { list.close() }
            for place in stride(from: isLow ? 4_070 : 3_950, through: 4_010, by: isLow ? -5 : 5) as StrideThrough<CGFloat> {
                list.scroll(to: place)
            }
            list.settle()
            #expect(place(list) == 4_010)
            let y: CGFloat = isLow ? 370 : 15
            let taken = press(list, CGPoint(x: 40, y: y))
            #expect(isNear(taken, isLow ? 109 : 100, from: isLow ? 350 : 0, to: isLow ? 390 : 30), "\(taken as Any)")
        }

        // MARK: The pulse

        /// The pulse of a drop beside a row that starts or ends at the edge of the part between the margins, so that the
        /// item lands in the margin as a whole.
        private func droppedIntoMargin(isLow: Bool) async throws -> (list: ShownList, item: Int, stand: EdgeScroller.Stand) {
            let list = margins(), top: CGFloat = isLow ? 310 : 60
            // Row 100 starts at `top` there.
            let there = 100 * 40 - top
            list.scroll(to: there + (isLow ? 1_200 : -1_200))
            list.settle(20)
            let start = CGPoint(x: 40, y: 200), point = CGPoint(x: 40, y: isLow ? 337 : 63)
            list.drag(start, point)
            let item = try #require(list.state.held)
            list.scroll(to: there)
            list.settle()
            for _ in 0..<3 {
                guard let frame = list.state.links[100]?.row?.frame, abs(frame.minY - top) > 0.5 else { break }
                list.scroll(to: place(list) + frame.minY - top)
                list.settle()
            }
            #expect(list.state.links[100]?.row.map { abs($0.frame.minY - top) <= 0.5 } == true, "row 100 is not at \(top) after 3 scrolls: \(list.state.links[100]?.row?.frame as Any)")
            list.drag(start, point)
            let stand = try #require(try edges(list).stand)
            list.drop(point)
            list.turn()
            try await list.waitForLater("the pulse of the drop is there") { list.state.stage?.pulses.isEmpty == false }
            return (list, item, stand)
        }

        /// Cut off at the edge of the list as it is seen, also when the list scrolls on during the pulse.
        @Test(arguments: [false, true]) func anItemThatLandsInAMarginHasItsPulseThere(isLow: Bool) async throws {
            let (list, item, stand) = try await droppedIntoMargin(isLow: isLow)
            defer { list.close() }
            let row = try #require(list.state.links[item]?.row?.frame), stage = try #require(list.state.stage)
            #expect(isLow ? row.minY >= 340 : row.maxY <= 60, "not wholly in the margin: \(row)")
            #expect(stage.pulses.map(\.row) == [row])
            // The margin it does not reach into counts as none.
            let area = CGRect(x: 0, y: isLow ? 60 : 0, width: 300, height: 340)
            #expect(stage.pulses.map(\.area) == [area], "\(stage.pulses.map(\.area))")
            // Once more, held back from the window server, which throws away the animations of a window that is not shown.
            CATransaction.begin()
            defer { CATransaction.commit() }
            list.state.pulse(around: item, since: CACurrentMediaTime(), in: stand)
            let pulse = try #require(list.state.pulses[item]?.band), clip = pulse.clipLayer, band = try #require(clip.sublayers?.first)
            list.scroll(to: place(list) + (isLow ? 3 : -3))
            list.settle(2)
            let now = try #require(list.state.links[item]?.row?.frame)
            #expect(abs(now.minY - row.minY) > 2, "it did not move")
            #expect(clip.superlayer != nil && clip.frame.minY == area.minY && clip.frame.height == 340, "\(clip.frame)")
            #expect(abs(clip.frame.minY + band.position.y - now.midY) < 0.6)
        }

        /// A drop from the middle of the list to beside a row across an edge of the part between the margins, so that the
        /// item reaches into that margin. With how often the window was asked for the drop, and for its pulse.
        private func droppedAcross(
            isLow: Bool, over: OverMargins? = nil, floating: Floating? = nil, width: CGFloat = 300
        ) async throws -> (list: ShownList, row: CGRect, atTheDrop: Int, ofThePulse: Int) {
            // With bars that the list makes room for, the part between the margins is from 120 to 280.
            let edge: CGFloat = over == .inset ? (isLow ? 280 : 120) : (isLow ? 340 : 60)
            let top = isLow ? edge - 30 : edge - 10
            let list = margins(over, floating: floating, place: 4_000 - top.truncatingRemainder(dividingBy: 40), width: width)
            let start = CGPoint(x: 40, y: 200), point = CGPoint(x: 40, y: isLow ? edge - 5 : edge + 5)
            list.drag(start, point)
            let item = try #require(list.state.held)
            list.drag(start, point)
            let edges = try edges(list), before = edges.searches
            list.drop(point)
            list.turn()
            let atTheDrop = edges.searches - before
            try await list.waitForLater("the pulse of the drop is there") { list.state.stage?.pulses.isEmpty == false }
            let row = try #require(list.state.links[item]?.row?.frame)
            #expect(abs(row.minY - top) <= 0.5, "it did not land across the edge: \(row)")
            return (list, row, atTheDrop, edges.searches - before - atTheDrop)
        }

        @Test(arguments: OverMargins.allCases, [false, true]) func thePulseEndsAtWhatLiesOverAMargin(over: OverMargins, isLow: Bool) async throws {
            let dropped = try await droppedAcross(isLow: isLow, over: over)
            defer { dropped.list.close() }
            let edge: CGFloat = over == .half ? 30 : 60, between: ClosedRange<CGFloat> = over == .inset ? 120...280 : 60...340
            let pulse = try #require(dropped.list.state.stage?.pulses.first, "no pulse")
            let top = isLow ? between.lowerBound : edge, bottom = isLow ? 400 - edge : between.upperBound
            #expect(abs(pulse.area.minY - top) <= 0.5 && abs(pulse.area.maxY - bottom) <= 0.5, "\(pulse.area)")
        }

        @Test(arguments: [false, true]) func thePulseEndsAtTheRoundButton(isLow: Bool) async throws {
            let dropped = try await droppedAcross(isLow: isLow, floating: .button)
            defer { dropped.list.close() }
            let pulse = try #require(dropped.list.state.stage?.pulses.first, "no pulse")
            #expect(abs(pulse.area.minY - 60) <= 0.5 && abs(pulse.area.maxY - 340) <= 0.5, "\(pulse.area)")
        }

        /// The pulse grows past the row: a margin right beside the row counts too, one further off is not asked for.
        @Test func aMarginBesideTheRowHasRoomForThePulse() throws {
            let list = margins(place: 4_000)
            defer { list.close() }
            list.drag(CGPoint(x: 40, y: 200), CGPoint(x: 40, y: 210))
            let edges = try edges(list), stand = try #require(edges.stand), area = CGRect(x: 0, y: 60, width: 300, height: 280)
            func look(_ top: CGFloat) -> [CGFloat]? {
                edges.margins(for: area, in: stand, across: CGRect(x: 0, y: top, width: 300, height: 40), areas: [area]).map { [$0.above, $0.below] }
            }
            #expect(look(300) == [0, 60] && look(60) == [60, 0])
            let before = edges.searches
            #expect(look(286) == [0, 0] && look(74) == [0, 0] && edges.searches == before)
            list.state.cancel()
        }

        /// A pulse that is scrolled into a margin it did not reach ends at that margin.
        @Test(arguments: [false, true]) func aDropFarFromTheMarginsAsksNothingForItsPulse(hasBar: Bool) async throws {
            let list = margins(floating: hasBar ? .bar : nil, place: 4_000)
            defer { list.close() }
            let start = CGPoint(x: 40, y: 200), point = CGPoint(x: 40, y: 130)
            list.drag(start, point)
            let item = try #require(list.state.held)
            list.drag(start, point)
            let edges = try edges(list), before = edges.searches, stand = try #require(edges.stand)
            list.drop(point)
            list.turn()
            try await list.waitForLater("the pulse of the drop is there") { list.state.stage?.pulses.isEmpty == false }
            let area = CGRect(x: 0, y: 60, width: 300, height: 280)
            #expect(edges.searches == before && list.state.stage?.pulses.map(\.area) == [area], "\(edges.searches - before)")
            // Once more, held back from the window server, which throws away the animations of a window that is not shown.
            CATransaction.begin()
            defer { CATransaction.commit() }
            list.state.pulse(around: item, since: CACurrentMediaTime(), in: stand)
            let clip = try #require(list.state.pulses[item]?.band).clipLayer
            list.scroll(to: place(list) + 90)
            list.settle(2)
            #expect(list.state.links[item]?.row.map { $0.frame.minY < 60 } == true, "it is not in the margin")
            #expect(clip.superlayer != nil && clip.frame.minY == 60 && clip.frame.height == 280, "\(clip.frame)")
            #expect(edges.searches == before)
        }

        // MARK: The rule

        /// Whether nothing of these lies at a height, with the heights that were asked.
        private final class Covers {
            private let covers: [ClosedRange<CGFloat>]
            private(set) var asked: [CGFloat] = []
            init(_ covers: ClosedRange<CGFloat>...) { self.covers = covers }
            func isSeen(_ y: CGFloat) -> Bool {
                asked.append(y)
                return !covers.contains { $0.contains(y) }
            }
        }

        @Test func howFarAHeightIsSeen() {
            func reach(_ near: CGFloat, _ far: CGFloat, _ covers: Covers) -> CGFloat { EdgeScroller.reach(from: near, to: far, isSeen: covers.isSeen) }
            // No margin: nothing is asked.
            var covers = Covers()
            #expect(reach(60, 60, covers) == 60 && covers.asked.isEmpty)
            // Nothing over it: asked in steps of 8 points at most.
            covers = Covers()
            #expect(reach(60, 0, covers) == 0 && covers.asked.count == 8)
            #expect(zip([60] + covers.asked, covers.asked).allSatisfy { abs($0 - $1) <= 8 })
            #expect(reach(340, 400, Covers()) == 400)
            // A long stretch: wider steps, never more than 16.
            covers = Covers()
            #expect(reach(0, 1_000, covers) == 1_000 && covers.asked.count == 16)
            // A bar at the edge, one that floats, two of them: up to the first.
            #expect(abs(reach(60, 0, Covers(-1...30)) - 30) <= 0.5)
            #expect(abs(reach(340, 400, Covers(372...392)) - 372) <= 0.5)
            #expect(abs(reach(60, 0, Covers(8...38)) - 38) <= 0.5)
            #expect(abs(reach(60, 0, Covers(4...12, 30...40)) - 40) <= 0.5)
            // Over all of it.
            #expect(reach(60, 0, Covers(-1...61)) == 60 && reach(340, 400, Covers(339...401)) == 340)
        }

        /// A row from 0 to 400 in a list whose margins end at 60 and 340, pressed at a height of it.
        private func part(around y: CGFloat, of row: ClosedRange<CGFloat> = 0...400, _ covers: ClosedRange<CGFloat>...) -> ClosedRange<CGFloat>? {
            EdgeScroller.part(of: row, around: y, between: 60...340) { y in !covers.contains { $0.contains(y) } }
        }

        private func isNear(_ part: ClosedRange<CGFloat>?, _ top: CGFloat, _ bottom: CGFloat) -> Bool {
            part.map { abs($0.lowerBound - top) <= 0.5 && abs($0.upperBound - bottom) <= 0.5 } ?? false
        }

        @Test func whatOfARowIsSeenAroundAPress() {
            // No cover: all of it, wherever the press is.
            for y in [0, 15, 59, 60, 200, 339, 340, 399] as [CGFloat] { #expect(part(around: y) == 0...400, "at \(y)") }
            // A bar at each edge.
            #expect(isNear(part(around: 200, -1...30, 370...401), 30, 370))
            // One that floats, pressed inside of it, between it and the edge, and between the margins.
            #expect(isNear(part(around: 50, 8...38), 38, 400))
            #expect(isNear(part(around: 4, 8...38), 0, 8))
            #expect(isNear(part(around: 200, 8...38, 362...392), 38, 362))
            #expect(isNear(part(around: 396, 362...392), 392, 400))
            // Two of them: between them.
            #expect(isNear(part(around: 20, 4...12, 30...40), 12, 30))
            // Pressed where something lies: nothing is found. Between the margins nothing is asked there.
            #expect(part(around: 20, 8...38) == nil && part(around: 370, 362...392) == nil)
            var asked = 0
            #expect(EdgeScroller.part(of: 100...140, around: 120, between: 60...340) { _ in asked += 1; return false } == 100...140 && asked == 0)
            // A row that reaches into one margin only: the other one is not asked.
            var heights: [CGFloat] = []
            #expect(EdgeScroller.part(of: 30...70, around: 65, between: 60...340) { heights.append($0); return true } == 30...70)
            #expect(!heights.isEmpty && heights.allSatisfy { $0 >= 30 && $0 <= 60 }, "\(heights)")
            // A row that lies in a margin as a whole.
            #expect(isNear(part(around: 20, of: 10...50, 30...40), 10, 30))
            #expect(isNear(part(around: 45, of: 10...50, 30...40), 40, 50))
        }

        @Test func theMarginsGoAroundWhatTheRowsSay() {
            let area = CGRect(x: 10, y: 60, width: 200, height: 280)
            #expect(EdgeScroller.Margins(above: 60, below: 30).around(area) == CGRect(x: 10, y: 0, width: 200, height: 370))
            #expect(EdgeScroller.Margins().around(area) == area)
        }
    }
}
