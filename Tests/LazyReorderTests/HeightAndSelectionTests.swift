import AppKit
import SwiftUI
import Synchronization
import Testing
@testable import LazyReorder

extension HiddenWindowListTests {
    /// Heights that change, far down in 10,000 rows from 28 to 160 high, with nothing held and while an item is held.
    /// What is expected is worked out from the frames before the change.
    @Suite struct HeightTests {
        enum ChangedRowPosition: String, CaseIterable { case inSight, cutOff, rightAbove, farAbove, below, farBelow }
        nonisolated static let mixed: [CGFloat] = [28, 44, 32, 96, 60, 28, 160, 40]
        private typealias Row = (id: Int, frame: CGRect)

        /// Leaps far down, so that nothing above was ever built, and goes on until a row is cut off by half.
        private func farDown() throws -> HiddenWindowList {
            let list = HiddenWindowList(.twentyGroupsOf500 { Self.mixed[$0 % 8] })
            list.scroll(to: 40_000)
            list.waitUntilStill(10)
            let first = try #require(seen(list).first { $0.frame.minY >= 0 && $0.frame.height >= 40 })
            list.scroll(to: scrollOffset(list) + first.frame.midY)
            list.waitUntilStill(10)
            return list
        }

        private func scrollOffset(_ list: HiddenWindowList) -> CGFloat { list.scrollView?.contentView.bounds.minY ?? -1 }
        private func built(_ list: HiddenWindowList) -> [Int: CGRect] { list.state.rowRecords.compactMapValues(\.row?.frame) }
        /// From the top.
        private func seen(_ list: HiddenWindowList) -> [Row] {
            built(list).filter { $0.value.maxY > 0.5 && $0.value.minY < 399.5 }.map { (id: $0.key, frame: $0.value) }.sorted { $0.frame.minY < $1.frame.minY }
        }
        private func setHeight(_ height: CGFloat, of id: Int, in list: HiddenWindowList) { list.model.groups[id / 500].items[id % 500].height = height }

        /// Holds a row in the upper half of the list over the lower half of one further down.
        private func hold(_ list: HiddenWindowList) throws -> (id: Int, point: CGPoint) {
            let rows = seen(list), own = try #require(rows.first { $0.frame.minY > 0 }), over = try #require(rows.last { $0.frame.maxY < 330 })
            let point = CGPoint(x: 40, y: over.frame.maxY - 6)
            #expect(own.id < over.id - 1)
            list.hold(from: CGPoint(x: 40, y: own.frame.minY + 10), at: point)
            #expect(list.state.heldItemID == own.id && list.state.line != nil)
            list.waitUntilStill(2)
            return (own.id, point)
        }

        /// The line is between the rows as they are drawn now, also at the edge of the list when the place is further on.
        private func expectLine(_ list: HiddenWindowList, at y: CGFloat, _ name: String) throws {
            let wanted = min(max(try #require(line(at: y, seen(list)), "\(name)"), 1), 399)
            #expect(abs((list.state.line?.midY ?? -1) - wanted) < 0.6, "\(name): the line at \(list.state.line?.midY ?? -1), not \(wanted)")
            let green = try #require(list.pixelRows(of: .green, x: 150), "\(name): the line is drawn")
            #expect(abs(CGFloat(green.lowerBound + green.upperBound + 1) / 2 - wanted) <= 1.1, "\(name): the line is drawn at \(green), not \(wanted)")
        }

        /// Lets go: the item goes to where the line is now, in the first turn.
        /// - Parameter rest: how many points are left of the app's own animation of a height, if there is one. Item 0,
        ///   above all that this moves, is at once where it stays. Another one goes on with it, as all below it do.
        private func dropAndCheck(_ list: HiddenWindowList, _ held: (id: Int, point: CGPoint), _ name: String, rest: CGFloat? = nil) throws {
            let rows = seen(list), under = try #require(rows.first { $0.frame.minY <= held.point.y && held.point.y < $0.frame.maxY })
            let next = held.point.y >= under.frame.midY ? under.id + 1 : under.id, there = try #require(line(at: held.point.y, rows))
            list.drop(held.point)
            list.turn()
            // The edge of a red row between two pixels is pale too.
            #expect(list.pixelRows(of: .green, x: 150) == nil && list.colors(inPixelColumn: 100).count { $0 == .dimmedRed } <= 2, "\(name)")
            // Beside itself, or before the one that follows it, is its own place.
            if under.id == held.id || next == held.id || next == held.id + 1 { #expect(list.model.moves.isEmpty, "\(name)"); return }
            #expect(list.model.moves.map(\.itemID) == [held.id] && list.model.moves.first?.nextItemID == next, "\(name)")
            let own = try #require(built(list)[held.id], "\(name)")
            if let rest {
                let end = try #require(expectedFrames(in: list)[held.id]), most = held.id > 0 ? rest + 1 : 0.01
                #expect(abs(own.minY - end.minY) <= most && abs(own.height - end.height) <= most, "\(name): \(own), it goes to \(end), \(rest) are left")
                return
            }
            #expect(abs((next > held.id ? own.maxY : own.minY) - there) < 0.6, "\(name): \(own), the place was at \(there)")
        }

        /// The first rows as the heights say, under the first heading.
        private func expectedFrames(in list: HiddenWindowList) -> [Int: CGRect] {
            var top: CGFloat = 36, all: [Int: CGRect] = [:]
            for item in list.model.groups[0].items.prefix(9) {
                all[item.id] = CGRect(x: 0, y: top, width: 300, height: item.height)
                top += item.height
            }
            return all
        }

        /// The line for these rows: at the edge of the one under the pointer that its half says.
        private func line(at y: CGFloat, _ rows: [Row]) -> CGFloat? {
            rows.first { $0.frame.minY <= y && y < $0.frame.maxY }.map { y >= $0.frame.midY ? $0.frame.maxY : $0.frame.minY }
        }

        /// In the first frame every row is where the new height puts it, and nothing moves after that.
        @Test(arguments: ChangedRowPosition.allCases, [false, true]) func onlyTheRowsBelowMoveAndAtOnce(position: ChangedRowPosition, isHeld: Bool) throws {
            for new in [20.0, 75, 300] as [CGFloat] {
                let list = try farDown()
                defer { list.close() }
                let held = isHeld ? try hold(list) : nil
                let before = seen(list), first = before[0]
                #expect(first.frame.minY < -10 && before.count >= 4)
                let id = switch position {
                case .inSight: before[2].id
                case .cutOff: first.id
                case .rightAbove: first.id - 1
                case .farAbove: first.id / 2
                case .below: before[before.count - 1].id + 1
                case .farBelow: before[before.count - 1].id + 3_000
                }
                let old = Self.mixed[id % 8], isSeen = position == .inSight || position == .cutOff
                #expect(old != new)
                setHeight(new, of: id, in: list)
                list.turn()
                // A row that is cut off keeps its upper edge. Out of sight then, it keeps its lower one, and the others stay.
                let stays = position == .cutOff && first.frame.minY + new <= 0
                let now = built(list), name = "Item \(id) from \(old) to \(new)"
                for row in before {
                    let shift = isSeen && !stays && row.id > id ? new - old : 0
                    guard row.id != id, row.frame.minY + shift < 399 else { continue }
                    let top = try #require(now[row.id]?.minY, "\(name): Item \(row.id) is gone")
                    #expect(abs(top - row.frame.minY - shift) < 0.1, "\(name): Item \(row.id) moved by \(top - row.frame.minY), not \(shift)")
                }
                if isSeen { #expect(now[id].map { abs($0.height - new) < 0.1 } == true, "\(name)") }
                if let held {
                    #expect(list.state.heldItemID == held.id)
                    try expectLine(list, at: held.point.y, name)
                }
                list.waitUntilStill(10)
                let later = built(list)
                for (row, frame) in now where frame.maxY > 0 && frame.minY < 400 { #expect(later[row] == frame, "\(name): Item \(row) moves later") }

                if let held { try dropAndCheck(list, held, name) }
            }
        }

        /// The row of the held item gets higher where it is. What is held at the pointer stays as it was taken.
        @Test(arguments: [15.0, 60]) func theHeldItemsOwnRowMayChange(new: CGFloat) throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            let point = CGPoint(x: 40, y: 330)
            list.hold(from: CGPoint(x: 40, y: 250), at: point)
            list.waitUntilStill(2)
            let before = built(list), layer = try #require(list.state.overlay?.shownPictureLayer), picture = layer.frame, image = list.state.overlay?.shownPicture
            setHeight(new, of: 5, in: list)
            list.turn()
            let now = built(list)
            #expect(now[5] == CGRect(x: 0, y: 236, width: 300, height: new) && list.state.overlay?.shownPictureLayer === layer && layer.frame == picture && list.state.overlay?.shownPicture === image)
            for (id, frame) in before where id != 5 && frame.minY < 330 { #expect(now[id]?.minY == frame.minY + (id > 5 ? new - 40 : 0), "Item \(id)") }
            #expect(list.colors(inPixelColumn: 290)[240] == .dimmedRed, "still dimmed")
            let line = try #require(line(at: 330, seen(list)))
            #expect(list.state.line?.midY == line)
            list.drop(point)
            list.turn()
            #expect(list.model.moves.count == 1 && built(list)[5].map { $0.height == new && abs($0.maxY - line) < 0.1 } == true)
            #expect(list.pixelRows(of: .dimmedRed) == nil && list.pixelRows(of: .green) == nil)
        }

        /// Its row is taken down when that happens: nobody is told of the new height until the drop.
        @Test(arguments: [15.0, 100]) func theHeldItemsRowMayChangeOutOfSight(new: CGFloat) throws {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            let start = CGPoint(x: 40, y: 250), point = CGPoint(x: 40, y: 200)
            list.hold(from: start, at: point)
            list.scroll(to: 2_000)
            list.waitUntilStill()
            #expect(list.state.rowRecords[5] == nil)
            let before = seen(list)
            setHeight(new, of: 5, in: list)
            list.turn()
            #expect(seen(list).map(\.frame) == before.map(\.frame) && list.state.heldItemID == 5, "nothing that is seen moves")
            let line = try #require(list.state.line?.midY)
            list.drop(point)
            list.turn()
            let own = try #require(built(list)[5])
            #expect(own.height == new && (abs(own.minY - line) < 0.6 || abs(own.maxY - line) < 0.6), "\(own), the line was at \(line)")
            #expect(list.pixelRows(of: .red).map { abs($0.count - Int(new)) <= 1 } == true && list.pixelRows(of: .dimmedRed) == nil)
        }

        /// Rows that changed while they were not built come into view as high as they are now, and none jumps.
        @Test(arguments: [20.0, 300], [false, true]) func scrolledUpToRowsThatChangedNothingJumps(new: CGFloat, isHeld: Bool) throws {
            let list = try farDown()
            defer { list.close() }
            let first = seen(list)[0].id, changed = [first - 3, first - 8, first - 9]
            let held = isHeld ? try hold(list) : nil
            for id in changed {
                #expect(list.state.rowRecords[id] == nil, "Item \(id) is not built when it changes")
                setHeight(new, of: id, in: list)
            }
            list.waitUntilStill()
            var steps = 0, found: Set<Int> = []
            while found.count < 3, steps < 400 {
                let before = seen(list)
                list.scroll(to: scrollOffset(list) - 10)
                let now = built(list)
                for row in before where row.frame.minY < 389 { #expect(now[row.id].map { abs($0.minY - row.frame.minY - 10) < 0.1 } == true, "Item \(row.id) at step \(steps)") }
                for id in changed where now[id].map({ $0.maxY > 0 }) == true {
                    #expect(now[id]?.height == new)
                    found.insert(id)
                }
                if let held { try expectLine(list, at: held.point.y, "step \(steps)") }
                steps += 1
            }
            #expect(found.count == 3 && list.state.rowRecords.count <= 20, "after \(steps) steps \(found) came into view, \(list.state.rowRecords.count) rows are built")
            guard let held else { return }
            #expect(list.state.heldItemID == held.id)
            try dropAndCheck(list, held, "after \(steps) steps")
        }

        /// Rows of up to 1,600 high. SwiftUI may lose its place among them, whoever draws the list: so what a change
        /// does is compared with the same list without the library.
        @Test func amongVeryHighRowsItIsAsWithoutTheLibrary() throws {
            let heights: [CGFloat] = [28, 700, 40, 33, 1_600, 90, 52, 28, 310, 61, 44]
            func frames(isWithoutLibrary: Bool, at start: CGFloat, id wanted: Int, to new: CGFloat) throws -> (was: [Int: CGRect], now: [Int: CGRect], isInSight: Bool) {
                let model = ListModel.twentyGroupsOf500 { heights[$0 % heights.count] }, recorder = RowFrameRecorder(), state = DragState<Int, Int>()
                let window = NSWindow(contentRect: CGRect(origin: .zero, size: HiddenWindowList.size), styleMask: [.titled], backing: .buffered, defer: true)
                window.isReleasedWhenClosed = false
                let view = NSHostingView(rootView: Compared(model: model, recorder: recorder, state: state, isWithoutLibrary: isWithoutLibrary))
                view.sizingOptions = []
                window.contentView = view
                defer { window.contentView = nil }
                func waitUntilStill() { turnUntil("the rows stand", stillTurns: 10, snapshot: { recorder.frames }, condition: { !recorder.frames.isEmpty }) { view.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) } }
                waitUntilStill()
                var seen: [Int: CGRect] { recorder.frames.filter { $0.value.maxY > 0 && $0.value.minY < 400 } }
                func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
                let scrollView = try #require(firstScrollView(in: view))
                scrollView.contentView.scroll(to: CGPoint(x: 0, y: start))
                scrollView.reflectScrolledClipView(scrollView.contentView)
                waitUntilStill()
                let first = try #require(recorder.frames.filter { $0.value.maxY > 0 }.min { $0.value.minY < $1.value.minY }).key, id = first + wanted
                let was = seen
                model.groups[id / 500].items[id % 500].height = new
                view.layoutSubtreeIfNeeded()
                CFRunLoopRunInMode(.defaultMode, 0, false)
                view.layoutSubtreeIfNeeded()
                return (was, seen, was[id] != nil)
            }
            for start in [30_000.0, 333_333] as [CGFloat] { for id in [-40, -1, 0, 1, 2] { for new in [20.0, 900] as [CGFloat] {
                let withoutLibrary = try frames(isWithoutLibrary: true, at: start, id: id, to: new), withLibrary = try frames(isWithoutLibrary: false, at: start, id: id, to: new)
                // The plain list is seen to move where it can: the changed row was in sight, as the first one always is.
                #expect(withoutLibrary.isInSight ? withoutLibrary.now != withoutLibrary.was : id != 0, "nothing moved without the library: from \(start), \(id) after the first one, to \(new)")
                #expect(!withoutLibrary.now.isEmpty && withoutLibrary.now == withLibrary.now, "from \(start), \(id) after the first one, to \(new)")
            } } }
        }

        /// Shows a step of a `ManualAnimation`, and waits until it is there and was looked at three times: so the last one
        /// is watched after the animation has ended, and what the library puts off runs between the looks. A clock is not
        /// waited for: on a busy Mac one is past the animation before enough of it was seen.
        /// - Parameter check: makes a turn, and says what holds in every one, also between two steps.
        private func show(
            _ fraction: Double, of progress: AnimationProgress, _ what: Comment, sourceLocation: SourceLocation = #_sourceLocation, until isThere: () -> Bool, check: () throws -> Void
        ) async throws {
            progress.fraction.withLock { $0 = fraction }
            var checkCount = 0
            try await sleepUntil(what, sourceLocation: sourceLocation, snapshot: { checkCount }, condition: { checkCount >= 3 }) {
                // Asked before the look, so that the step is there for it: a picture taken to ask draws the step, too.
                let wasThere = isThere()
                // Only a `#require` throws there, and it has said so itself.
                try? check()
                if wasThere { checkCount += 1 }
            }
        }

        /// The app animates a height. In each turn a row is told where it is drawn, the line is between two rows as they
        /// are drawn, the held item's own row stays dimmed, and nothing jumps, also not at the end.
        @Test(arguments: [(2, 40.0, 100.0), (2, 100, 40), (5, 40, 100), (5, 100, 40)], [nil, 0, 5])
        func aHeightThatIsAnimatedTakesTheLineAlong(change: (id: Int, old: Double, new: Double), held: Int?) async throws {
            for (y, dropsAtOnce) in held == nil ? [(0, false)] : [(290, false), (290, true), (325, false), (325, true)] as [(CGFloat, Bool)] {
                let list = HiddenWindowList(.twentyGroupsOf500()), name = "Item \(change.id) from \(change.old) to \(change.new), held \(held ?? -1) at \(y)"
                defer { list.close() }
                setHeight(change.old, of: change.id, in: list)
                list.waitUntilStill(3)
                // To the right: the picture is beside the columns that are read.
                let point = CGPoint(x: 250, y: y)
                if let held { list.hold(from: CGPoint(x: 40, y: try #require(built(list)[held]).minY + 14), at: point); list.waitUntilStill(3) }
                #expect(list.state.heldItemID == held && (held == nil || list.state.line != nil))
                let before = built(list)
                list.state.rowEvaluationCount = 0
                list.model.rowEvaluationCount = 0
                let progress = AnimationProgress()
                withAnimation(Animation(ManualAnimation(progress: progress))) { setHeight(change.new, of: change.id, in: list) }
                var last = change.old, wanted = change.old, between = 0
                /// What holds in every turn, also between two steps.
                func checkFrame() throws {
                    list.turn()
                    let now = built(list), height = try #require(now[change.id]).height
                    // A jump is neither the step before nor the one that is shown: so is one the wrong way.
                    #expect(abs(height - last) < 0.01 || abs(height - wanted) < 0.01, "\(name): \(last) to \(height), the step is \(wanted)")
                    last = height
                    for (id, frame) in before where id != change.id && frame.minY < 280 {
                        #expect(now[id].map { abs($0.minY - frame.minY - (id > change.id ? height - change.old : 0)) < 0.1 && $0.height == 40 } == true, "\(name): Item \(id)")
                    }
                    // The one with a color is drawn where it is told. The line may cover one end of it.
                    let red = try #require(now[5]), drawn = try #require(list.pixelRows(of: held == 5 ? .dimmedRed : .red, x: 100), "\(name)")
                    #expect(abs(CGFloat(drawn.lowerBound) - red.minY) <= 2 && abs(CGFloat(drawn.upperBound + 1) - red.maxY) <= 2, "\(name): drawn at \(drawn), told \(red)")
                    if held != nil { try expectLine(list, at: y, name) }
                    let whole = CGRect(origin: .zero, size: HiddenWindowList.size), visible = list.state.rowRecords.values.compactMap { $0.row?.viewport }
                    #expect(visible.count == now.count && visible.allSatisfy { abs($0.minY) < 0.01 && abs($0.maxY - 400) < 0.01 && $0.minX == whole.minX && $0.width == whole.width }, "\(name): \(visible)")
                }
                // To be let go in the middle of it, the three steps between come before that.
                for fraction in dropsAtOnce ? [0.125, 0.25, 0.5] : [0.25, 0.5, 0.75, 1] {
                    wanted = change.old + (change.new - change.old) * fraction
                    try await show(fraction, of: progress, "\(name): \(wanted) high", until: { abs(last - wanted) < 0.01 }, check: checkFrame)
                    if last > 41, last < 99 { between += 1 }
                }
                #expect(between >= 3, "\(name): the animation was seen, \(between)")
                #expect(dropsAtOnce || last == change.new)
                #expect(list.model.rowEvaluationCount == 1 && list.state.rowEvaluationCount <= 1, "\(name): \(list.model.rowEvaluationCount), \(list.state.rowEvaluationCount)")
                if let held { try dropAndCheck(list, (id: held, point: point), name, rest: dropsAtOnce ? abs(change.new - last) : nil) }
                // Let go in the middle of it, the animation goes on.
                if dropsAtOnce {
                    progress.fraction.withLock { $0 = 1 }
                    list.wait("the animation of the height is over") { built(list)[change.id].map { abs($0.height - change.new) < 0.01 } == true }
                }
                list.waitUntilStill()
                for (id, frame) in expectedFrames(in: list) where frame.minY < 400 { #expect(built(list)[id] == frame, "\(name): Item \(id) at the end") }
                let red = try #require(expectedFrames(in: list)[5])
                #expect(list.pixelRows(of: .red, x: 100) == Int(red.minY)...Int(red.maxY) - 1, "\(name): drawn there at the end")
            }
        }

        /// A view above the container gets higher or lower in an animation of the app, and the list below it goes along: the
        /// line is drawn where two rows are drawn to meet. The mouse stands still, so it goes to the rows that come under it.
        @Test(arguments: [(0.0, 60.0), (60, 0)]) func aHeightAboveTheContainerThatIsAnimatedTakesTheLineAlong(change: (old: Double, new: Double)) async throws {
            let surroundings = RowSurroundings(above: change.old)
            let list = HiddenWindowList(.twentyGroupsOf500()) { ListWithSurroundings(model: $0, state: $1, surroundings: surroundings) }
            defer { list.close() }
            // Over the lower half of Item 4, right above the red one.
            let point = CGPoint(x: 250, y: 230)
            list.hold(from: CGPoint(x: 40, y: 90), at: point)
            list.waitUntilStill(3)
            let progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { surroundings.above = change.new }
            var between: Set<Int> = []
            /// What holds in every turn, also between two steps.
            func checkFrame() throws {
                list.turn()
                let green = try #require(list.pixelRows(of: .green, x: 100)), red = try #require(list.pixelRows(of: .red, x: 100))
                // Where the red row starts, from the middle of what is seen of it: each end is off its own way. Rows of
                // 40 meet there and every 40 from it. The mouse stays where it was in the window: over the upper half of
                // a row the line is at its start, over the lower half at its end, and at the very middle either way.
                let top = CGFloat(red.lowerBound + red.upperBound + 1) / 2 - 20, mouse = point.y + change.old
                // How far the mouse is into the row under it.
                let remainder = (mouse - top).truncatingRemainder(dividingBy: 40), into = remainder < 0 ? remainder + 40 : remainder, start = mouse - into
                let edges = abs(into - 20) <= 1 ? [start, start + 40] : [into < 20 ? start : start + 40]
                let drawn = CGFloat(green.lowerBound + green.upperBound + 1) / 2
                #expect(edges.contains { abs(drawn - $0) <= 1.5 }, "the line at \(green), not at \(edges), the row at \(red), \(list.state.line as Any)")
                if red.lowerBound > 240, red.lowerBound < 294 { between.insert(red.lowerBound) }
            }
            for fraction in [0.25, 0.5, 0.75, 1] {
                // By the middle of the red row, as above: the line may be over one of its ends.
                let middle = change.old + (change.new - change.old) * fraction + 256
                try await show(fraction, of: progress, "the middle of the red row is at \(middle)", until: { list.pixelRows(of: .red, x: 100).map { abs(Double($0.lowerBound + $0.upperBound + 1) / 2 - middle) <= 2 } == true }, check: checkFrame)
            }
            // By its top: the line may end up over its last pixels.
            #expect(between.count >= 3 && list.pixelRows(of: .red, x: 100)?.lowerBound == Int(change.new) + 236)
            // Where the line is at the end, in the window.
            let last = try #require(list.pixelRows(of: .green, x: 100))
            #expect(CGFloat(last.lowerBound + last.upperBound + 1) / 2 == (change.new == 60 ? 216 : 276), "\(last)")
            // The mouse in the container as it stands now.
            try dropAndCheck(list, (id: 1, point: CGPoint(x: point.x, y: point.y + change.old - change.new)), "after it")
        }

        /// The app animates how large the rows are drawn: in each turn they are told where they are drawn, and the line is
        /// between two of them.
        @Test(arguments: [(1.0, 0.5), (0.5, 1)], [150.0, 215]) func aScaleThatIsAnimatedTakesTheLineAlong(change: (old: Double, new: Double), y: CGFloat) async throws {
            let surroundings = RowSurroundings(scale: change.old)
            let list = HiddenWindowList(.twentyGroupsOf500()) { ListWithSurroundings(model: $0, state: $1, surroundings: surroundings) }
            defer { list.close() }
            let own = try #require(built(list)[1])
            list.hold(from: CGPoint(x: 100, y: own.midY), at: CGPoint(x: 290, y: y))
            list.waitUntilStill(3)
            #expect(list.state.heldItemID == 1 && list.state.line != nil)
            let progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { surroundings.scale = change.new }
            var between: Set<Int> = [], worst: CGFloat = 0
            /// What holds in every turn, also between two steps.
            func checkFrame() throws {
                list.turn()
                let red = try #require(built(list)[5]), drawn = try #require(list.pixelRows(of: .red, x: 150))
                worst = max(worst, abs(CGFloat(drawn.lowerBound) - red.minY), abs(CGFloat(drawn.upperBound + 1) - red.maxY))
                if drawn.lowerBound > 122, drawn.lowerBound < 232 { between.insert(drawn.lowerBound) }
                try expectLine(list, at: y, "drawn at \(drawn)")
            }
            for fraction in [0.25, 0.5, 0.75, 1] {
                // The red row is from 236 to 276, scaled from the top. By its middle: the line may be over one of its ends.
                let middle = 256 * (change.old + (change.new - change.old) * fraction)
                try await show(fraction, of: progress, "the middle of the red row is at \(middle)", until: { list.pixelRows(of: .red, x: 150).map { abs(Double($0.lowerBound + $0.upperBound + 1) / 2 - middle) <= 2 } == true }, check: checkFrame)
            }
            #expect(worst <= 2 && between.count >= 3, "\(worst) points off, at \(between.count) places between")
        }

        /// The background of an empty group goes along too when the app animates a height above it.
        @Test func theBackgroundOfAnEmptyGroupGoesAlong() async throws {
            let list = HiddenWindowList(ListModel([ItemGroup(id: 0, items: (0..<5).map { Item(id: $0) }), ItemGroup(id: 1, items: [])]))
            defer { list.close() }
            // Two headings of 36 and five rows: the empty group is from 272 to 304, and goes down by 20.
            let point = CGPoint(x: 250, y: 298)
            list.hold(from: CGPoint(x: 40, y: 50), at: point)
            list.waitUntilStill(3)
            #expect(list.state.highlight?.minY == 272 && list.state.highlight?.height == 32)
            let progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { setHeight(60, of: 2, in: list) }
            var between = 0
            /// What holds in every turn, also between two steps.
            func checkFrame() throws {
                list.turn()
                let last = try #require(built(list)[4]), area = try #require(list.state.highlight)
                #expect(abs(area.minY - last.maxY - 36) < 0.6, "at \(area.minY), the row above ends at \(last.maxY)")
            }
            for fraction in [0.25, 0.5, 0.75, 1] {
                // The row above the second heading, not the background: it is what the background has to follow.
                let end = 236 + 20 * fraction
                try await show(fraction, of: progress, "the row above ends at \(end)", until: { built(list)[4].map { abs($0.maxY - end) < 0.01 } == true }, check: checkFrame)
                if let area = list.state.highlight, area.minY > 273, area.minY < 291 { between += 1 }
            }
            #expect(between >= 3 && list.state.highlight?.minY == 292, "\(between) steps between, at last \(list.state.highlight as Any)")
            list.drop(point)
            list.turn()
            #expect(list.model.groups.map { $0.items.map(\.id) } == [[1, 2, 3, 4], [0]] && list.state.highlight == nil)
        }

        /// The empty group gets higher or lower itself. The one of a list with nothing else in it stands for all of the
        /// list, also while it does.
        @Test(arguments: [(40.0, 100.0), (100, 40)], [false, true])
        func theBackgroundOfAnEmptyGroupThatChangesIsAsHighAsItIsDrawn(change: (old: Double, new: Double), isAlone: Bool) async throws {
            let model = EmptyGroupModel(isAlone: isAlone, height: change.old), state = DragState<Int, Int>()
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: HiddenWindowList.size), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: ResizableEmptyGroupList(model: model, state: state))
            view.sizingOptions = []
            window.contentView = view
            defer { window.contentView = nil }
            func turn() { view.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.001, false); view.layoutSubtreeIfNeeded() }
            turnUntil("the lists are placed", stillTurns: 20, snapshot: { DragSnapshot(state) }, condition: { state.rowRecords[0]?.row != nil }, turn: turn)
            // The held item is in a list beside it, or above the empty group in the same one.
            let place = try #require(state.rowRecords[0]?.row?.frame), point = CGPoint(x: 100, y: isAlone ? 10 : 50)
            for _ in 0..<2 { state.drag(from: CGPoint(x: place.midX, y: place.midY), to: point, takesPicture: true) }
            turnUntil("the empty group has the background", stillTurns: 3, snapshot: { DragSnapshot(state) }, condition: { state.highlight != nil }, turn: turn)
            let first = try #require(state.highlight)
            #expect(isAlone ? first == CGRect(x: 0, y: 0, width: 150, height: 400) : first == CGRect(x: 0, y: 40, width: 150, height: change.old), "\(first)")
            // A step is shown when the test says so, not when a clock does: a busy Mac makes the turns between two steps
            // long, and an animation by the clock is then over before enough of it was seen.
            let progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { model.height = change.new }
            var between = 0, last = change.old
            /// What holds in every turn, also between two steps.
            func checkFrame() {
                turn()
                guard let area = state.highlight, let drawn = state.emptyGroups[1]?.emptyGroup?.frame else {
                    Issue.record("no background or no empty group")
                    return
                }
                #expect((drawn.height - last) * (change.new - change.old) >= 0, "\(last) to \(drawn.height)")
                last = drawn.height
                #expect(isAlone ? area == first : area == drawn && drawn.minY == 40, "\(area), drawn at \(drawn)")
            }
            for fraction in [0.25, 0.5, 0.75, 1] {
                progress.fraction.withLock { $0 = fraction }
                let wanted = change.old + (change.new - change.old) * fraction
                try await sleepUntil("the empty group is \(wanted) high", snapshot: { last }, condition: { abs(last - wanted) < 0.01 }, turn: checkFrame)
                if last > 41, last < 99 { between += 1 }
            }
            #expect(between >= 3 && abs(last - change.new) < 0.01, "\(between) steps between, at last \(last)")
            state.cancel()
        }

        /// The app shows what is inside its list smaller or larger. The part in which the list is seen stays the same, for a
        /// row and for an empty group: also scrolled, from right to left, and while the app animates the height of a row.
        @Test(arguments: [0.5, 1, 2], [LayoutDirection.leftToRight, .rightToLeft])
        func aScaledStackIsSeenWhereItsListIs(scale: CGFloat, direction: LayoutDirection) async throws {
            let model = ScaledModel(), state = DragState<Int, Int>()
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: CGSize(width: 360, height: 420)), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: ScaledList(model: model, state: state, scale: scale).environment(\.layoutDirection, direction))
            view.sizingOptions = []
            window.contentView = view
            defer { window.contentView = nil }
            func turn() { view.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.001, false); view.layoutSubtreeIfNeeded() }
            turnUntil("the row and the empty group are placed", stillTurns: 20, snapshot: { DragSnapshot(state) }, condition: { state.rowRecords[0]?.row != nil && !state.emptyGroups.isEmpty }, turn: turn)
            let area = CGRect(x: 30, y: 10, width: 300, height: 390)
            func expectSeen(_ name: String) throws {
                let row = try #require(state.rowRecords[0]?.row), emptyGroup = try #require(state.emptyGroups[1]?.emptyGroup)
                for (kind, place) in [("row", row.viewport), ("empty group", emptyGroup.viewport)] {
                    let seen = try #require(place)
                    let differences = [seen.minX - area.minX, seen.minY - area.minY, seen.width - area.width, seen.height - area.height]
                    #expect(differences.allSatisfy { abs($0) < 0.01 }, "\(kind), \(name): \(seen)")
                }
            }
            #expect(abs(try #require(state.rowRecords[0]?.row).frame.height - 40 * scale) < 0.01)
            try expectSeen("at first")

            func firstScrollView(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(firstScrollView).first }
            let list = try #require(firstScrollView(in: view))
            let before = try #require(state.rowRecords[0]?.row).frame.minY
            list.contentView.scroll(to: CGPoint(x: 0, y: 15))
            list.reflectScrolledClipView(list.contentView)
            turnUntil("the rows say where they are after the scroll", stillTurns: 5, snapshot: { DragSnapshot(state) }, turn: turn)
            #expect(abs(try #require(state.rowRecords[0]?.row).frame.minY - before + 15) < 0.01)
            try expectSeen("scrolled")

            let progress = AnimationProgress()
            withAnimation(Animation(ManualAnimation(progress: progress))) { model.height = 100 }
            var between = 0, last: CGFloat = 40
            /// What holds in every turn, also between two steps.
            func checkFrame() throws {
                turn()
                last = try #require(state.rowRecords[0]?.row).frame.height / scale
                try expectSeen("\(last) high")
            }
            for fraction in [0.25, 0.5, 0.75, 1] {
                let wanted = 40 + 60 * fraction
                try await show(fraction, of: progress, "the row is \(wanted) high", until: { abs(last - wanted) < 0.01 }, check: checkFrame)
                if last > 41, last < 99 { between += 1 }
            }
            #expect(between >= 3 && abs(last - 100) < 0.01, "\(between) steps between, at last \(last)")
        }

        /// Rows that end between two pixels touch all the same, and are told so: each stands where the heights say, and
        /// at every step of a drag the line is where two of them meet, or in the middle of the space between them.
        @Test(arguments: [1.0, 2], [0.0, 7.3]) func rowsThatEndBetweenTwoPixelsStandWhereTheHeightsSay(scale: CGFloat, spacing: CGFloat) throws {
            for heights in [[30.6], [28.25], [30.6, 28.25]] as [[CGFloat]] {
                let list = HiddenWindowList(.twentyGroupsOf500 { heights[$0 % heights.count] }, spacing: spacing, scale: scale), name = "\(heights) by \(spacing) at \(scale)"
                defer { list.close() }
                var top = 36 + spacing, expectedRowFrames: [CGRect] = []
                for id in 0..<16 {
                    expectedRowFrames.append(CGRect(x: 0, y: top, width: 300, height: heights[id % heights.count]))
                    top += heights[id % heights.count] + spacing
                }
                func expectRowsAtExpectedFrames() {
                    for (id, frame) in built(list) where id < expectedRowFrames.count {
                        #expect(abs(frame.minY - expectedRowFrames[id].minY) < 0.01 && abs(frame.maxY - expectedRowFrames[id].maxY) < 0.01, "\(name): Item \(id) at \(frame), not \(expectedRowFrames[id])")
                    }
                }
                #expect(built(list).count >= 10)
                expectRowsAtExpectedFrames()
                // Not at the very middle of a row: there the last digit of a number says which half it is.
                for y in stride(from: 40.0, through: 396, by: 1.7) as StrideThrough<CGFloat> where !expectedRowFrames.contains(where: { abs($0.midY - y) < 0.01 }) {
                    list.hold(from: CGPoint(x: 40, y: expectedRowFrames[1].midY), at: CGPoint(x: 40, y: y))
                    // The nearest row, of two as near the lower one.
                    func distance(_ id: Int) -> CGFloat { max(expectedRowFrames[id].minY - y, y - expectedRowFrames[id].maxY, 0) }
                    let near = try #require(expectedRowFrames.indices.min { (distance($0), -$0) < (distance($1), -$1) })
                    let isAfter = y >= expectedRowFrames[near].midY, edge = isAfter ? expectedRowFrames[near].maxY + spacing / 2 : near > 0 ? expectedRowFrames[near].minY - spacing / 2 : expectedRowFrames[near].minY
                    #expect(abs((list.state.line?.midY ?? -1) - min(max(edge, 1), 399)) < 0.01, "\(name): held at \(y) the line is at \(list.state.line?.midY ?? -1), not \(edge)")
                }
                list.turn()
                expectRowsAtExpectedFrames()
                // Far down, and between two pixels.
                for offset in [10_000.3, 70_123.55] {
                    list.scroll(to: offset)
                    list.waitUntilStill(10)
                    let rows = built(list).filter { $0.key % 500 != 499 }
                    let gaps = rows.compactMap { id, frame in built(list)[id + 1].map { $0.minY - frame.maxY } }
                    #expect(gaps.count >= 8 && gaps.allSatisfy { abs($0 - spacing) < 0.01 }, "\(name): \(gaps)")
                }
                list.state.cancel()
            }
        }

        /// The rows that did not change are not evaluated again, also those that move, and neither is what the library
        /// puts around each.
        @Test func onlyTheRowThatChangedIsEvaluated() {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.model.rowEvaluationCount = 0
            list.state.rowEvaluationCount = 0
            setHeight(30, of: 4_000, in: list)
            list.waitUntilStill()
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 0, "it is not built")
            let before = Set(list.state.rowRecords.keys)
            setHeight(60, of: 2, in: list)
            list.waitUntilStill()
            #expect(list.model.rowEvaluationCount == 1 && list.state.rowEvaluationCount <= 1, "\(list.model.rowEvaluationCount), \(list.state.rowEvaluationCount)")
            #expect(before.isSuperset(of: list.state.rowRecords.keys))
        }

        /// The place depends on the pointer alone, however high the held item and its picture are.
        @Test func theSizeOfTheHeldItemChangesNoPlace() throws {
            func lines(_ own: CGFloat, picture: CGFloat? = nil) throws -> [CGFloat] {
                // Below the others, so that they stand where they stand.
                let model = ListModel([ItemGroup(id: 0, items: (0..<8).map { Item(id: $0) } + [Item(id: 8, height: own)])])
                let list = HiddenWindowList(model, preview: picture.map { height in { _ in Color.red.frame(width: 50, height: height) } })
                defer { list.close() }
                return try stride(from: 40.0, to: 340, by: 7).map { y in
                    list.hold(from: CGPoint(x: 40, y: 358), at: CGPoint(x: 40, y: y), takesPicture: picture == nil)
                    #expect(list.state.heldItemID == 8)
                    return try #require(list.state.line).midY
                }
            }
            let usual = try lines(40)
            #expect(Set(usual).count == 8)
            #expect(try lines(5) == usual && lines(700) == usual && lines(40, picture: 4) == usual && lines(40, picture: 900) == usual)
        }

        /// 10,000 items: as few rows are built after a drop as before it, near the start and far down.
        @Test(arguments: [0.0, 100_000]) func afterADropOnlyTheRowsNearTheVisibleAreaAreBuilt(scrolled: CGFloat) {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.hold(from: CGPoint(x: 40, y: 250), at: CGPoint(x: 40, y: 200))
            if scrolled > 0 { list.scroll(to: scrolled); list.waitUntilStill(10) }
            #expect(list.state.heldItemID == 5 && (9...14).contains(list.state.rowRecords.count))
            list.model.rowEvaluationCount = 0
            list.drop(CGPoint(x: 40, y: 100))
            list.turn()
            #expect(list.model.moves.count == 1 && (9...15).contains(list.state.rowRecords.count), "\(list.state.rowRecords.count)")
            list.waitUntilStill(10)
            #expect((9...14).contains(list.state.rowRecords.count), "\(list.state.rowRecords.count)")
            #expect(list.model.rowEvaluationCount <= 2, "\(list.model.rowEvaluationCount)")
        }
    }
}

/// How far a `ManualAnimation` is, from 0 to 1.
private nonisolated final class AnimationProgress: Sendable { let fraction = Mutex(0.0) }

/// An animation that stands where the test says, whatever the clock says.
private nonisolated struct ManualAnimation: CustomAnimation {
    let progress: AnimationProgress

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        let fraction = progress.fraction.withLock { $0 }
        if fraction >= 1 { return nil }
        var value = value
        value.scale(by: fraction)
        return value
    }

    static func == (one: ManualAnimation, other: ManualAnimation) -> Bool { one.progress === other.progress }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(progress)) }
}

/// An empty group of any height: under a row in one list, or alone in a list with the row in another one beside it.
@Observable private final class EmptyGroupModel {
    let isAlone: Bool
    var height: CGFloat
    init(isAlone: Bool, height: CGFloat) { (self.isAlone, self.height) = (isAlone, height) }
}

private struct ResizableEmptyGroupList: View {
    let model: EmptyGroupModel
    let state: DragState<Int, Int>

    var body: some View {
        HStack(spacing: 0) {
            list {
                if !model.isAlone { row }
                LazyReorderForEach([Item](), in: 1) { _ in Color.white } empty: { Color.yellow.frame(height: model.height) }
            }
            list { if model.isAlone { row } }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }

    private var row: some View { LazyReorderForEach([Item(id: 0)], in: 0) { _ in Color.white.frame(height: 40) } }
    private func list(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView { LazyVStack(spacing: 0, content: content) }.scrollIndicators(.never).frame(width: 150)
    }
}

/// What is around the rows of a list, or done to them.
@Observable private final class RowSurroundings {
    var above: CGFloat
    var scale: CGFloat
    init(above: CGFloat = 0, scale: CGFloat = 1) { (self.above, self.scale) = (above, scale) }
}

/// The usual list under a view of any height, with its stack scaled.
private struct ListWithSurroundings: View {
    let model: ListModel
    let state: DragState<Int, Int>
    let surroundings: RowSurroundings

    var body: some View {
        VStack(spacing: 0) {
            Color.white.frame(height: surroundings.above)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.groups) { group in
                        Color.white.frame(height: 36)
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    }
                }
                .scaleEffect(surroundings.scale, anchor: .top)
            }
            .scrollIndicators(.never)
            .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { _ in }, preview: nil, state: state))
            .tint(Color(red: 0, green: 1, blue: 0))
        }
    }
}

@Observable private final class ScaledModel { var height: CGFloat = 40 }

/// A row, an empty group and more, scaled inside a list that is seen from 30, 10 on, 300 wide and 390 high.
private struct ScaledList: View {
    let model: ScaledModel
    let state: DragState<Int, Int>
    let scale: CGFloat

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                Color.white.frame(height: 20)
                LazyReorderForEach([Item(id: 0)], in: 0) { _ in Color.white.frame(height: model.height) }
                LazyReorderForEach([Item](), in: 1) { _ in Color.white } empty: { Color.yellow.frame(height: 50) }
                Color.white.frame(height: 1_000)
            }
            .scaleEffect(scale, anchor: .top)
        }
        .scrollIndicators(.never)
        .frame(width: 300, height: 390)
        .padding(EdgeInsets(top: 10, leading: 30, bottom: 20, trailing: 30))
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0, 1], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }
}

private final class RowFrameRecorder { var frames: [Int: CGRect] = [:] }

/// The same rows with and without the library, each telling where it is.
private struct Compared: View {
    let model: ListModel
    let recorder: RowFrameRecorder
    let state: DragState<Int, Int>
    let isWithoutLibrary: Bool

    var body: some View {
        let list = ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    Color.white.frame(height: 36)
                    if isWithoutLibrary { ForEach(group.items, content: row) } else { LazyReorderForEach(group.items, in: group.id, row: row) }
                }
            }
        }
        .scrollIndicators(.never)
        .coordinateSpace(.named("list"))
        if isWithoutLibrary { list } else {
            list.modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { _ in }, preview: nil, state: state))
        }
    }

    private func row(_ item: Item) -> some View {
        TestRow(item: item, model: model)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("list")) } action: { recorder.frames[item.id] = $0 }
            .onDisappear { recorder.frames[item.id] = nil }
    }
}

/// The app's own selection, by a tap on a row, in a window beside every screen.
extension HiddenWindowListTests {
    @Suite struct SelectionTests {
        @Observable final class Picked { var ids: Set<Int> = [2] }

        private struct SelectList: View {
            let model: ListModel
            let picked: Picked
            let state: DragState<Int, Int>

            var body: some View {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(model.groups[0].items, in: 0) { item in
                            Color.white.frame(height: 40)
                                .overlay { if picked.ids.contains(item.id) { Color.red } }
                                .contentShape(.rect)
                                .onTapGesture { picked.ids = [item.id] }
                        }
                    }
                }
                .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state))
            }
        }

        /// A drag of another item, and one of the selected item, leave the selection as it is. A click changes it.
        @Test func aDragLeavesTheSelection() async throws {
            let model = ListModel([ItemGroup(id: 0, items: (0..<9).map { Item(id: $0) })]), picked = Picked(), state = DragState<Int, Int>()
            let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: SelectList(model: model, picked: picked, state: state))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            // An event tells of no end of its work, and a click is to move nothing: the list has to stand for some turns.
            func waitUntilStill() async throws {
                struct SelectionSnapshot: Equatable { let drag: DragSnapshot, moves: Int, picked: Set<Int> }
                try await sleepUntil(stillTurns: 5, snapshot: { SelectionSnapshot(drag: DragSnapshot(state), moves: model.moves.count, picked: picked.ids) }, turn: view.layoutSubtreeIfNeeded)
            }
            func mouse(_ ys: [CGFloat]) async throws {
                let steps = ys.enumerated().map { ($0 == 0 ? NSEvent.EventType.leftMouseDown : .leftMouseDragged, $1) } + [(.leftMouseUp, ys[ys.count - 1])]
                for (type, y) in steps {
                    window.sendEvent(try #require(NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                    )))
                    try await waitUntilStill()
                }
            }
            func isThere() -> Bool { state.rowRecords[5]?.row != nil && state.overlay?.window != nil }
            try await sleepUntil("Item 5 is placed in a list in the window", stillTurns: 5, snapshot: isThere, condition: isThere, turn: view.layoutSubtreeIfNeeded)
            // Item 5 before item 1, then the selected one to the end.
            try await mouse([220, 200, 120, 50])
            #expect(model.moves == [LazyReorderMove(itemID: 5, groupID: 0, nextItemID: 1)] && picked.ids == [2])
            #expect(model.groups[0].items.map(\.id) == [0, 5, 1, 2, 3, 4, 6, 7, 8])
            try await mouse([140, 160, 300, 355])
            #expect(model.moves.last == LazyReorderMove(itemID: 2, groupID: 0, nextItemID: nil) && picked.ids == [2])
            try await mouse([100])
            #expect(picked.ids == [1] && model.moves.count == 2, "a click still selects")
        }
    }
}
