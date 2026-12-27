import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// The steps back to a row that is not built near any more.
struct FarStepTests {
    private func ways(isDown: Bool = false, _ told: [(rows: Int?, moved: Bool, seconds: Double)]) -> [FarStep.Way] {
        var step = FarStep(isDown: isDown)
        return told.map { step.next(rows: $0.rows, moved: $0.moved, seconds: $0.seconds) }
    }
    private func ways(isDown: Bool = false, _ rows: Int?...) -> [FarStep.Way] { ways(isDown: isDown, rows.map { ($0, true, 0) }) }
    private func ways(at times: (rows: Int?, seconds: Double)...) -> [FarStep.Way] { ways(times.map { ($0.rows, true, $0.seconds) }) }

    @Test func aFarStepGoesByAllTheRowsThatAreToGo() {
        #expect(ways(120) == [.far(120)] && ways(-7) == [.far(-7)])
    }

    @Test func theLastRowsAreGoneByViews() {
        #expect(ways(6) == [.byViews(isDown: true)] && ways(-6) == [.byViews(isDown: false)] && ways(1) == [.byViews(isDown: true)])
    }

    @Test func theNextStepIsLongerOrShorterByHowFarTheLastOneWent() {
        // Meant to go 100, went 50: the 50 that are left take twice as long a step.
        #expect(ways(100, 50) == [.far(100), .far(100)])
        // Went 160 of 100, past the row: the way back is shorter.
        #expect(ways(100, -60) == [.far(100), .far(-37.5)])
        // What was learned stays: 100 by the mean height went 50, then 100 by it went 40, so as far again to go 40.
        #expect(ways(100, 50, 10) == [.far(100), .far(100), .far(25)])
    }

    @Test func oneStepChangesTheLengthByLittleEnough() {
        // Went 1 of 100: at most 4 times as long. 10,000 of 100: at least a tenth, and never below a fiftieth.
        #expect(ways(100, 99) == [.far(100), .far(396)])
        #expect(ways(100, -9_900) == [.far(100), .far(-990)])
        #expect(ways(100, -9_900, 89_100).last == .far(1_782))
    }

    @Test func aStepThatGoesTheWrongWayIsHalfAsLongFromThenOn() {
        #expect(ways(100, 130) == [.far(100), .far(65)])
        #expect(ways(-100, -130) == [.far(-100), .far(-65)])
    }

    @Test func aStepThatGoesNowhereIsTwiceAsLong() {
        #expect(ways(20, 20) == [.far(20), .far(40)])
    }

    @Test func whatFollowsAStepByViewsOrOnwardTellsNothingOfTheLength() {
        #expect(ways(100, 3, 50) == [.far(100), .byViews(isDown: true), .far(50 * (100.0 / 97))])
        #expect(ways(100, nil, 100) == [.far(100), .onward(isDown: true), .far(100)])
    }

    @Test func withNoRowInViewItGoesOnTowardTheWantedRow() {
        // Before a row has told where the list is: as it was handed in.
        #expect(ways(isDown: true, nil) == [.onward(isDown: true)])
        #expect(ways(isDown: false, nil) == [.onward(isDown: false)])
        // Then by the last row that told.
        #expect(ways(isDown: false, 40, nil, nil) == [.far(40), .onward(isDown: true), .onward(isDown: true)])
        #expect(ways(isDown: true, -40, nil) == [.far(-40), .onward(isDown: false)])
    }

    @Test func aStepThatDidNotMoveTheListGoesOnTowardTheWantedRow() {
        #expect(ways([(3, true, 0), (3, false, 0)]) == [.byViews(isDown: true), .onward(isDown: true)])
        #expect(ways([(-3, true, 0), (-3, false, 0)]) == [.byViews(isDown: false), .onward(isDown: false)])
        // It tells nothing of the length either.
        #expect(ways([(100, true, 0), (100, false, 0), (100, true, 0)]) == [.far(100), .onward(isDown: true), .far(100)])
    }

    @Test func itStopsAsTheTimeIsUp() {
        #expect(FarStep.longest == 0.05)
        #expect(ways(at: (100, 0.05)) == [.stop])
        #expect(ways(at: (100, 0), (50, 0.06), (nil, 1)) == [.far(100), .stop, .stop])
    }

    /// The next step may take as long as the longest so far, and so may putting the list back.
    @Test func itStopsBeforeAStepThatWouldPassTheTime() {
        #expect(ways(at: (100, 0), (50, 0.02)).last == .stop)
        #expect(ways(at: (100, 0), (50, 0.016)).last != .stop)
        // 0.031 and twice the longest, 0.01, pass 0.05.
        let ways = ways(at: (100, 0), (50, 0.01), (20, 0.02), (10, 0.031))
        #expect(ways.prefix(3).allSatisfy { $0 != .stop } && ways.last == .stop, "\(ways)")
    }

    @Test func aTestHandsInItsOwnLimit() {
        var none = FarStep(steps: 0), one = FarStep(steps: 1), long = FarStep(time: 10)
        #expect(none.next(rows: 9, seconds: 0) == .stop)
        #expect(one.next(rows: 9, seconds: 0) == .far(9) && one.next(rows: 9, seconds: 0) == .stop)
        #expect(long.next(rows: 9, seconds: 0) == .far(9) && long.next(rows: 9, seconds: 1) != .stop)
    }
}

/// Plain rules that the search goes by.
struct LostPlaceRuleTests {
    @Test func rowsOfOneListSayTheSameAreaToAPoint() {
        let area = CGRect(x: 0, y: 60, width: 300, height: 280)
        #expect(LandingScroll.isSameList(area, area) && LandingScroll.isSameList(area.offsetBy(dx: 0.5, dy: -0.5), area))
        #expect(!LandingScroll.isSameList(area.offsetBy(dx: 150, dy: 0), area) && !LandingScroll.isSameList(area.offsetBy(dx: 0, dy: 2), area))
        #expect(LandingScroll.isSameList(nil, nil) && !LandingScroll.isSameList(nil, area) && !LandingScroll.isSameList(area, nil))
    }

    @Test func rowsOfOneHeightAreToldFromOthersByMoreThanRounding() {
        func isUneven(_ heights: CGFloat...) -> Bool {
            var rows = RowHeights()
            for height in heights { rows.add(height) }
            return rows.isUneven
        }
        #expect(!isUneven(40, 40, 40) && !isUneven(40, 40.5, 39.6) && !isUneven(40) && !isUneven())
        #expect(isUneven(40, 40, 42) && isUneven(44, 40))
        // One that was of another height stays told of.
        #expect(isUneven(40, 600, 40, 40))
    }

    @Test func aGroupThatWasNeverBuiltHasAsManyItemsAsTheOthersHaveOnTheWhole() {
        #expect(PlaceGuess.total([10, 10, nil, nil]) == 40 && PlaceGuess.total([10, 20, nil]) == 45)
        #expect(PlaceGuess.total([3, 4]) == 7 && PlaceGuess.total([nil, nil]) == 0 && PlaceGuess.total([]) == 0)
    }
}

/// A jump is looked for in mid view only when the drop is all that has moved the rows.
struct JumpInMidViewTests {
    private func jumped(line: CGFloat, moved: CGFloat = 100, shifts: [CGFloat], isAllMoved: Bool) -> Bool {
        LandingScroll.hasJumped(
            line: line, visible: CGRect(x: 0, y: 0, width: 300, height: 400), space: 0, moved: moved, shifts: shifts, of: max(shifts.count, 1),
            left: 40, came: 40, isAllMoved: isAllMoved
        )
    }

    @Test func thereOnlyWithNothingElseChanged() {
        #expect(jumped(line: 200, shifts: [240], isAllMoved: true) && !jumped(line: 200, shifts: [240], isAllMoved: false))
        // A row that stands, or one that went by the height of the item: the list did not jump.
        #expect(!jumped(line: 200, shifts: [240, 0], isAllMoved: true) && !jumped(line: 200, shifts: [-40], isAllMoved: true))
        #expect(!jumped(line: 200, moved: 0, shifts: [240], isAllMoved: true))
    }

    /// The offset changed by 100 here. Rows that went up as far, by the height of the item more or less, were scrolled
    /// there, by the app as it may be.
    @Test(arguments: [-100, -140, -60] as [CGFloat]) func notWithRowsThatWentAsTheOffsetDid(shift: CGFloat) {
        #expect(!jumped(line: 200, shifts: [shift], isAllMoved: true) && !jumped(line: 200, shifts: [240, shift], isAllMoved: true))
        // At an edge it is told as it was.
        #expect(jumped(line: 400, shifts: [shift], isAllMoved: false))
    }

    @Test func theCountsAreAskedOnlyWhenNoRowStands() {
        var asked = 0
        func isAllMoved() -> Bool { asked += 1; return true }
        for (moved, shifts) in [(0, [240]), (100, [0])] as [(CGFloat, [CGFloat])] {
            _ = LandingScroll.hasJumped(line: 200, visible: CGRect(x: 0, y: 0, width: 300, height: 400), space: 0, moved: moved, shifts: shifts, of: 1, left: 40, came: 40, isAllMoved: isAllMoved())
        }
        #expect(asked == 0)
        _ = LandingScroll.hasJumped(line: 200, visible: CGRect(x: 0, y: 0, width: 300, height: 400), space: 0, moved: 100, shifts: [240], of: 1, left: 40, came: 40, isAllMoved: isAllMoved())
        #expect(asked == 1)
    }
}

/// What the app does to its list besides the move itself.
@Observable private final class AppSide {
    var position = ScrollPosition(idType: Int.self)
    /// Something at the top of the list, such as a bar to undo with.
    var hasBanner = false
    /// A bar at an edge of the view, which leaves less of it to see the list in.
    var barEdge: VerticalEdge?
    @ObservationIgnored var hasBar = false
    /// Scrolls by a `ScrollViewReader`, whose proxy it then is, and not by its `scrollPosition`.
    @ObservationIgnored var usesReader = false
    @ObservationIgnored var proxy: ScrollViewProxy?
    @ObservationIgnored var hasScrolled = false
}

/// The rows right before the first frame after a release.
private final class FirstFrame {
    var rows: [Int: CGRect]?
}

/// `TestList` with headings of another height, and a way for the app to scroll it.
private struct Headed: View {
    let model: Model
    let state: DragState<Int, Int>
    var heading: CGFloat = 36
    var app: AppSide?

    var body: some View {
        ScrollViewReader { proxy in
            let _ = app?.proxy = proxy
            list.modifier(ReorderContainer<Item, Int, EmptyView>(groups: model.parts.map(\.id), pulse: false, move: { _ in }, picture: nil, state: state))
        }
    }

    @ViewBuilder private var list: some View {
        let view = ScrollView {
            LazyVStack(spacing: 0) {
                if app?.hasBanner == true { Color.white.frame(height: 30) }
                ForEach(model.parts) { part in
                    Color.white.frame(height: heading)
                    LazyReorderForEach(part.items, in: part.id) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
        if let app, app.hasBar {
            view.safeAreaInset(edge: app.barEdge ?? .top, spacing: 0) {
                if app.barEdge != nil { Color.blue.frame(height: 60) }
            }
        } else if let app, !app.usesReader {
            @Bindable var app = app
            view.scrollPosition($app.position)
        } else {
            view
        }
    }
}

extension ShownListTests {
    /// Rows from 28 to 1,600 high, far down. There SwiftUI can lose its place as an item leaves from above the view, and
    /// show another part of the list, with or without the library.
    @Suite struct LostPlaceTests {
        /// The list of one test: so many groups of so many items, with headings so high.
        private struct Shape: Sendable {
            var per = 500, groups = 20
            var heading: CGFloat = 36
            /// Where it is scrolled to before the press. `nil`: about 60,000 to 350,000 points down, for 10,000 rows.
            var at: CGFloat?
            /// So many empty groups after each one.
            var empties = 0
        }

        private func place(_ list: ShownList) -> CGFloat { list.scroller?.contentView.bounds.minY ?? -1 }
        private func rows(_ list: ShownList) -> [Int: CGRect] { list.state.links.compactMapValues(\.row?.frame) }

        /// Of 1,000 rows 200 are from 100 to 1,600 high, the others from 28 to 100.
        private func heights(_ seed: UInt64) -> (Int) -> CGFloat {
            var random = seed &* 0x9E37_79B9_7F4A_7C15
            func next() -> Int {
                random ^= random << 13
                random ^= random >> 7
                random ^= random << 17
                return Int(random % 1_000)
            }
            let heights = (0..<997).map { _ in next() < 200 ? CGFloat(100 + next() * 3 / 2) : CGFloat(28 + next() % 73) }
            return { heights[$0 % heights.count] }
        }

        private func list(_ shape: Shape, height: (Int) -> CGFloat, app: AppSide? = nil) -> ShownList {
            let every = shape.empties + 1
            let parts = (0..<shape.groups * every).map { part in
                let first = part / every * shape.per
                return Part(id: part, items: part % every == 0 ? (first ..< first + shape.per).map { Item(id: $0, height: height($0)) } : [])
            }
            return ShownList(Model(parts)) { Headed(model: $0, state: $1, heading: shape.heading, app: app) }
        }

        private let noRow: Comment = "no row of at most 100 in mid view after 20 scrolls"

        /// Takes a row in mid view, scrolls down until it is above the view, and is ready to drop it at a height.
        private func holding(_ seed: UInt64, at y: CGFloat, _ shape: Shape = Shape(), height: ((Int) -> CGFloat)? = nil, isOwnInView: Bool = false, app: AppSide? = nil) throws -> (list: ShownList, item: Int, point: CGPoint)? {
            let list = list(shape, height: height ?? heights(seed), app: app)
            let size = CGFloat(shape.per * shape.groups) / 10_000
            let at = shape.at.map { $0 * (list.scroller?.documentView?.frame.height ?? 0) + CGFloat(seed % 40) * 733 }
            list.scroll(to: at.map { $0 + y } ?? (60_000 + CGFloat(seed % 40) * 7_333) * size + y)
            // One that is no taller than the list.
            var row: CGRect?
            for _ in 0..<20 where row == nil {
                list.settle(5)
                row = rows(list).values.sorted { $0.minY < $1.minY }.first { $0.height <= 100 && $0.minY > 80 && $0.maxY < 320 }
                if row == nil { list.scroll(to: place(list) + 100) }
            }
            guard let row else { list.close(); return nil }
            let from = CGPoint(x: 40, y: row.midY), point = CGPoint(x: 40, y: y)
            list.drag(from, point)
            let item = try #require(list.state.held)
            if !isOwnInView {
                for _ in 0..<40 { list.scroll(to: place(list) + 60) }
                list.settle(5)
                list.drag(from, point)
            }
            return (list, item, point)
        }

        private func seen(_ rows: [Int: CGRect], but item: Int? = nil) -> [Int: CGRect] {
            rows.filter { $0.key != item && min($0.value.maxY, 400) - max($0.value.minY, 0) > 1 }
        }

        /// Whether no row that was seen is where a list that stands has it.
        private func isLost(_ before: [Int: CGRect], _ after: [Int: CGRect], height: CGFloat) -> Bool {
            !before.contains { id, old in after[id].map { new in [0, -height, height].contains { abs(new.minY - old.minY - $0) <= 1 } } ?? false }
        }

        /// The same move with no drag, in a list that did the same until then: what SwiftUI alone shows.
        private func plain(_ move: LazyReorderMove<Int, Int>, _ seed: UInt64, at y: CGFloat, _ shape: Shape = Shape()) throws -> ShownList {
            let (plain, _, _) = try #require(try holding(seed, at: y, shape), noRow)
            plain.state.cancel()
            plain.model.onMove(plain.model, move)
            plain.turn()
            return plain
        }

        /// What is wrong with the list after a drop, if the list is to stand. `nil`: nothing.
        /// - Parameters:
        ///   - edges: from where to where the list is seen: a bar of the app takes from that.
        ///   - mayGoFurther: whether the item may be at one of them, the rows gone further to show all of it. The bar test
        ///     says no for a list that was lost and found: none of its drops has to go further from where it stood.
        private func wrong(_ list: ShownList, _ item: Int, before: [Int: CGRect], height: CGFloat, edges: ClosedRange<CGFloat> = 0...400, mayGoFurther: Bool = true) throws -> String? {
            let after = rows(list), row = after[item]
            if row.map({ min($0.maxY, edges.upperBound) - max($0.minY, edges.lowerBound) < min($0.height, 8) - 0.01 }) ?? true { return "the item is not seen: \(row as Any)" }
            let shifts = before.compactMap { id, old in after[id].map { $0.minY - old.minY } }
            let others = shifts.filter { shift in ![0, -height, height].contains { abs(shift - $0) <= 1 } }
            // Unless the list had to go further to show all of the item.
            let isAtEdge = mayGoFurther && row.map { abs($0.minY - edges.lowerBound) <= 1 || abs($0.maxY - edges.upperBound) <= 1 } ?? false
            if shifts.isEmpty || (!others.isEmpty && !isAtEdge) { return "item \(row as Any), others by \(Set(others)) of \(shifts.count)" }
            // The row of the place, the one above the line or the one below it, stands where it stood.
            let order = list.model.parts.flatMap { $0.items.map(\.id) }, index = try #require(order.firstIndex(of: item))
            let beside = [order[max(index - 1, 0)], order[min(index + 1, order.count - 1)]].filter { $0 != item && before[$0] != nil }
            // The item comes from above, so the row below its new place is one that stands: if that one was not seen, as below
            // a row higher than the list, there may be nothing to compare.
            let isNextSeen = before[order[min(index + 1, order.count - 1)]] != nil
            if !isAtEdge, isNextSeen, !beside.contains(where: { id in after[id].map { abs($0.minY - (before[id]?.minY ?? 0)) <= 1 } ?? false }) {
                return "no row of the place stands"
            }
            list.settle(10)
            return rows(list)[item] == row ? nil : "moves later"
        }

        /// The app shows a bar in its move, which leaves less of the view to see the list in. The rows say so from then on,
        /// and the list is searched by them as before. SwiftUI does not lose its place each time: where it keeps the row of
        /// the place still, nothing is searched, and an item behind the bar is shown by the least scroll, so it ends at the
        /// bar. Seed 14 at 3 ends there now and then, see the test below.
        @Test(arguments: [VerticalEdge.top, .bottom]) func aBarTheAppShowsInItsMoveDoesNotHideTheRows(edge: VerticalEdge) throws {
            var searched = 0, wrong: [String] = []
            for (seed, y) in [(14, 3), (14, 200), (62, 3), (110, 3), (154, 3)] as [(UInt64, CGFloat)] {
                let app = AppSide()
                app.hasBar = true
                let (list, item, point) = try #require(try holding(seed, at: y, app: app), noRow)
                defer { list.close() }
                list.state.searchTime = 10
                list.model.onMove = { model, move in
                    move.apply(to: &model.parts, items: \.items)
                    app.barEdge = edge
                }
                let height = heights(seed)(item), before = seen(rows(list), but: item)
                list.drop(point)
                list.turn()
                if list.state.stepsBack > 0 { searched += 1 }
                if list.state.givenUp > 0 { wrong.append("seed \(seed) at \(y): not found in \(list.state.stepsBack) steps") }
                else if let why = try self.wrong(list, item, before: before, height: height, edges: edge == .top ? 60...400 : 0...340, mayGoFurther: list.state.stepsBack == 0) {
                    wrong.append("seed \(seed) at \(y), \(list.state.stepsBack) steps: \(why)")
                }
            }
            #expect(searched > 0 && wrong.isEmpty, "\(searched) searched, \(wrong)")
        }

        /// The drop of seed 14 at 3 as it goes when SwiftUI does not lose its place, here in rows it guesses well: an item
        /// from above the view goes after a row of 1,226 that ends at 321.5. SwiftUI keeps that row still, so the item lands
        /// at the line, cut off by the lower edge or behind the bar the app shows there, and the list moves by the least
        /// that shows all of it: 78.5 or 18.5 from where it stands once it was lost and found.
        @Test(arguments: [VerticalEdge?.none, .bottom]) func theDropOfSeed14At3IsShownByTheLeastWhenNotLost(bar: VerticalEdge?) throws {
            let app = AppSide()
            app.hasBar = true
            let heights: [Int: CGFloat] = [238: 95, 245: 1_226, 246: 46, 247: 78]
            let list = list(Shape(), height: { heights[$0] ?? 40 }, app: app)
            defer { list.close() }
            // Taken where it is seen, then the list goes on until its row is above the view.
            list.bring(238, to: 100, spacing: 0)
            let from = CGPoint(x: 40, y: 147), point = CGPoint(x: 40, y: 3)
            list.drag(from, point)
            #expect(list.state.held == 238)
            list.bring(245, to: -904.5, spacing: 0)
            list.drag(from, point)
            list.model.onMove = { model, move in
                move.apply(to: &model.parts, items: \.items)
                app.barEdge = bar
            }
            let before = seen(rows(list), but: 238)
            list.drop(point)
            list.turn()
            let edge: CGFloat = bar == nil ? 400 : 340, after = rows(list), row = try #require(after[238], "not built")
            #expect(list.state.stepsBack == 0 && abs(row.maxY - edge) <= 0.5, "\(list.state.stepsBack) steps, the item at \(row)")
            // The rows above the place gave way by what the item lacked, those below it by the rest of its height.
            for (id, shift) in [(245, edge - 416.5), (246, edge - 321.5)] {
                let moved = (after[id]?.minY ?? .infinity) - (before[id]?.minY ?? 0)
                #expect(abs(moved - shift) <= 0.5, "row \(id) moved by \(moved), not \(shift)")
            }
            let why = try wrong(list, 238, before: before, height: 95, edges: 0...edge)
            #expect(why == nil, "\(why ?? "")")
        }

        /// The seeds are some at which a list with no library jumps. The limit is wide here, so that a slow Mac does not
        /// decide: each drop whose place was found stands, and most of those SwiftUI loses are found.
        @Test func aListThatLostItsPlaceIsPutWhereItStood() throws {
            var lost = 0, found = 0, searched = 0, skipped: [String] = [], late: [String] = [], wrong: [String] = []
            for seed: UInt64 in [14, 34, 37, 38, 62, 70, 90, 98, 102, 110, 154] {
                for y: CGFloat in [3, 200, 397] {
                    let name = "seed \(seed) at \(y)"
                    guard let (list, item, point) = try holding(seed, at: y) else { skipped.append(name); continue }
                    defer { list.close() }
                    list.state.searchTime = 10
                    let height = heights(seed)(item), before = seen(rows(list), but: item)
                    list.drop(point)
                    list.turn()
                    let plain = try plain(try #require(list.model.moves.first, "\(name)"), seed, at: y)
                    defer { plain.close() }
                    let isJump = isLost(before, rows(plain), height: height)
                    if isJump { lost += 1 }
                    if list.state.stepsBack > 0 { searched += 1 }
                    #expect(list.state.links.count <= 30, "\(name): only rows near the view stay built")
                    if list.state.givenUp > 0 { late.append(name); continue }
                    if isJump { found += 1 }
                    if let why = try self.wrong(list, item, before: before, height: height) { wrong.append("\(name): \(why)") }
                }
            }
            // Said also when all is well, so that none is left out in silence.
            let told = "\(lost) drops lost by SwiftUI itself, \(found) of them put back, \(searched) searched, not found: \(late), skipped with no row to take: \(skipped)"
            print(told)
            #expect(wrong.isEmpty && lost > 0 && searched > 0 && found * 4 >= lost * 3 && skipped.count < 6, "\(told), wrong: \(wrong)")
        }

        /// The app removes a row too, so what stood where is not known: the list is left as SwiftUI shows it. With no such
        /// change the same drop is searched.
        @Test func aListThatTheAppChangedTooIsNotSearched() throws {
            func steps(_ seed: UInt64, _ y: CGFloat, removes: Bool) throws -> Int {
                let (list, item, point) = try #require(try holding(seed, at: y), noRow)
                defer { list.close() }
                list.state.searchTime = 10
                list.model.onMove = { model, move in
                    move.apply(to: &model.parts, items: \.items)
                    // From the group the item was in.
                    if removes { model.parts[item / 500].items.removeFirst() }
                }
                list.drop(point)
                list.turn()
                #expect(list.model.moves.count == 1)
                return list.state.stepsBack
            }
            // SwiftUI does not lose its place the same way each time, so more than one drop is asked.
            var searched = 0
            for (seed, y) in [(14, 3), (14, 200), (62, 3), (70, 200), (110, 3), (154, 3)] as [(UInt64, CGFloat)] {
                guard try steps(seed, y, removes: false) > 0 else { continue }
                searched += 1
                let changed = try steps(seed, y, removes: true)
                #expect(changed == 0, "seed \(seed) at \(y): \(changed) steps with a row removed too")
            }
            #expect(searched > 0)
        }

        /// Given up after no step, one or three, the list shows the rows SwiftUI left, where it had them: those it showed
        /// in this list as the search began, which with no drag are mostly those of the plain list too. After steps, SwiftUI
        /// can show other rows at the same offset: then the list goes back to one of those rows.
        @Test(arguments: [0, 1, 3]) func aSearchThatIsGivenUpShowsWhatSwiftUILeft(steps: Int) throws {
            var given = 0, asPlain = 0, wentBack = 0, wrong: [String] = []
            func told(_ rows: [Int: CGRect]) -> [String] { rows.map { "\($0.key)@\(Int($0.value.minY))" }.sorted() }
            func isShown(_ these: [Int: CGRect], in those: [Int: CGRect]) -> Bool {
                !these.isEmpty && these.allSatisfy { id, row in those[id].map { abs($0.minY - row.minY) <= 1 } ?? false }
            }
            for seed: UInt64 in [14, 34, 37, 38, 62, 110, 154] {
                let (list, _, point) = try #require(try holding(seed, at: 3), noRow)
                defer { list.close() }
                (list.state.searchTime, list.state.searchSteps) = (10, steps)
                list.drop(point)
                list.turn()
                guard list.state.givenUp > 0 else { continue }
                given += 1
                wentBack += list.state.wentBack
                let plain = try plain(try #require(list.model.moves.first), seed, at: 3)
                defer { plain.close() }
                let ours = seen(rows(list)), left = seen(list.state.shownAsLost)
                if !isShown(left, in: ours) { wrong.append("seed \(seed): \(told(ours)), SwiftUI left \(told(left))") }
                if isShown(seen(rows(plain)), in: ours) { asPlain += 1 }
            }
            print("\(steps) steps: \(given) given up, \(wentBack) of them went back to a row")
            // With no step the offset never left, and the rows are there as they were.
            #expect(given > 0 && asPlain > 0 && wrong.isEmpty && (steps == 0 || wentBack > 0), "\(given) given up, \(asPlain) as the plain list, \(wentBack) went back, \(wrong)")
        }

        /// The item leaves a group that is out of view, into the next one. Its `ForEach` still says how many items it has
        /// now, so the drop is seen to be all that changed, and the list is searched.
        @Test func anItemFromAGroupThatIsOutOfViewIsPutWhereItStood() throws {
            let shape = Shape(per: 25, groups: 400, at: 0.5)
            var searched = 0
            for y: CGFloat in [3, 200, 397] {
                let (list, item, point) = try #require(try holding(32, at: y, shape), noRow)
                defer { list.close() }
                list.state.searchTime = 10
                let height = heights(32)(item), before = seen(rows(list), but: item)
                #expect(!list.state.links.values.contains { $0.row?.group == item / shape.per }, "its group is out of view")
                list.drop(point)
                list.turn()
                #expect(try #require(list.model.moves.first).group == item / shape.per + 1, "a drop into the next group")
                if list.state.stepsBack > 0 { searched += 1 }
                let why = try wrong(list, item, before: before, height: height)
                #expect(why == nil, "at \(y): \(why ?? "")")
            }
            #expect(searched > 0)
        }

        /// The rows SwiftUI evaluates in the turn of a drop that is searched, its own jump among them. A figure that the
        /// length of the list has no part in: the most seen was under 500.
        @Test(arguments: [3_000, 10_000, 30_000]) func aSearchEvaluatesFewRowsHoweverLongTheList(count: Int) throws {
            var searched = 0, most = 0
            // Longer lists lose their place in few drops, and not in the same ones each time: once more if none did.
            for _ in 0..<3 where searched == 0 {
                for seed: UInt64 in [14, 34, 37, 38, 62, 70, 90, 98, 102, 110, 154] {
                    for y: CGFloat in [3, 200, 397] {
                        guard let (list, _, point) = try holding(seed, at: y, Shape(groups: count / 500)) else { continue }
                        defer { list.close() }
                        list.state.searchTime = 10
                        list.model.rowsEvaluated = 0
                        list.drop(point)
                        list.turn()
                        guard list.state.stepsBack > 0 else { continue }
                        searched += 1
                        most = max(most, list.model.rowsEvaluated)
                    }
                }
            }
            print("\(count) items: \(searched) drops searched, at most \(most) rows evaluated in one")
            #expect(searched > 0 && most <= 800, "\(searched) searched, \(most) rows")
        }

        /// Nothing leaves a list that gets the item of another one, so nothing is counted there.
        @Test func nothingIsCountedInAnotherList() {
            let board = ShownBoard([Array(0..<50), Array(100..<150)])
            defer { board.close() }
            let from = CGPoint(x: 40, y: 100), to = CGPoint(x: 320, y: 200)
            board.drag(from, to)
            board.drag(from, to)
            board.drop(to)
            board.turn()
            #expect(board.order[1].count == 51 && board.state.groupsCounted == 0, "\(board.state.groupsCounted) counted")
        }

        /// Past headings higher than the list and runs of empty groups, where no row is in view to go by, and near the top
        /// of 1,000 groups, most of them never built. `at` is how far down the list it is pressed, `nil`: as elsewhere.
        @Test(arguments: [
            (12, 200, Shape(per: 25, groups: 400, heading: 1_500, at: 0.5), 60), (2, 397, Shape(per: 25, groups: 400, heading: 1_500, at: 0.5), 60),
            (2, 3, Shape(per: 100, groups: 100, empties: 12), 30), (16, 200, Shape(per: 100, groups: 100, empties: 12), 30),
            (8, 3, Shape(per: 10, groups: 1_000, at: 0.02), 12),
        ] as [(UInt64, CGFloat, Shape, Int)])
        private func aPlaceIsFoundWithNoRowInViewAndAmongGroupsThatWereNeverBuilt(seed: UInt64, y: CGFloat, shape: Shape, steps: Int) throws {
            let (list, item, point) = try #require(try holding(seed, at: y, shape), noRow)
            defer { list.close() }
            list.state.searchTime = 10
            let height = heights(seed)(item), before = seen(rows(list), but: item)
            list.drop(point)
            list.turn()
            let why = try wrong(list, item, before: before, height: height)
            #expect(list.state.givenUp == 0 && list.state.stepsBack <= steps && why == nil, "\(list.state.stepsBack) steps, \(why ?? "stands")")
        }

        /// At the release only the groups are counted that can tell: the two of the drop and those with rows that are built.
        @Test func onlyTheGroupsThatMatterAreCounted() throws {
            let parts = (0..<200).map { part in Part(id: part, items: (part * 5 ..< part * 5 + 5).map { Item(id: $0) }) }
            let list = ShownList(Model(parts))
            defer { list.close() }
            // To the end, so that all groups have been built.
            for share in stride(from: 0, through: 1, by: 0.01) as StrideThrough<CGFloat> {
                list.scroll(to: share * ((list.scroller?.documentView?.frame.height ?? 0) - 400))
                list.settle(2)
            }
            #expect(list.state.groups.count > 100, "\(list.state.groups.count) groups are known")
            let row = try #require(rows(list).values.sorted { $0.minY < $1.minY }.first { $0.minY > 80 && $0.maxY < 250 })
            let start = CGPoint(x: 40, y: row.midY), point = CGPoint(x: 40, y: row.midY + 110)
            list.drag(start, point)
            list.drag(start, point)
            let built = Set(list.state.links.values.compactMap(\.row?.group)).count
            list.drop(point)
            list.turn()
            #expect(list.model.moves.count == 1 && list.state.groupsCounted <= built + 2 && list.state.groupsCounted > 0, "\(list.state.groupsCounted) counted, \(built) built")
        }

        /// The app puts a bar at the top of the list in its move, which counts of items do not tell: every row goes down by
        /// its height. The offset stays, so no scroll of the library's own takes that for a jump and scrolls the bar away.
        @Test func aBarTheAppPutsAtTheTopInItsMoveIsSeen() throws {
            func ended(isDropped: Bool, _ move: LazyReorderMove<Int, Int>?) throws -> (rows: [Int: CGRect], place: CGFloat, move: LazyReorderMove<Int, Int>) {
                let app = AppSide()
                let list = list(Shape(), height: { _ in 40 }, app: app)
                defer { list.close() }
                list.model.onMove = { model, move in
                    move.apply(to: &model.parts, items: \.items)
                    app.hasBanner = true
                }
                let start = CGPoint(x: 40, y: 100), point = CGPoint(x: 40, y: 230)
                list.drag(start, point)
                list.drag(start, point)
                if isDropped { list.drop(point) } else {
                    list.state.cancel()
                    list.model.onMove(list.model, try #require(move))
                }
                list.turn()
                return (rows(list), place(list), try #require(isDropped ? list.model.moves.first : move))
            }
            let ours = try ended(isDropped: true, nil), theirs = try ended(isDropped: false, ours.move)
            #expect(ours.rows == theirs.rows && ours.place == theirs.place, "the list is at \(ours.place), with no drag at \(theirs.place)")
        }

        /// The app sends the list to its top in its move. SwiftUI scrolls there as the list is first laid out, as it does
        /// when it loses its place, and a list that was sent to its very start is taken for the app's: it is not searched.
        @Test(arguments: [true, false]) func theAppsScrollToTheTopWins(isOwnInView: Bool) throws {
            let app = AppSide()
            let (list, _, point) = try #require(try holding(14, at: 390, isOwnInView: isOwnInView, app: app), noRow)
            defer { list.close() }
            list.state.searchTime = 10
            list.model.onMove = { model, move in
                move.apply(to: &model.parts, items: \.items)
                app.position.scrollTo(edge: .top)
            }
            #expect(place(list) > 100_000)
            list.drop(point)
            list.turn()
            list.settle(20)
            #expect(list.model.moves.count == 1 && place(list) == 0 && list.state.stepsBack == 0, "the list is at \(place(list)) after \(list.state.stepsBack) steps")
        }

        enum Far: String, CaseIterable { case id, offset, reader, bottom }

        /// Among rows of one height SwiftUI does not lose its place, so a list of them is not searched, however far the app
        /// scrolls it in its move.
        @Test(arguments: Far.allCases) func theAppsFarScrollStandsAmongEqualRows(how: Far) throws {
            func ended(isDropped: Bool, _ move: LazyReorderMove<Int, Int>?) throws -> (place: CGFloat, before: CGFloat, steps: Int, move: LazyReorderMove<Int, Int>) {
                let app = AppSide()
                app.usesReader = how == .reader
                let (list, _, point) = try #require(try holding(14, at: 200, height: { _ in 40 }, app: app), noRow)
                defer { list.close() }
                list.state.searchTime = 10
                list.model.onMove = { model, move in
                    // Before the change: a reader's scroll that comes after it in the same turn SwiftUI leaves out, with no drag too.
                    if how == .reader { app.proxy?.scrollTo(9_000, anchor: .top) }
                    move.apply(to: &model.parts, items: \.items)
                    switch how {
                    case .id: app.position.scrollTo(id: 9_000, anchor: .top)
                    case .offset: app.position.scrollTo(y: 300_000)
                    case .reader: break
                    case .bottom: app.position.scrollTo(edge: .bottom)
                    }
                }
                let before = place(list)
                if isDropped { list.drop(point) } else {
                    list.state.cancel()
                    list.model.onMove(list.model, try #require(move))
                }
                list.turn()
                // Until the list has gone far and stands.
                list.wait("\(how): the list did not go far from \(before)") { abs(place(list) - before) > 1_000 }
                list.settle(6)
                return (place(list), before, list.state.stepsBack, try #require(isDropped ? list.model.moves.first : move))
            }
            let ours = try ended(isDropped: true, nil), theirs = try ended(isDropped: false, ours.move)
            #expect(abs(theirs.place - theirs.before) > 1_000, "the app scrolled: \(theirs.before) -> \(theirs.place)")
            // To the end of a lazy list it is about: its height is a guess.
            #expect(abs(ours.place - theirs.place) <= (how == .bottom ? 400 : 1) && ours.steps == 0, "the list is at \(ours.place) after \(ours.steps) steps, the app put it at \(theirs.place)")
        }

        /// Among uneven rows a far scroll directly in the app's move can't be told from a list that has lost its place, and
        /// is taken back. An app that scrolls a short while after its move has the last word too.
        @Test(arguments: [false, true]) func aScrollTheAppMakesAShortWhileAfterItsMoveStands(usesReader: Bool) async throws {
            var searched = 0
            for seed: UInt64 in [62, 110, 154] {
                let app = AppSide()
                app.usesReader = usesReader
                let (list, _, point) = try #require(try holding(seed, at: 3, app: app), noRow)
                defer { list.close() }
                list.state.searchTime = 10
                list.model.onMove = { model, move in
                    move.apply(to: &model.parts, items: \.items)
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(20))
                        if usesReader { app.proxy?.scrollTo(9_000, anchor: .top) } else { app.position.scrollTo(id: 9_000, anchor: .top) }
                        app.hasScrolled = true
                    }
                }
                let release = Timer(timeInterval: 0, repeats: false) { _ in MainActor.assumeIsolated { list.drop(point) } }
                RunLoop.main.add(release, forMode: .common)
                // Nothing is laid out here until the app has scrolled: that would run the library's work early.
                try await sleepUntil("the app has scrolled", every: .milliseconds(5), seen: { app.hasScrolled }, isSo: { app.hasScrolled })
                list.wait("seed \(seed): row 9000 did not come to the top") { rows(list)[9_000].map { abs($0.minY) <= 1 } ?? false }
                if list.state.stepsBack > 0 { searched += 1 }
                let row = rows(list)[9_000]
                #expect(row.map { abs($0.minY) <= 1 } ?? false, "seed \(seed): row 9000 at \(row as Any) after \(list.state.stepsBack) steps")
            }
            #expect(searched > 0)
        }

        /// Releases from the run loop, as a real release does: what is put on the main queue then can run. A test that
        /// drops holds that queue, so there the list is only looked at right before the frame.
        /// - Returns: where the rows stood right before the first frame after the release.
        private func released(_ list: ShownList, at point: CGPoint, until isDone: () -> Bool) async throws -> [Int: CGRect] {
            let first = FirstFrame()
            let release = Timer(timeInterval: 0, repeats: false) { _ in
                MainActor.assumeIsolated {
                    list.drop(point)
                    // The last before Core Animation takes the frame, which it does at 2,000,000.
                    let draws = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 1_999_999) { _, _ in
                        MainActor.assumeIsolated {
                            list.view.layoutSubtreeIfNeeded()
                            first.rows = list.state.links.compactMapValues(\.row?.frame)
                        }
                    }
                    CFRunLoopAddObserver(CFRunLoopGetMain(), draws, .commonModes)
                }
            }
            RunLoop.main.add(release, forMode: .common)
            // Nothing is laid out here until then: that would run the library's work early.
            try await sleepUntil("the first frame is drawn and the app is done", every: .milliseconds(5), seen: { first.rows }, isSo: { first.rows != nil && isDone() })
            return first.rows ?? [:]
        }

        /// What the app puts on the main queue in its move, by `async` or in a `Task` with no pause, comes after the
        /// library's look at the list: the app's far scroll has the last word, from the first frame on.
        @Test(arguments: [false, true], [false, true]) func aScrollTheAppQueuesInItsMoveStands(usesReader: Bool, usesTask: Bool) async throws {
            var searched = 0
            for seed: UInt64 in [62, 110, 154] {
                let app = AppSide()
                app.usesReader = usesReader
                let (list, _, point) = try #require(try holding(seed, at: 3, app: app), noRow)
                defer { list.close() }
                list.state.searchTime = 10
                list.model.onMove = { model, move in
                    move.apply(to: &model.parts, items: \.items)
                    let scroll = { @MainActor in
                        if usesReader { app.proxy?.scrollTo(9_000, anchor: .top) } else { app.position.scrollTo(id: 9_000, anchor: .top) }
                        app.hasScrolled = true
                    }
                    if usesTask { Task { @MainActor in scroll() } } else { DispatchQueue.main.async { scroll() } }
                }
                let first = try await released(list, at: point) { app.hasScrolled }
                func isAtTop(_ rows: [Int: CGRect]) -> Bool { rows[9_000].map { abs($0.minY) <= 1 } ?? false }
                list.wait("seed \(seed): row 9000 did not come to the top") { isAtTop(rows(list)) }
                if list.state.stepsBack > 0 { searched += 1 }
                #expect(list.model.moves.count == 1 && isAtTop(first) && isAtTop(rows(list)), "seed \(seed): row 9000 at \(first[9_000] as Any) in the first frame, then at \(rows(list)[9_000] as Any), after \(list.state.stepsBack) steps")
            }
            #expect(searched > 0)
        }

        /// With no scroll of the app, a list that has lost its place is where it stood in the first frame, and nothing moves
        /// later. Also when the app changes its data only later in the turn: the look that goes ahead of the queue leaves
        /// such a list to the one right before the frame.
        @Test(arguments: [false, true]) func aListThatLostItsPlaceIsPutBackAlsoFromTheRunLoop(changesLater: Bool) async throws {
            var searched = 0
            for seed: UInt64 in [62, 110, 154] {
                let (list, item, point) = try #require(try holding(seed, at: 3), noRow)
                defer { list.close() }
                list.state.searchTime = 10
                if changesLater {
                    list.model.onMove = { model, move in DispatchQueue.main.async { move.apply(to: &model.parts, items: \.items) } }
                }
                let height = heights(seed)(item), before = seen(rows(list), but: item), parts = list.model.parts
                let first = try await released(list, at: point) { list.model.parts != parts }
                list.settle(10)
                if list.state.stepsBack > 0 { searched += 1 }
                let why = try wrong(list, item, before: before, height: height)
                #expect(list.model.moves.count == 1 && why == nil, "seed \(seed): \(why ?? "stands"), after \(list.state.stepsBack) steps")
                #expect(seen(first) == seen(rows(list)), "seed \(seed): in the first frame \(seen(first)), then \(seen(rows(list)))")
            }
            #expect(searched > 0)
        }

        enum Scroll: String, CaseIterable { case down, up, toTheItem }

        /// The app scrolls the list a little in its move, or to the item, in a list that stands: the rows go as the offset
        /// does, which is no jump, so the list is where the app put it.
        @Test(arguments: Scroll.allCases) func theAppsScrollThatKeepsRowsInViewWins(how: Scroll) throws {
            func ended(isDropped: Bool, _ move: LazyReorderMove<Int, Int>?) throws -> (place: CGFloat, before: CGFloat, move: LazyReorderMove<Int, Int>) {
                let app = AppSide()
                let list = list(Shape(), height: { _ in 40 }, app: app)
                defer { list.close() }
                list.scroll(to: 4_000)
                list.settle(20)
                list.model.onMove = { model, move in
                    move.apply(to: &model.parts, items: \.items)
                    switch how {
                    case .down: app.position.scrollTo(y: 4_100)
                    case .up: app.position.scrollTo(y: 3_910)
                    case .toTheItem: app.position.scrollTo(id: move.item, anchor: .top)
                    }
                }
                let start = CGPoint(x: 40, y: 100), point = CGPoint(x: 40, y: 230)
                list.drag(start, point)
                list.drag(start, point)
                let before = place(list)
                if isDropped { list.drop(point) } else {
                    list.state.cancel()
                    list.model.onMove(list.model, try #require(move))
                }
                list.turn()
                list.settle(20)
                return (place(list), before, try #require(isDropped ? list.model.moves.first : move))
            }
            let ours = try ended(isDropped: true, nil), theirs = try ended(isDropped: false, ours.move)
            #expect(abs(theirs.place - theirs.before) > 50, "the app scrolled")
            #expect(abs(ours.place - theirs.place) <= 1, "the list is at \(ours.place), the app put it at \(theirs.place)")
        }

        /// A drop in a list that stands does nothing for this: no step, so no layout, and no look through the group, which
        /// here would be thousands of ids.
        @Test(arguments: [3, 200, 397] as [CGFloat]) func aListThatStandsIsNotSearched(y: CGFloat) throws {
            let list = ShownList(Model([Part(id: 0, items: (0..<10_000).map { Item(id: $0) })]))
            defer { list.close() }
            list.scroll(to: 200_000)
            list.settle(20)
            let start = CGPoint(x: 40, y: 150), point = CGPoint(x: 40, y: y)
            list.drag(start, point)
            list.drag(start, point)
            #expect(list.state.held != nil)
            let before = IDReads.count
            list.drop(point)
            list.turn()
            let read = IDReads.count - before
            #expect(list.model.moves.count == 1 && list.state.stepsBack == 0 && read <= 200, "\(list.state.stepsBack) steps, \(read) ids read")
        }
    }
}
