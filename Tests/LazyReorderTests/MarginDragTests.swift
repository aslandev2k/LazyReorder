import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What lies over the upper and lower margin of a list.
enum MarginCover: String, CaseIterable, Sendable {
    /// A bar of the app that the list makes room for.
    case inset
    /// One that simply lies over it, all of the margin or half of it.
    case overlay, half
}

/// Something that floats over each margin, away from the edge of the list.
enum FloatingView: String, CaseIterable, Sendable {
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
    let model: ListModel
    let state: DragState<Int, Int>
    var over: MarginCover?
    var floating: FloatingView?
    var isScrollDisabled = false
    var spacing: CGFloat = 0
    var preview: ((Item) -> Color)?

    var body: some View {
        let list = ScrollView {
            LazyVStack(spacing: spacing) {
                LazyReorderForEach(model.groups[0].items, in: 0, canDrag: { !$0.isLocked }) { TestRow(item: $0, model: model) }
            }
        }
        .contentMargins(.vertical, 60)
        .scrollIndicators(.never)
        covered(list)
            .overlay(alignment: floating?.isAtSide == true ? .topTrailing : .top) { float(.top) }
            .overlay(alignment: floating?.isAtSide == true ? .bottomTrailing : .bottom) { float(.bottom) }
            .modifier(ReorderContainer<Item, Int, Color>(groupIDs: [0], showsDropPulse: true, move: { model.moves.append($0); model.onMove(model, $0) }, preview: preview, state: state))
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
    let model: ListModel
    let state: DragState<Int, Int>

    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.groups) { group in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(group.items, in: group.id, canDrag: { !$0.isLocked }) { TestRow(item: $0, model: model) }
                    }
                }
                .contentMargins(.vertical, 40)
                .scrollIndicators(.never)
                .frame(height: 200)
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }
}

/// Groups with 60 points of margin above and below. An empty one shows a view 200 high.
private struct ListWithMarginsAndTallEmptyGroups: View {
    let model: ListModel
    let state: DragState<Int, Int>

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) } empty: { Color.blue.frame(height: 200) }
                }
            }
        }
        .contentMargins(.vertical, 60)
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }
}

extension HiddenWindowListTests {
    /// Rows are seen in the margins of a list too: they are taken there, with all that is seen of them.
    @Suite struct MarginDragTests {
        /// With the list at 4,010 row `100 + k` starts at `40 k - 10`: rows are seen from 0 to 400, between the margins from 60 to 340.
        private func makeListWithMargins(
            _ over: MarginCover? = nil, floating: FloatingView? = nil, isScrollDisabled: Bool = false, items: [Item]? = nil, preview: ((Item) -> Color)? = nil,
            scrollOffset: CGFloat = 4_010, spacing: CGFloat = 0, width: CGFloat = 300
        ) -> HiddenWindowList {
            let model = ListModel([ItemGroup(id: 0, items: items ?? (0..<200).map { Item(id: $0) })])
            let list = HiddenWindowList(model) { MarginList(model: $0, state: $1, over: over, floating: floating, isScrollDisabled: isScrollDisabled, spacing: spacing, preview: preview) }
            if width != 300 {
                list.window.setContentSize(CGSize(width: width, height: 400))
                list.waitUntilStill(20)
            }
            list.scroll(to: scrollOffset)
            list.waitUntilStill()
            return list
        }

        private func edges(_ list: HiddenWindowList) throws -> EdgeScroller { try #require(list.state.overlay).edgeScroller }
        private func scrollOffset(_ list: HiddenWindowList) -> CGFloat { list.scrollView?.contentView.bounds.minY ?? -1 }

        private struct Taken: Equatable {
            let item: Int
            /// What is seen of its row, from the upper edge of that.
            let top: CGFloat, height: CGFloat
        }

        /// What a press takes, with the picture: where the part of the row in it starts and how high it is. Let go again.
        private func rowTaken(in list: HiddenWindowList, byPressAt point: CGPoint, takesPicture: Bool = true) -> Taken? {
            list.hold(from: point, at: CGPoint(x: point.x, y: 200), takesPicture: takesPicture)
            defer {
                list.state.cancel()
                list.state.dragEnded(pressNumber: list.state.pressNumber)
                list.waitUntilStill(1)
            }
            guard let item = list.state.heldItemID, let picture = list.state.heldPicture else { return nil }
            return Taken(item: item, top: point.y - picture.grabPoint.y, height: picture.size.height)
        }

        private func isNear(_ taken: Taken?, _ item: Int, from top: CGFloat, to bottom: CGFloat, within: CGFloat = 0.5) -> Bool {
            taken.map { $0.item == item && abs($0.top - top) <= within && abs($0.top + $0.height - bottom) <= within } ?? false
        }

        /// The row under each point, with all of it that is in the list.
        @Test func aRowIsTakenFromEveryPartThatIsSeen() {
            let list = makeListWithMargins()
            defer { list.close() }
            let points: [CGFloat] = [0, 5, 29.5, 30.5, 45, 59.5, 60, 65, 130, 310, 338, 339.5, 340, 345, 350.5, 370, 389.5, 390.5, 399.5]
            for y in points {
                let row = Int((y + 10) / 40), top = CGFloat(row) * 40 - 10
                let taken = rowTaken(in: list, byPressAt: CGPoint(x: 40, y: y))
                #expect(isNear(taken, 100 + row, from: max(0, top), to: min(400, top + 40)), "at \(y): \(taken as Any)")
            }
        }

        /// The picture of an app's own is as large as what is seen of the row, and held at the same point of it.
        @Test(arguments: [5, 45, 65, 345, 370] as [CGFloat]) func anAppsOwnPictureIsHeldAlike(y: CGFloat) {
            let list = makeListWithMargins(preview: { _ in Color.blue })
            defer { list.close() }
            let row = Int((y + 10) / 40), top = CGFloat(row) * 40 - 10
            let taken = rowTaken(in: list, byPressAt: CGPoint(x: 40, y: y), takesPicture: false)
            #expect(isNear(taken, 100 + row, from: max(0, top), to: min(400, top + 40)), "\(taken as Any)")
        }

        /// Item 5 is red, at 30 to 70 or at 330 to 370: the picture is all red, and so are both of its ends on screen.
        @Test(arguments: [(170.0, 45.0), (170, 65), (-130, 345), (-130, 335)]) func thePictureAndTheDimmedRowShowAllOfIt(at: (scrollOffset: CGFloat, y: CGFloat)) throws {
            let list = makeListWithMargins(scrollOffset: at.scrollOffset)
            defer { list.close() }
            let top: CGFloat = at.y < 200 ? 30 : 330
            list.hold(from: CGPoint(x: 40, y: at.y), at: CGPoint(x: 40, y: 200))
            #expect(list.state.heldItemID == 5)
            let image = NSBitmapImageRep(cgImage: try #require(list.state.overlay?.shownPicture)), scale = image.pixelsWide / 300
            #expect(image.pixelsHigh == 40 * scale, "\(image.pixelsHigh)")
            for y in [1, 10 * scale, 30 * scale, image.pixelsHigh - 2] {
                let color = try #require(image.colorAt(x: image.pixelsWide - 10, y: y))
                #expect(color.redComponent > 0.7 && color.greenComponent < 0.4 && color.alphaComponent > 0.8, "\(y): \(color)")
            }
            // The line is where the item would land, away from the row.
            #expect(list.pixelRows(of: .dimmedRed) == Int(top)...Int(top) + 39, "\(list.pixelRows(of: .dimmedRed) as Any)")
        }

        @Test(arguments: MarginCover.allCases) func whatLiesOverAMarginTakesNothingAndEndsThePicture(over: MarginCover) throws {
            // With bars that the list makes room for, its margins are between 60 and 340 too, and rows are placed from 60.
            let list = makeListWithMargins(over, scrollOffset: over == .inset ? 3_950 : 4_010)
            defer { list.close() }
            let edge: CGFloat = over == .half ? 30 : 60
            // With a bar that the list makes room for, the row beside the upper one starts at 50, the last one ends at 350.
            let offset = scrollOffset(list)
            for y in [1, edge - 1, 401 - edge, 399] {
                #expect(rowTaken(in: list, byPressAt: CGPoint(x: 40, y: y)) == nil, "under a bar at \(y)")
                #expect(try edges(list).viewportWithMargins == nil, "nothing is left of the press at \(y)")
            }
            for y in [edge + 1, edge + 5, 399 - edge, 395 - edge] {
                let row = Int((y + offset) / 40), top = CGFloat(row) * 40 - offset
                let taken = rowTaken(in: list, byPressAt: CGPoint(x: 40, y: y))
                #expect(isNear(taken, row, from: max(edge, top), to: min(400 - edge, top + 40)), "beside the bar at \(y): \(taken as Any)")
            }
        }

        /// How often the window is asked: at the press, and then at further movements of the same drag.
        private func searches(_ list: HiddenWindowList, _ y: CGFloat) throws -> (atThePress: Int, later: Int) {
            let edges = try edges(list), before = edges.searchCount, start = CGPoint(x: 40, y: y)
            list.state.drag(from: start, to: CGPoint(x: 40, y: y + 5), takesPicture: true)
            #expect(list.state.heldItemID != nil)
            let atThePress = edges.searchCount - before
            // Where it was taken, and between the margins.
            for to in [y + 5, y, 200, 100] as [CGFloat] { list.hold(from: start, at: CGPoint(x: 40, y: to)) }
            let later = edges.searchCount - before - atThePress
            list.state.cancel()
            list.state.dragEnded(pressNumber: list.state.pressNumber)
            return (atThePress, later)
        }

        /// The list is looked for once in a drag. Only a press on a row that lies in a margin asks what is over that: at each
        /// height that is looked at, in steps of 8 points, and only on the sides the row reaches into. Across a list 300 wide
        /// a height takes 13 places, across a wide one 24.
        @Test(arguments: [(300, [66, 66, 66, 40, 92]), (1_000, [121, 121, 121, 73, 169])] as [(CGFloat, [Int])])
        func theWindowIsAskedNoMoreOftenThanNeeded(width: CGFloat, expected: [Int]) throws {
            let list = makeListWithMargins(width: width)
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
        func aPressBesideARoundButtonSearchesTheWindowTheExpectedNumberOfTimes(width: CGFloat, expected: [Int]) throws {
            let list = makeListWithMargins(floating: .button, scrollOffset: 4_000, width: width)
            defer { list.close() }
            let counts = try [325, 390, 345].map { try searches(list, $0).atThePress }
            #expect(counts == expected, "\(counts)")
        }

        @Test func aPressBesideAFloatingBarSearchesTheWindowTheExpectedNumberOfTimes() throws {
            let list = makeListWithMargins(floating: .bar, scrollOffset: 4_000)
            defer { list.close() }
            let margin = try searches(list, 55)
            // From between the margins into one the list is looked at again, as before.
            #expect(margin.atThePress == 81 && margin.later == 1, "\(margin)")
        }

        /// Into the upper and into the lower margin, with nothing there and beside the round button.
        @Test(arguments: [(300, [104, 104, 66, 66]), (1_000, [192, 192, 138, 138])] as [(CGFloat, [Int])])
        func aPulseThatReachesIntoAMarginSearchesTheWindowTheExpectedNumberOfTimes(width: CGFloat, expected: [Int]) async throws {
            var counts: [Int] = []
            for floating in [nil, FloatingView.button] {
                for isAtLowerEdge in [false, true] {
                    let dropped = try await dropAcrossMarginEdge(isAtLowerEdge: isAtLowerEdge, floating: floating, width: width)
                    defer { dropped.list.close() }
                    #expect(dropped.atTheDrop == 0)
                    counts.append(dropped.ofThePulse)
                }
            }
            #expect(counts == expected, "\(counts)")
        }

        /// A list with no margins has rows that are cut off at its edges. Nothing is asked about margins it does not have.
        @Test func aRowThatIsCutOffWithNoMarginsAsksOnce() throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.scroll(to: 4_010)
            list.waitUntilStill()
            let edges = try edges(list), before = edges.searchCount
            list.hold(from: CGPoint(x: 40, y: 5), at: CGPoint(x: 40, y: 200))
            #expect(list.state.heldItemID != nil && edges.searchCount - before == 1 && (list.state.heldPicture?.size.height ?? 40) < 40)
            list.state.cancel()
        }

        /// A locked item, and one with a handle beside it, are no other in a margin.
        @Test func locksAndHandlesHoldInAMargin() throws {
            var items = (0..<200).map { Item(id: $0) }
            items[101].isLocked = true
            let locked = makeListWithMargins(items: items)
            defer { locked.close() }
            #expect(rowTaken(in: locked, byPressAt: CGPoint(x: 40, y: 45)) == nil)
            #expect(try edges(locked).viewportWithMargins == nil, "nothing is left of the press")
            #expect(rowTaken(in: locked, byPressAt: CGPoint(x: 40, y: 5))?.item == 100)

            let state = DragState<Int, Int>()
            let handled = HiddenWindowList(ListModel([ItemGroup(id: 0, items: (0..<200).map { Item(id: $0) })])) { model, _ in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(model.groups[0].items, in: 0) { _ in
                            HStack(spacing: 0) {
                                Spacer()
                                Color.gray.frame(width: 40, height: 40).lazyReorderHandle()
                            }
                        }
                    }
                }
                .contentMargins(.vertical, 60)
                .scrollIndicators(.never)
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            }
            defer { handled.close() }
            handled.scroll(to: 4_010)
            handled.waitUntilStill()
            for (x, isTaken) in [(40.0, false), (280, true)] {
                state.drag(from: CGPoint(x: x, y: 45), to: CGPoint(x: x, y: 200), takesPicture: true)
                #expect(state.heldItemID == (isTaken ? 101 : nil) && (!isTaken || state.heldPicture?.size.height == 40), "at \(x)")
                state.cancel()
                state.dragEnded(pressNumber: state.pressNumber)
            }
        }

        /// A row may scroll something of its own: the list is still the one it is in.
        @Test func aRowThatScrollsSomethingItselfIsTakenFromAMargin() {
            let state = DragState<Int, Int>()
            let list = HiddenWindowList(ListModel([])) { _, _ in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach((0..<200).map { Item(id: $0) }, in: 0) { item in
                            ScrollView(.horizontal) { Text(String(repeating: "\(item.id) ", count: 200)).fixedSize() }.frame(height: 40)
                        }
                    }
                }
                .contentMargins(.vertical, 60)
                .scrollIndicators(.never)
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            }
            defer { list.close() }
            list.scroll(to: 4_010)
            list.waitUntilStill()
            for y in [5, 45, 370] as [CGFloat] {
                state.drag(from: CGPoint(x: 40, y: y), to: CGPoint(x: 40, y: 200), takesPicture: true)
                #expect(state.heldItemID == 100 + Int((y + 10) / 40) && (state.heldPicture?.size.height ?? 0) >= 30, "at \(y): \(state.heldItemID as Any)")
                state.cancel()
                state.dragEnded(pressNumber: state.pressNumber)
            }
        }

        /// Where two lists meet, the rows that one has built beyond its edge lie where the other one is seen.
        @Test func whereTwoListsMeetTheRowOfTheListUnderThePressIsTaken() throws {
            let state = DragState<Int, Int>()
            let model = ListModel([ItemGroup(id: 0, items: (500..<600).map { Item(id: $0) }), ItemGroup(id: 1, items: (0..<100).map { Item(id: $0) })])
            let list = HiddenWindowList(model) { model, _ in StackedLists(model: model, state: state) }
            defer { list.close() }
            func scrollViews(in view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews) }
            let lists = scrollViews(in: list.view).sorted { $0.convert($0.bounds, to: list.view).minY < $1.convert($1.bounds, to: list.view).minY }
            #expect(lists.count == 2)
            // The upper list has built a row beyond the edge they share: there a row of each lies under the pointer.
            for (scrollView, y) in zip(lists, [1_020, 1_010] as [CGFloat]) {
                scrollView.contentView.scroll(to: CGPoint(x: 0, y: y))
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
            list.waitUntilStill()
            func under(_ y: CGFloat) -> [Int] { state.rowRecords.values.compactMap(\.row).filter { $0.frame.minY <= y && $0.frame.maxY > y }.map(\.id).sorted() }
            #expect(under(210) == [25, 530], "\(under(210))")
            func rowTakenByPress(_ y: CGFloat) -> (item: Int?, height: CGFloat?) {
                state.drag(from: CGPoint(x: 40, y: y), to: CGPoint(x: 40, y: 100), takesPicture: true)
                defer {
                    state.cancel()
                    state.dragEnded(pressNumber: state.pressNumber)
                    list.waitUntilStill(1)
                }
                return (state.heldItemID, state.heldPicture?.size.height)
            }
            // The lower margin of the upper list, and the upper one of the lower list.
            let upper = rowTakenByPress(185), lower = rowTakenByPress(210)
            #expect(upper.item == 530 && upper.height == 20, "\(upper)")
            #expect(lower.item == 25 && lower.height == 30, "\(lower)")
            // Refused: locked by now. The list of that press is forgotten.
            list.model.groups[1].items[25].isLocked = true
            list.waitUntilStill()
            state.drag(from: CGPoint(x: 40, y: 210), to: CGPoint(x: 40, y: 300), takesPicture: true)
            #expect(state.heldItemID == nil && state.overlay?.edgeScroller.viewportWithMargins == nil, "\(state.heldItemID as Any)")
            state.dragEnded(pressNumber: state.pressNumber)
            // The next drag, in the other list, knows nothing of it.
            state.drag(from: CGPoint(x: 40, y: 10), to: CGPoint(x: 40, y: 100), takesPicture: true)
            list.waitUntilStill()
            state.drag(from: CGPoint(x: 40, y: 10), to: CGPoint(x: 40, y: 100), takesPicture: true)
            #expect(state.heldItemID == 525 && state.overlay?.edgeScroller.viewportWithMargins?.minY == 0 && state.overlay?.edgeScroller.isInFirstList == true, "\(state.heldItemID as Any)")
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
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
                .ignoresSafeArea()
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 400), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: list)
            host.sizingOptions = []
            host.sceneBridgingOptions = [.all]
            window.contentView = host
            defer { window.contentView = nil }
            func waitUntilStill() {
                turnUntil("the list is placed", stillTurns: 20, snapshot: { DragSnapshot(state) }, condition: { !state.rowRecords.isEmpty }) { host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
            }
            waitUntilStill()
            func scrollViews(in view: NSView) -> [NSScrollView] { ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews) }
            let stage = try #require(state.overlay)
            let scrollView = try #require(scrollViews(in: host).first { ($0.documentView?.frame.height ?? 0) > 2_000 }), clip = scrollView.contentView
            clip.scroll(to: CGPoint(x: 0, y: 4_010))
            scrollView.reflectScrolledClipView(clip)
            waitUntilStill()
            // Below the toolbar, where the list is seen with its margin.
            let top = stage.convert(clip.bounds, from: clip).minY + scrollView.safeAreaInsets.top
            let x = stage.convert(clip.bounds, from: clip).midX
            #expect(top > 20 && scrollView.contentInsets.top == scrollView.safeAreaInsets.top + 60)
            state.drag(from: CGPoint(x: x, y: top - 5), to: CGPoint(x: x, y: 200), takesPicture: true)
            #expect(state.heldItemID == nil && stage.edgeScroller.viewportWithMargins == nil, "\(state.heldItemID as Any)")
            state.dragEnded(pressNumber: state.pressNumber)
            let start = CGPoint(x: x, y: top + 3)
            state.drag(from: start, to: CGPoint(x: x, y: 200), takesPicture: true)
            let picture = try #require(state.heldPicture), row = try #require(state.heldItemID.flatMap { state.rowRecords[$0]?.row?.frame })
            #expect(abs(start.y - picture.grabPoint.y - max(top, row.minY)) <= 0.5, "\(picture.grabPoint) \(row), seen from \(top)")
            #expect(abs(start.y - picture.grabPoint.y + picture.size.height - row.maxY) <= 0.5)
            state.cancel()
            state.dragEnded(pressNumber: state.pressNumber)
            // With a row that starts 10 points under the toolbar, held and moved toward its start: the line stays below.
            clip.scroll(to: CGPoint(x: 0, y: clip.bounds.minY + row.minY - (top - 10)))
            scrollView.reflectScrolledClipView(clip)
            waitUntilStill()
            for _ in 0..<2 { state.drag(from: CGPoint(x: x, y: top + 5), to: CGPoint(x: x, y: top + 1), takesPicture: true) }
            let held = try #require(state.heldItemID.flatMap { state.rowRecords[$0]?.row?.frame }), line = try #require(state.line)
            #expect(abs(held.minY - (top - 10)) <= 0.5, "\(held), seen from \(top)")
            #expect(abs(line.minY - top) <= 0.5, "\(line), seen from \(top)")
            state.cancel()
        }

        // MARK: A drop where it was taken

        /// Rows wholly and half in the upper margin, then in the lower one, each pressed in the margin.
        @Test(arguments: [15, 35, 45, 55, 345, 370] as [CGFloat], [false, true]) func aDropWhereItWasTakenMovesNothing(y: CGFloat, isScrollDisabled: Bool) {
            for isFarAway in [false, true] {
                let list = makeListWithMargins(isScrollDisabled: isScrollDisabled)
                defer { list.close() }
                let order = list.model.groups[0].items.map(\.id), start = CGPoint(x: 40, y: y), item = 100 + Int((y + 10) / 40)
                list.hold(from: start, at: CGPoint(x: 40, y: y + 5))
                #expect(list.state.heldItemID == item)
                if isFarAway {
                    list.hold(from: start, at: CGPoint(x: 40, y: 200))
                    list.hold(from: start, at: start)
                }
                // Before or after its own row, also in a margin, as far as the list is seen.
                let row = list.state.rowRecords[item]?.row?.frame ?? .null, pointer = isFarAway ? y : y + 5
                let line = min(max(pointer < row.midY ? row.minY : row.maxY, 1), 399)
                #expect(abs((list.state.line?.midY ?? -1) - line) < 0.6, "the line at \(list.state.line as Any), not at \(line)")
                list.drop(start)
                list.turn()
                #expect(list.model.moves.isEmpty, "far away first: \(isFarAway), told \(list.model.moves)")
                #expect(list.model.groups[0].items.map(\.id) == order)
                #expect(list.state.heldItemID == nil && list.state.line == nil && list.state.heldPicture == nil && list.state.overlay?.shownPictureLayer == nil)
                #expect(list.state.rowRecords.values.allSatisfy { $0.isDimmed != true })
            }
        }

        /// Over another row in a margin it is as at the edge of the rows between the margins.
        @Test(arguments: [(200, 15, 105, 102), (15, 345, 100, 109), (370, 45, 109, 102)] as [(CGFloat, CGFloat, Int, Int)])
        func aDropOverAnotherRowInAMarginIsToldAsAtItsEdge(from: CGFloat, to: CGFloat, item: Int, before: Int) {
            let list = makeListWithMargins()
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: from), at: CGPoint(x: 40, y: to))
            list.drop(CGPoint(x: 40, y: to))
            #expect(list.model.moves == [LazyReorderMove(itemID: item, groupID: 0, nextItemID: before)], "\(list.model.moves)")
        }

        /// The empty group under the pointer wins over the held item's own row above it, also in the margin.
        @Test func anEmptyGroupInAMarginTakesTheItem() {
            let model = ListModel([ItemGroup(id: 0, items: (0..<20).map { Item(id: $0) }), ItemGroup(id: 1, items: [])])
            let list = HiddenWindowList(model) { ListWithMarginsAndTallEmptyGroups(model: $0, state: $1) }
            defer { list.close() }
            // Row 19 from 290 to 330, the empty group from there to 530, the margin from 340.
            list.scroll(to: 470)
            list.waitUntilStill()
            let start = CGPoint(x: 40, y: 310), point = CGPoint(x: 40, y: 370)
            list.hold(from: start, at: point)
            #expect(list.state.heldItemID == 19 && list.state.rowRecords[19]?.row?.frame.maxY == 330)
            list.drop(point)
            #expect(list.model.moves == [LazyReorderMove(itemID: 19, groupID: 1, nextItemID: nil)], "\(list.model.moves)")
        }

        private func item(_ list: HiddenWindowList, at top: CGFloat) throws -> Int {
            try #require(list.state.rowRecords.first { $0.value.row.map { abs($0.frame.minY - top) <= 0.5 } == true }?.key, "no row at \(top)")
        }

        /// Drops and expects that nothing moved, with the line at a height before.
        private func expectDropMovesNothing(_ list: HiddenWindowList, _ point: CGPoint, line: CGFloat) {
            let order = list.model.groups[0].items.map(\.id)
            #expect(abs((list.state.line?.midY ?? -1) - line) < 0.6, "the line at \(list.state.line as Any), not at \(line)")
            list.drop(point)
            list.turn()
            #expect(list.model.moves.isEmpty && list.model.groups[0].items.map(\.id) == order, "told \(list.model.moves)")
        }

        /// Rows 8 points apart, one half in a margin: the space beside it, nearer to it than to the next one, is its place too.
        @Test(arguments: [false, true]) func theSpaceBesideTheItemsRowMeansItsPlace(isAtLowerEdge: Bool) throws {
            let list = makeListWithMargins(scrollOffset: isAtLowerEdge ? 4_822 : 4_818, spacing: 8)
            defer { list.close() }
            let item = try item(list, at: isAtLowerEdge ? 370 : -10), start = CGPoint(x: 40, y: isAtLowerEdge ? 372 : 28), point = CGPoint(x: 40, y: isAtLowerEdge ? 367 : 33)
            list.hold(from: start, at: point)
            #expect(list.state.heldItemID == item)
            expectDropMovesNothing(list, point, line: isAtLowerEdge ? 366 : 34)
        }

        @Test(arguments: [false, true]) func theEmptyMarginBeyondTheEndOfTheListIsThePlaceOfTheRowThere(isAtLowerEdge: Bool) throws {
            // At the start the first row is at 60, at the end the last one ends at 340.
            let list = makeListWithMargins(scrollOffset: isAtLowerEdge ? 7_660 : -60)
            defer { list.close() }
            let item = isAtLowerEdge ? 199 : 0, start = CGPoint(x: 40, y: isAtLowerEdge ? 320 : 80), point = CGPoint(x: 40, y: isAtLowerEdge ? 390 : 10)
            list.hold(from: start, at: point)
            #expect(list.state.heldItemID == item)
            expectDropMovesNothing(list, point, line: isAtLowerEdge ? 340 : 60)
        }

        /// A bar that the list makes room for lies from 0 to 60, and from 340: the line is never on it.
        @Test(arguments: [false, true]) func theLineStaysBesideABarTheListMakesRoomFor(isAtLowerEdge: Bool) throws {
            // A row there is from 50 to 90, or from 310 to 350.
            let list = makeListWithMargins(.inset, scrollOffset: isAtLowerEdge ? 3_970 : 3_990)
            defer { list.close() }
            let start = CGPoint(x: 40, y: isAtLowerEdge ? 330 : 70), point = CGPoint(x: 40, y: isAtLowerEdge ? 335 : 65)
            list.hold(from: start, at: point)
            #expect(try list.state.heldItemID == item(list, at: isAtLowerEdge ? 310 : 50))
            let line = try #require(list.state.line)
            #expect(line.minY >= 60 && line.maxY <= 340, "on a bar: \(line)")
            expectDropMovesNothing(list, point, line: isAtLowerEdge ? 339 : 61)
        }

        // MARK: What floats over a margin

        /// Whether the picture that is shown has only rows in it, at the columns where something floats.
        private func isOnlyRows(_ list: HiddenWindowList) throws -> Bool {
            let image = NSBitmapImageRep(cgImage: try #require(list.state.overlay?.shownPicture)), scale = image.pixelsWide / 300
            return (0..<image.pixelsHigh).allSatisfy { y in
                [150, 250, 270].allSatisfy { x in
                    image.colorAt(x: x * scale, y: y).map { $0.redComponent > 0.9 && $0.greenComponent > 0.9 && $0.blueComponent > 0.9 } ?? false
                }
            }
        }

        /// With the list at 4,000 row `100 + k` starts at `40 k`.
        private func pressFloating(_ floating: FloatingView, _ y: CGFloat, from top: CGFloat, to bottom: CGFloat) throws {
            let list = makeListWithMargins(floating: floating, scrollOffset: 4_000)
            defer { list.close() }
            let item = 100 + Int(y / 40), point = CGPoint(x: 40, y: y)
            list.hold(from: point, at: CGPoint(x: 40, y: 200))
            #expect(list.state.heldItemID == item, "at \(y)")
            let picture = try #require(list.state.heldPicture, "at \(y)")
            #expect(picture.grabPoint.y.isFinite && picture.grabPoint.y >= -0.5 && picture.grabPoint.y <= picture.size.height + 0.5, "at \(y): \(picture.grabPoint) in \(picture.size)")
            #expect(abs(y - picture.grabPoint.y - top) <= 0.5 && abs(y - picture.grabPoint.y + picture.size.height - bottom) <= 0.5, "at \(y): from \(y - picture.grabPoint.y), \(picture.size.height) high")
            #expect(try isOnlyRows(list), "something that floats is in the picture at \(y)")
            list.state.cancel()
        }

        @Test(arguments: [(4, 0, 8), (55, 48, 80), (70, 48, 80), (330, 320, 352), (345, 320, 352), (396, 392, 400)] as [(CGFloat, CGFloat, CGFloat)])
        func theFloatingBarIsNotInThePicture(y: CGFloat, top: CGFloat, bottom: CGFloat) throws {
            try pressFloating(.bar, y, from: top, to: bottom)
        }

        @Test(arguments: [FloatingView.middle, .side], [(10, 0, 30), (55, 50, 80), (70, 50, 80), (330, 320, 350), (345, 320, 350), (380, 370, 400)] as [(CGFloat, CGFloat, CGFloat)])
        func aNarrowThingThatFloatsIsNotInThePicture(floating: FloatingView, pressed: (y: CGFloat, top: CGFloat, bottom: CGFloat)) throws {
            try pressFloating(floating, pressed.y, from: pressed.top, to: pressed.bottom)
        }

        /// Rows wholly and half in each margin, pressed at the height of the thing and beside it: the row is taken, and the
        /// picture has the pressed point in it, and then also what floats there.
        @Test(arguments: [FloatingView.middle, .side], [(35, 0, 40), (45, 40, 80), (355, 320, 360), (365, 360, 400)] as [(CGFloat, CGFloat, CGFloat)])
        func aPressBesideAFloatingThingTakesTheWholeRow(floating: FloatingView, pressed: (y: CGFloat, top: CGFloat, bottom: CGFloat)) throws {
            let list = makeListWithMargins(floating: floating, scrollOffset: 4_000)
            defer { list.close() }
            let point = CGPoint(x: 40, y: pressed.y)
            list.hold(from: point, at: CGPoint(x: 40, y: 200))
            #expect(list.state.heldItemID == 100 + Int(pressed.y / 40), "at \(pressed.y)")
            let picture = try #require(list.state.heldPicture, "at \(pressed.y)")
            #expect(picture.grabPoint.y.isFinite && picture.grabPoint.y >= 0 && picture.grabPoint.y <= picture.size.height, "\(picture.grabPoint) in \(picture.size)")
            #expect(isNear(Taken(item: 0, top: pressed.y - picture.grabPoint.y, height: picture.size.height), 0, from: pressed.top, to: pressed.bottom))
            list.state.cancel()
        }

        @Test(arguments: [FloatingView.middle, .side], [35, 45, 355, 365] as [CGFloat]) func aPressOnAFloatingThingTakesNothing(floating: FloatingView, y: CGFloat) throws {
            let list = makeListWithMargins(floating: floating, scrollOffset: 4_000)
            defer { list.close() }
            #expect(rowTaken(in: list, byPressAt: CGPoint(x: floating == .middle ? 150 : 260, y: y)) == nil)
            #expect(try edges(list).viewportWithMargins == nil, "nothing is left of the press")
        }

        /// The round button is 44 wide at the right side. Rows pressed beside it, above or below its height, end at it: up
        /// to the last points of its round edge. Between the margins nothing is asked, so it may be in the picture there.
        /// Pressed at its height the picture has what lies beside the pressed point.
        @Test(arguments: [
            (325, 108, 320, 340), (390, 109, 376, 400), (10, 100, 0, 24), (75, 101, 60, 80), (345, 108, 320, 360), (45, 101, 40, 80),
        ] as [(CGFloat, Int, CGFloat, CGFloat)])
        func aRoundButtonIsNotInThePicture(y: CGFloat, item: Int, top: CGFloat, bottom: CGFloat) {
            let list = makeListWithMargins(floating: .button, scrollOffset: 4_000)
            defer { list.close() }
            let taken = rowTaken(in: list, byPressAt: CGPoint(x: 40, y: y))
            #expect(isNear(taken, item, from: top, to: bottom, within: 2), "at \(y): \(taken as Any)")
        }

        /// A strip over all of the height: a row half in a margin, pressed between the margins, is whole in the picture.
        @Test(arguments: [(65, 101, 30, 70), (320, 108, 310, 350), (35, 101, 30, 70)] as [(CGFloat, Int, CGFloat, CGFloat)])
        func aRowBesideAStripIsWholeInThePicture(y: CGFloat, item: Int, top: CGFloat, bottom: CGFloat) {
            let list = makeListWithMargins(floating: .strip)
            defer { list.close() }
            let taken = rowTaken(in: list, byPressAt: CGPoint(x: 40, y: y))
            #expect(isNear(taken, item, from: top, to: bottom), "at \(y): \(taken as Any)")
        }

        // MARK: A row that was scrolled into a margin

        /// Step by step, as with the wheel: the row is taken there as one that was built there.
        @Test(arguments: [false, true]) func aRowThatIsScrolledIntoAMarginIsTaken(isAtLowerEdge: Bool) {
            let list = makeListWithMargins(scrollOffset: isAtLowerEdge ? 4_070 : 3_950)
            defer { list.close() }
            for offset in stride(from: isAtLowerEdge ? 4_070 : 3_950, through: 4_010, by: isAtLowerEdge ? -5 : 5) as StrideThrough<CGFloat> {
                list.scroll(to: offset)
            }
            list.waitUntilStill()
            #expect(scrollOffset(list) == 4_010)
            let y: CGFloat = isAtLowerEdge ? 370 : 15
            let taken = rowTaken(in: list, byPressAt: CGPoint(x: 40, y: y))
            #expect(isNear(taken, isAtLowerEdge ? 109 : 100, from: isAtLowerEdge ? 350 : 0, to: isAtLowerEdge ? 390 : 30), "\(taken as Any)")
        }

        // MARK: The pulse

        /// The pulse of a drop beside a row that starts or ends at the edge of the part between the margins, so that the
        /// item lands in the margin as a whole.
        private func dropIntoMargin(isAtLowerEdge: Bool) async throws -> (list: HiddenWindowList, item: Int, stand: EdgeScroller.ScrolledList) {
            let list = makeListWithMargins(), top: CGFloat = isAtLowerEdge ? 310 : 60
            // Row 100 starts at `top` there.
            let offsetOfRow100 = 100 * 40 - top
            list.scroll(to: offsetOfRow100 + (isAtLowerEdge ? 1_200 : -1_200))
            list.waitUntilStill(20)
            let start = CGPoint(x: 40, y: 200), point = CGPoint(x: 40, y: isAtLowerEdge ? 337 : 63)
            list.hold(from: start, at: point)
            let item = try #require(list.state.heldItemID)
            list.scroll(to: offsetOfRow100)
            list.waitUntilStill()
            for _ in 0..<3 {
                guard let frame = list.state.rowRecords[100]?.row?.frame, abs(frame.minY - top) > 0.5 else { break }
                list.scroll(to: scrollOffset(list) + frame.minY - top)
                list.waitUntilStill()
            }
            #expect(list.state.rowRecords[100]?.row.map { abs($0.frame.minY - top) <= 0.5 } == true, "row 100 is not at \(top) after 3 scrolls: \(list.state.rowRecords[100]?.row?.frame as Any)")
            list.hold(from: start, at: point)
            let stand = try #require(try edges(list).scrolledList)
            list.drop(point)
            list.turn()
            try await list.waitForDelayedWork("the pulse of the drop is there") { list.state.overlay?.startedPulses.isEmpty == false }
            return (list, item, stand)
        }

        /// Cut off at the edge of the list as it is seen, also when the list scrolls on during the pulse.
        @Test(arguments: [false, true]) func anItemThatLandsInAMarginHasItsPulseThere(isAtLowerEdge: Bool) async throws {
            let (list, item, stand) = try await dropIntoMargin(isAtLowerEdge: isAtLowerEdge)
            defer { list.close() }
            let row = try #require(list.state.rowRecords[item]?.row?.frame), stage = try #require(list.state.overlay)
            #expect(isAtLowerEdge ? row.minY >= 340 : row.maxY <= 60, "not wholly in the margin: \(row)")
            #expect(stage.startedPulses.map(\.row) == [row])
            // The margin it does not reach into counts as none.
            let area = CGRect(x: 0, y: isAtLowerEdge ? 60 : 0, width: 300, height: 340)
            #expect(stage.startedPulses.map(\.area) == [area], "\(stage.startedPulses.map(\.area))")
            // Once more, held back from the window server, which throws away the animations of a window that is not shown.
            CATransaction.begin()
            defer { CATransaction.commit() }
            list.state.startPulse(around: item, since: CACurrentMediaTime(), in: stand)
            let pulse = try #require(list.state.pulses[item]?.band), clip = pulse.clipLayer, band = try #require(clip.sublayers?.first)
            list.scroll(to: scrollOffset(list) + (isAtLowerEdge ? 3 : -3))
            list.waitUntilStill(2)
            let now = try #require(list.state.rowRecords[item]?.row?.frame)
            #expect(abs(now.minY - row.minY) > 2, "it did not move")
            #expect(clip.superlayer != nil && clip.frame.minY == area.minY && clip.frame.height == 340, "\(clip.frame)")
            #expect(abs(clip.frame.minY + band.position.y - now.midY) < 0.6)
        }

        /// A drop from the middle of the list to beside a row across an edge of the part between the margins, so that the
        /// item reaches into that margin. With how often the window was asked for the drop, and for its pulse.
        private func dropAcrossMarginEdge(
            isAtLowerEdge: Bool, over: MarginCover? = nil, floating: FloatingView? = nil, width: CGFloat = 300
        ) async throws -> (list: HiddenWindowList, row: CGRect, atTheDrop: Int, ofThePulse: Int) {
            // With bars that the list makes room for, the part between the margins is from 120 to 280.
            let edge: CGFloat = over == .inset ? (isAtLowerEdge ? 280 : 120) : (isAtLowerEdge ? 340 : 60)
            let top = isAtLowerEdge ? edge - 30 : edge - 10
            let list = makeListWithMargins(over, floating: floating, scrollOffset: 4_000 - top.truncatingRemainder(dividingBy: 40), width: width)
            let start = CGPoint(x: 40, y: 200), point = CGPoint(x: 40, y: isAtLowerEdge ? edge - 5 : edge + 5)
            list.hold(from: start, at: point)
            let item = try #require(list.state.heldItemID)
            list.hold(from: start, at: point)
            let edges = try edges(list), before = edges.searchCount
            list.drop(point)
            list.turn()
            let atTheDrop = edges.searchCount - before
            try await list.waitForDelayedWork("the pulse of the drop is there") { list.state.overlay?.startedPulses.isEmpty == false }
            let row = try #require(list.state.rowRecords[item]?.row?.frame)
            #expect(abs(row.minY - top) <= 0.5, "it did not land across the edge: \(row)")
            return (list, row, atTheDrop, edges.searchCount - before - atTheDrop)
        }

        @Test(arguments: MarginCover.allCases, [false, true]) func thePulseEndsAtWhatLiesOverAMargin(over: MarginCover, isAtLowerEdge: Bool) async throws {
            let dropped = try await dropAcrossMarginEdge(isAtLowerEdge: isAtLowerEdge, over: over)
            defer { dropped.list.close() }
            let edge: CGFloat = over == .half ? 30 : 60, between: ClosedRange<CGFloat> = over == .inset ? 120...280 : 60...340
            let pulse = try #require(dropped.list.state.overlay?.startedPulses.first, "no pulse")
            let top = isAtLowerEdge ? between.lowerBound : edge, bottom = isAtLowerEdge ? 400 - edge : between.upperBound
            #expect(abs(pulse.area.minY - top) <= 0.5 && abs(pulse.area.maxY - bottom) <= 0.5, "\(pulse.area)")
        }

        @Test(arguments: [false, true]) func thePulseEndsAtTheRoundButton(isAtLowerEdge: Bool) async throws {
            let dropped = try await dropAcrossMarginEdge(isAtLowerEdge: isAtLowerEdge, floating: .button)
            defer { dropped.list.close() }
            let pulse = try #require(dropped.list.state.overlay?.startedPulses.first, "no pulse")
            #expect(abs(pulse.area.minY - 60) <= 0.5 && abs(pulse.area.maxY - 340) <= 0.5, "\(pulse.area)")
        }

        /// The pulse grows past the row: a margin right beside the row counts too, one further off is not asked for.
        @Test func aMarginBesideTheRowHasRoomForThePulse() throws {
            let list = makeListWithMargins(scrollOffset: 4_000)
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: 200), at: CGPoint(x: 40, y: 210))
            let edges = try edges(list), stand = try #require(edges.scrolledList), area = CGRect(x: 0, y: 60, width: 300, height: 280)
            func marginsBeside(_ top: CGFloat) -> [CGFloat]? {
                edges.margins(for: area, in: stand, across: CGRect(x: 0, y: top, width: 300, height: 40), viewports: [area]).map { [$0.above, $0.below] }
            }
            #expect(marginsBeside(300) == [0, 60] && marginsBeside(60) == [60, 0])
            let before = edges.searchCount
            #expect(marginsBeside(286) == [0, 0] && marginsBeside(74) == [0, 0] && edges.searchCount == before)
            list.state.cancel()
        }

        /// A pulse that is scrolled into a margin it did not reach ends at that margin.
        @Test(arguments: [false, true]) func aDropFarFromTheMarginsAsksNothingForItsPulse(hasBar: Bool) async throws {
            let list = makeListWithMargins(floating: hasBar ? .bar : nil, scrollOffset: 4_000)
            defer { list.close() }
            let start = CGPoint(x: 40, y: 200), point = CGPoint(x: 40, y: 130)
            list.hold(from: start, at: point)
            let item = try #require(list.state.heldItemID)
            list.hold(from: start, at: point)
            let edges = try edges(list), before = edges.searchCount, stand = try #require(edges.scrolledList)
            list.drop(point)
            list.turn()
            try await list.waitForDelayedWork("the pulse of the drop is there") { list.state.overlay?.startedPulses.isEmpty == false }
            let area = CGRect(x: 0, y: 60, width: 300, height: 280)
            #expect(edges.searchCount == before && list.state.overlay?.startedPulses.map(\.area) == [area], "\(edges.searchCount - before)")
            // Once more, held back from the window server, which throws away the animations of a window that is not shown.
            CATransaction.begin()
            defer { CATransaction.commit() }
            list.state.startPulse(around: item, since: CACurrentMediaTime(), in: stand)
            let clip = try #require(list.state.pulses[item]?.band).clipLayer
            list.scroll(to: scrollOffset(list) + 90)
            list.waitUntilStill(2)
            #expect(list.state.rowRecords[item]?.row.map { $0.frame.minY < 60 } == true, "it is not in the margin")
            #expect(clip.superlayer != nil && clip.frame.minY == 60 && clip.frame.height == 280, "\(clip.frame)")
            #expect(edges.searchCount == before)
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
            EdgeScroller.visiblePart(of: row, around: y, between: 60...340) { y in !covers.contains { $0.contains(y) } }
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
            #expect(EdgeScroller.visiblePart(of: 100...140, around: 120, between: 60...340) { _ in asked += 1; return false } == 100...140 && asked == 0)
            // A row that reaches into one margin only: the other one is not asked.
            var heights: [CGFloat] = []
            #expect(EdgeScroller.visiblePart(of: 30...70, around: 65, between: 60...340) { heights.append($0); return true } == 30...70)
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
