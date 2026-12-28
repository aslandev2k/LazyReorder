import AppKit
import SwiftUI

/// Scrolls one group of 10,000 plain rows, with and without the library and with an item held, and drops items near
/// and far from where they were taken.
///
/// The screen is not recorded: that would only add work. That an item was held is known by its move.
final class ScrollRun {
    nonisolated static let items = 10_000
    /// One row for each frame.
    nonisolated static let rowHeight: CGFloat = 40
    nonisolated static let rowsInView = 16
    /// Points a second at the edge of a list after 6 s there: from then on it gets no faster.
    private static let fullSpeed = 3_600.0
    private static let size = CGSize(width: 760, height: 640), middle = CGPoint(x: 40, y: 330), nearBottomEdge = CGPoint(x: 40, y: size.height - 4)

    /// What is known so far, also when the run fails later.
    private(set) var costs = ScrollCosts()
    private(set) var readerCosts = ReaderCosts()
    private let drops: Int
    /// Of one scroll.
    private let frames: Int
    /// Points from the start to where an item is dropped far away.
    private let farAway: CGFloat
    /// For a test: beside every screen, without the keyboard. There no list scrolls by itself at its edge.
    private let isOffScreen: Bool
    private let model: DemoModel
    private let window: NSWindow
    private let view: NSView
    private let mouse: SimulatedMouse
    private let mainThreadWatch = MainThreadWatch()
    private var screen: NSScreen?
    /// What the drop that was last measured did.
    private var lastDrop: Dropped?
    private var framesPerSecond: Int { screen?.maximumFramesPerSecond ?? 60 }

    init(drops: Int, frames: Int = 240, farAway: CGFloat = 39 * CGFloat(items), isOffScreen: Bool = false) throws {
        (self.drops, self.frames, self.farAway, self.isOffScreen) = (drops, frames, farAway, isOffScreen)
        model = DemoModel(
            lists: DemoLists(firstList: DemoGroup.sample(items: Self.items, groups: 1, heights: .same), secondList: []), provider: .none, look: DemoLook(hasSecondList: false)
        )
        model.showsScrollers = false
        (window, view) = try RunApp.openWindow(DemoListsView(model: model), size: Self.size, isOffScreen: isOffScreen)
        mouse = SimulatedMouse(route: .queue, view: view, model: model)
        if isOffScreen { mouse.post = { [weak window] in window?.sendEvent($0) } }
    }

    func run() async throws {
        try await closingAfter { try await measure() }
    }

    /// With an item held at the lower edge at full speed, by the library's picture and by one of the app's: without and
    /// with a row, a group and a heading that react. Off screen, where no list scrolls by itself, the list is scrolled.
    func runAtEdgeWithReaders() async throws {
        try await closingAfter { try await measureReaders() }
    }

    /// Drops an item while the reaction of a row takes long, and looks at where it lands and at what the rows are told.
    func runWithSlowReader(drops: Int = 8) async throws -> SlowReaderResult {
        var result = SlowReaderResult()
        try await closingAfter { try await dropWithSlowReader(drops, &result) }
        return result
    }

    private func closingAfter(_ work: () async throws -> Void) async throws {
        defer { close() }
        do { try await work() } catch {
            await mouse.abort()
            throw error
        }
    }

    private func close() {
        mainThreadWatch.stop()
        window.orderOut(nil)
        window.contentView = nil
    }

    private func prepare() async throws {
        if !isOffScreen { try await RunApp.takeKeyboard(window) }
        guard let screen = window.screen ?? NSScreen.screens.first else { throw RunFailure("no screen") }
        self.screen = screen
        mainThreadWatch.start(on: screen)
        model.built.isRecording = true
        try await RunApp.wait("the rows are built", limit: 3) { model.built.inList.now > 0 && scrollView != nil }
    }

    private func measure() async throws {
        try await prepare()
        // The first one of a process does what is done only once. It counts for none of them.
        _ = try await scroll(.held)
        // Forth and back, so that none has the better time of the run.
        let scrollKinds: [ScrollCosts.Scroll] = [.withoutLibrary, .library, .held]
        for kind in scrollKinds + scrollKinds.reversed() { costs.scrolls[kind, default: .init()] += try await scroll(kind) }
        if !isOffScreen { costs.scrolls[.edge] = try await scrollAtTheEdge() }

        let half = drops / 2
        try await dropWithoutLibrary(half)
        try await rebuildLists(for: .library)
        for _ in 0..<drops {
            for kind in [ScrollCosts.Drop.near, .afterJump] {
                try await jump(to: 0)
                let row = try await pickUpItem()
                if kind == .afterJump { try await jump(to: farAway) }
                try note(try await dropAndMeasure(from: row), kind)
            }
        }
        try await dropWithoutLibrary(drops - half)
        try await dropAfterScrollingThrough()
        for kind in ScrollCosts.Drop.allCases { if let problem = costs.drops[kind, default: .init()].problem { throw RunFailure("a drop \(kind.rawValue): \(problem)") } }
    }

    /// Why no limit is judged here, if none is.
    var conditionProblems: [String] {
        (RunConditions.isReleaseBuild ? [] : ["a debug build"]) + (framesPerSecond == 120 ? [] : ["a display of \(framesPerSecond) frames a second, not 120"])
    }

    /// What the numbers were measured with.
    var conditions: String {
        "\(Self.items) items in one group, heights same, \(RunConditions.isReleaseBuild ? "release" : "debug") build, \(framesPerSecond) frames a second"
    }

    // MARK: The list

    private var scrollView: NSScrollView? {
        func find(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(find).first }
        return find(view)
    }
    private var scrollOffset: CGFloat { scrollView?.contentView.bounds.minY ?? 0 }

    private func scroll(to y: CGFloat) {
        guard let scrollView else { return }
        scrollView.contentView.scroll(to: CGPoint(x: scrollView.contentView.bounds.minX, y: y))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    /// Waits until the main thread has had next to nothing to do for a while, so that nothing before counts for what comes.
    private func waitUntilIdle() async throws {
        let from = CACurrentMediaTime()
        try await RunApp.wait("the main thread rests", limit: 5) {
            let busy = mainThreadWatch.turns.last { $0.workSeconds > 0.001 }?.end ?? 0
            return CACurrentMediaTime() - max(from, busy) >= 0.15
        }
        mainThreadWatch.clear(before: CACurrentMediaTime())
    }

    private func jump(to y: CGFloat) async throws {
        scroll(to: y)
        try await waitUntilIdle()
        // The end of a lazy list may move once its last rows are built.
        guard abs(scrollOffset - y) < 1 else { throw RunFailure("the list does not go to \(y), but to \(scrollOffset)") }
    }

    /// Builds the lists anew, also when they are shown in this way already: what is measured next has the same start each time.
    private func rebuildLists(for provider: ReorderProvider) async throws {
        for next in [provider == .library ? ReorderProvider.none : .library, provider] {
            model.provider = next
            try await waitUntilIdle()
            try await RunApp.wait("the rows are built again", limit: 3) { model.built.inList.now > 0 && scrollView != nil }
        }
        try await jump(to: 0)
    }

    // MARK: Scrolling

    /// Does something at each frame of the display.
    /// - Parameter act: gets the number of the step, from 1.
    private func measureSteps(_ count: Int, _ act: @escaping (Int) -> Void = { _ in }) async throws -> ScrollCosts.ScrollTotals {
        // One more: the last step is over when the frame after it begins.
        var times: [Double] = [], scrollOffsets: [CGFloat] = []
        mainThreadWatch.clear(before: CACurrentMediaTime())
        model.built.clear(before: CACurrentMediaTime())
        mainThreadWatch.onTick = { [self] in
            guard times.count <= count else { return }
            times.append(CACurrentMediaTime())
            scrollOffsets.append(scrollOffset)
            if times.count <= count { act(times.count) }
        }
        defer { mainThreadWatch.onTick = nil }
        try await RunApp.wait("\(count) frames are scrolled", limit: 5 + Double(count) / 30) { times.count > count }
        // The turn of that frame has to end as well.
        try await Task.sleep(for: .milliseconds(30))
        let steps = Array(times.dropLast()), first = times[0], until = times[count], turns = mainThreadWatch.turns
        return .init(
            workMs: ScrollCosts.workMs(of: steps, turns: turns, until: until), steps: count,
            late: MainThreadStalls.find(turns: turns, ticks: mainThreadWatch.ticks, from: first, to: until, until: until, period: 1 / Double(framesPerSecond)).count,
            points: abs(scrollOffsets[count] - scrollOffsets[0]), evaluated: model.built.evaluations.count { $0 >= first && $0 < until },
            told: model.reactions.toldRows.count { $0.time >= first && $0.time < until }
        )
    }

    private func requireUsable(_ frames: ScrollCosts.ScrollTotals, _ name: String) throws -> ScrollCosts.ScrollTotals {
        if let problem = frames.problem { throw RunFailure("\(name): \(problem)") }
        return frames
    }

    /// - Parameter step: points for each frame.
    private func scroll(to end: CGFloat, step: CGFloat, _ name: String) async throws -> ScrollCosts.ScrollTotals {
        let start = scrollOffset, distance = end - start
        let one = try await measureSteps(Int((abs(distance) / step).rounded(.up))) { [self] number in
            scroll(to: distance > 0 ? min(end, start + CGFloat(number) * step) : max(end, start - CGFloat(number) * step))
        }
        guard abs(scrollOffset - end) < 1 else { throw RunFailure("\(name): the list was scrolled to \(scrollOffset), not to \(end)") }
        return try requireUsable(one, name)
    }

    private func scroll(_ kind: ScrollCosts.Scroll) async throws -> ScrollCosts.ScrollTotals {
        try await rebuildLists(for: kind == .withoutLibrary ? .none : .library)
        let row = kind == .held ? try await pickUpItem() : nil
        let one = try await scroll(to: CGFloat(frames) * Self.rowHeight, step: Self.rowHeight, kind.rawValue)
        if let row { try await dropAndMeasure(from: row) }
        return one
    }

    /// Held at the lower edge the library scrolls by itself, faster and faster. It is measured at its full speed.
    private func scrollAtTheEdge() async throws -> ScrollCosts.ScrollTotals {
        try await rebuildLists(for: .library)
        let row = try await pickUpItem()
        try await mouse.continueDrag(to: Self.nearBottomEdge)
        var last: [(time: Double, scrollOffset: CGFloat)] = []
        mainThreadWatch.onTick = { [self] in last = last.suffix(30) + [(CACurrentMediaTime(), scrollOffset)] }
        defer { mainThreadWatch.onTick = nil }
        try await RunApp.wait("the list scrolls at full speed at its edge", limit: 12) {
            guard last.count > 30, let from = last.first, let to = last.last, to.time > from.time else { return false }
            return Double(to.scrollOffset - from.scrollOffset) / (to.time - from.time) >= 0.98 * Self.fullSpeed
        }
        let one = try requireUsable(try await measureSteps(frames), ScrollCosts.Scroll.edge.rawValue)
        // Else it was near the end of the list, or slowed down.
        guard Double(one.points) >= 0.9 * Self.fullSpeed * Double(frames) / Double(framesPerSecond) else {
            throw RunFailure("the list went only \(one.points) points at its edge")
        }
        try await mouse.continueDrag(to: Self.middle)
        try await dropAndMeasure(from: row)
        return one
    }

    // MARK: Views of the app that react

    /// The heading stays in view, so that it is there to react all the way down.
    private static func look(hasReactions: Bool, hasOwnPicture: Bool) -> DemoLook {
        DemoLook(hasSecondList: false, hasOwnPicture: hasOwnPicture, hasPinnedHeadings: true, foldsGroups: true, hasReactions: hasReactions)
    }

    private func measureReaders() async throws {
        try await prepare()
        // What is done only once counts for none.
        model.look = Self.look(hasReactions: true, hasOwnPicture: true)
        _ = try await scroll(.held)
        var moves: [Dropped] = []
        for hasOwnPicture in [false, true] {
            for hasReactions in [false, true, true, false] {
                model.look = Self.look(hasReactions: hasReactions, hasOwnPicture: hasOwnPicture)
                let kind = ReaderCosts.Kind(hasOwnPicture: hasOwnPicture, hasReactions: hasReactions)
                model.reactions.isRecording = true
                let one = isOffScreen ? try await scroll(.held) : try await scrollAtTheEdge()
                // Else the numbers say nothing of a reaction.
                let toldGroup = model.reactions.toldGroupCount
                guard !hasReactions || one.told >= frames / 8 && toldGroup > 0 else { throw RunFailure("the views did not react: rows were told \(one.told) times, the group \(toldGroup)") }
                model.reactions.isRecording = false
                readerCosts.edge[kind, default: .init()] += one
                // The drop that ends it, and one more after a drag over many rows: at the end the library takes back
                // what all of them were told.
                for isMore in [false, true] {
                    if isMore { try await dropAfterSomeRows() }
                    guard let dropped = lastDrop else { throw RunFailure("no drop was measured") }
                    readerCosts.drops[kind, default: []].append(.init(workMs: dropped.work, late: dropped.late))
                    moves.append(dropped)
                }
            }
        }
        // The same moves by the app alone: what of a drop is SwiftUI's own, see 4.5 of STANDARDS.md.
        try await rebuildLists(for: .none)
        for move in moves {
            try await jump(to: move.scrollOffset)
            try await moveWithoutLibrary(from: move.from, .afterJump)
        }
        readerCosts.withoutLibraryMs = costs.drops[.afterJump]?.workWithoutLibraryMs ?? []
    }

    private func dropAfterSomeRows() async throws {
        try await rebuildLists(for: .library)
        let row = try await pickUpItem()
        _ = try await scroll(to: CGFloat(frames / 2) * Self.rowHeight, step: Self.rowHeight, "a drag over some rows")
        try await dropAndMeasure(from: row)
    }

    /// The row under a point of the view, in a list that is not scrolled, and the edge of it the point is nearer to. None
    /// within 2 points of where the answer changes.
    private func place(at point: CGPoint) -> (row: Int, edge: VerticalEdge)? {
        let rows = (point.y - DemoGroup.headingHeight) / Self.rowHeight, inRow = (rows - rows.rounded(.down)) * Self.rowHeight
        guard inRow > 2, inRow < Self.rowHeight - 2, abs(inRow - Self.rowHeight / 2) > 2 else { return nil }
        return (Int(rows), inRow < Self.rowHeight / 2 ? .top : .bottom)
    }

    private func dropWithSlowReader(_ drops: Int, _ result: inout SlowReaderResult) async throws {
        try await prepare()
        model.look = Self.look(hasReactions: true, hasOwnPicture: false)
        model.reactions.secondsOfRow = SlowReaderResult.seconds
        // Where the pointer was in the last event the app got: what it has not got yet, no row can be told of.
        var pointers: [(time: Double, point: CGPoint)] = []
        func note(_ event: NSEvent) {
            let point = view.convert(event.locationInWindow, from: nil)
            pointers.append((CACurrentMediaTime(), view.isFlipped ? point : CGPoint(x: point.x, y: view.bounds.height - point.y)))
        }
        let monitor = isOffScreen ? nil : NSEvent.addLocalMonitorForEvents(matching: .leftMouseDragged) { note($0); return $0 }
        defer { monitor.map(NSEvent.removeMonitor) }
        if isOffScreen {
            mouse.post = { [weak window] event in
                if event.type == .leftMouseDragged { note(event) }
                window?.sendEvent(event)
            }
        }
        try await rebuildLists(for: .library)
        for drop in 0..<drops {
            try await jump(to: 0)
            pointers = []
            model.reactions.isRecording = true
            let from = try await pickUpItem(), item = model.firstList[0].items[from].id
            let items = model.firstList[0].items.map(\.id)
            // Down over some rows, back up, and to where it is let go: a quarter or three quarters into a row.
            let row = from + 4 + drop % 3, inRow = drop % 2 == 0 ? 0.25 : 0.75
            let end = CGPoint(x: Self.middle.x, y: DemoGroup.headingHeight + (CGFloat(row) + inRow) * Self.rowHeight)
            try await mouse.continueDrag(to: CGPoint(x: end.x, y: end.y + 3 * Self.rowHeight))
            try await mouse.continueDrag(to: end)
            // Every other two right behind the pointer, the others once it has rested.
            if drop % 4 >= 2 { try await Task.sleep(for: .milliseconds(300)) }
            model.movesSinceReset = []
            _ = try await mouse.release(at: end)
            try await Task.sleep(for: .seconds(DropFrames.observedSeconds))
            let told = model.reactions.toldRows, turns = mainThreadWatch.turns
            model.reactions.isRecording = false

            let wanted = inRow < 0.5 ? row - 1 : row
            result.drops += 1
            if model.movesSinceReset.count == 1, model.firstList[0].items.firstIndex(where: { $0.id == item }) == wanted { result.landed += 1 }
            var last: ReactionLog.ToldRow?
            for one in told where one.item != last?.item || one.edge != last?.edge {
                // A frame at least lies between the end of one reaction and the next telling.
                if let last, one.time - (last.time + SlowReaderResult.seconds) < 0.9 / Double(framesPerSecond) { result.twiceInAFrame += 1 }
                last = one
                result.told += 1
                if let pointer = pointers.last(where: { $0.time <= one.time }), let place = place(at: pointer.point),
                   items.indices.contains(place.row), items[place.row] != one.item || one.edge.map({ $0 != place.edge }) == true {
                    result.toldOfLeftPlace += 1
                }
                if let turn = turns.first(where: { $0.start <= one.time && $0.end >= one.time }) {
                    let inTurn = Double(told.count { $0.time >= turn.start && $0.time <= turn.end }) * SlowReaderResult.seconds
                    result.stoodStillMs.append((turn.end - turn.start) * 1000)
                    result.appMs.append(inTurn * 1000)
                }
            }
        }
    }

    // MARK: Drops

    /// The row that is taken: the first one that lies wholly below 100 points.
    private var rowToPickUp: (row: Int, y: CGFloat) {
        let top = DemoGroup.headingHeight - scrollOffset, row = Int(((100 - top) / Self.rowHeight).rounded(.up))
        return (row, top + (CGFloat(row) + 0.5) * Self.rowHeight)
    }

    /// - Returns: the place of the item in its group.
    private func pickUpItem() async throws -> Int {
        let (row, y) = rowToPickUp
        try await mouse.pressAndDrag(from: CGPoint(x: Self.middle.x, y: y), to: Self.middle)
        try await waitUntilIdle()
        return row
    }

    private struct Dropped {
        /// The most work in one turn after the release.
        let work: Double
        /// How many rows further the item is now.
        let rows: Int
        /// Where the item was in its group, and how far the list was scrolled at the release.
        let from: Int, scrollOffset: CGFloat
        /// How often the main thread was late for a frame after the release.
        let late: Int
    }

    @discardableResult private func dropAndMeasure(from row: Int) async throws -> Dropped {
        let item = model.firstList[0].items[row].id
        model.movesSinceReset = []
        let offset = scrollOffset, release = CACurrentMediaTime()
        _ = try await mouse.release(at: Self.middle)
        try await Task.sleep(for: .seconds(DropFrames.observedSeconds))
        let end = release + DropFrames.observedSeconds
        let work = Turn.mostWorkSeconds(in: mainThreadWatch.turns, from: release, to: end) * 1000
        let late = MainThreadStalls.find(turns: mainThreadWatch.turns, ticks: mainThreadWatch.ticks, from: release, to: end, until: end, period: 1 / Double(framesPerSecond)).count
        // If it was not held all the time, no number of it means anything.
        guard model.movesSinceReset.count == 1, model.movesSinceReset[0].didChangeOrder, model.movesSinceReset[0].item == item, let now = model.firstList[0].items.firstIndex(where: { $0.id == item }) else {
            throw RunFailure("the held item was not moved: \(model.movesSinceReset.count) moves")
        }
        let dropped = Dropped(work: work, rows: now - row, from: row, scrollOffset: offset, late: late)
        lastDrop = dropped
        return dropped
    }

    private func note(_ one: Dropped, _ kind: ScrollCosts.Drop) throws {
        let wanted = kind == .near ? 0 : Int(farAway / Self.rowHeight)
        // Less than what fills the window. After a jump the list places its rows by an estimate of what lies above them.
        guard abs(abs(one.rows) - wanted) < (kind == .afterJump ? max(Self.rowsInView, wanted / 50) : Self.rowsInView) else {
            throw RunFailure("a drop \(kind.rawValue): the item was moved by \(one.rows) rows, not by about \(wanted)")
        }
        costs.drops[kind, default: .init()].wholeTurnWorkMs.append(one.work)
        costs.drops[kind, default: .init()].rowsMoved.append(one.rows)
    }

    /// The same moves by the app alone, with the list at the same places.
    private func dropWithoutLibrary(_ count: Int) async throws {
        try await rebuildLists(for: .none)
        for _ in 0..<count {
            for kind in [ScrollCosts.Drop.near, .afterJump] {
                try await jump(to: 0)
                let row = rowToPickUp.row
                if kind == .afterJump { try await jump(to: farAway) }
                try await moveWithoutLibrary(from: row, kind)
            }
        }
    }

    private func moveWithoutLibrary(from row: Int, _ kind: ScrollCosts.Drop) async throws {
        let items = model.firstList[0].items, item = items[row].id, seen = items.indices.filter { model.built.itemsInList[items[$0].id] != nil }
        guard !seen.isEmpty else { throw RunFailure("a move without the library, \(kind.rawValue): no row is in view") }
        // After a jump the list places its rows by an estimate, so there the row in the middle is asked for.
        let under = kind == .afterJump ? seen[seen.count / 2] : Int((scrollOffset + Self.middle.y - DemoGroup.headingHeight) / Self.rowHeight)
        // In a turn of its own, as a release is.
        try await Task.sleep(for: .milliseconds(30))
        let start = CACurrentMediaTime()
        model.move(item, toGroup: model.firstList[0].id, before: items[under].id)
        try await Task.sleep(for: .seconds(DropFrames.observedSeconds))
        guard model.built.itemsInList[item] != nil, let now = model.firstList[0].items.firstIndex(where: { $0.id == item }) else {
            throw RunFailure("a move without the library, \(kind.rawValue): the item is not in view after it")
        }
        costs.drops[kind, default: .init()].workWithoutLibraryMs.append(Turn.mostWorkSeconds(in: mainThreadWatch.turns, from: start, to: start + DropFrames.observedSeconds) * 1000)
        costs.drops[kind, default: .init()].rowsMovedWithoutLibrary.append(now - row)
    }

    /// Every row in between is built on the way, a window full for each frame: at one row a frame it would take over a
    /// minute. Only one drop with the library and one without, as each takes over 5 s.
    private func dropAfterScrollingThrough() async throws {
        for provider in [ReorderProvider.none, .library] {
            try await rebuildLists(for: provider)
            let row = provider == .library ? try await pickUpItem() : rowToPickUp.row
            _ = try await scroll(to: farAway, step: Self.size.height, "scrolling through the rows")
            try await waitUntilIdle()
            if provider == .library { try note(try await dropAndMeasure(from: row), .afterScrollingThrough) }
            else { try await moveWithoutLibrary(from: row, .afterScrollingThrough) }
        }
    }
}
