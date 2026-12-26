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
    private static let size = CGSize(width: 760, height: 640), middle = CGPoint(x: 40, y: 330), low = CGPoint(x: 40, y: size.height - 4)

    /// What is known so far, also when the run fails later.
    private(set) var costs = ScrollCosts()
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
    private let hand: MouseHand
    private let watch = MainThreadWatch()
    private var screen: NSScreen?
    private var framesPerSecond: Int { screen?.maximumFramesPerSecond ?? 60 }

    init(drops: Int, frames: Int = 240, farAway: CGFloat = 39 * CGFloat(items), isOffScreen: Bool = false) throws {
        (self.drops, self.frames, self.farAway, self.isOffScreen) = (drops, frames, farAway, isOffScreen)
        model = DemoModel(
            lists: DemoLists(long: DemoGroup.sample(items: Self.items, groups: 1, heights: .same), short: []), way: .none, look: DemoLook(hasSecondList: false)
        )
        model.showsScrollers = false
        (window, view) = try RunApp.window(DemoListsView(model: model), size: Self.size, isOffScreen: isOffScreen)
        hand = MouseHand(way: .queue, view: view, model: model)
        if isOffScreen { hand.post = { [weak window] in window?.sendEvent($0) } }
    }

    func run() async throws {
        defer { close() }
        do { try await measure() } catch {
            await hand.abort()
            throw error
        }
    }

    private func close() {
        watch.stop()
        window.orderOut(nil)
        window.contentView = nil
    }

    private func measure() async throws {
        if !isOffScreen { try await RunApp.takeKeyboard(window) }
        guard let screen = window.screen ?? NSScreen.screens.first else { throw RunFailure("no screen") }
        self.screen = screen
        watch.start(on: screen)
        model.built.isRecording = true
        try await RunApp.wait("the rows are built", limit: 3) { model.built.inList.now > 0 && scroller != nil }

        // The first one of a process does what is done only once. It counts for none of them.
        _ = try await scroll(.held)
        // Forth and back, so that none has the better time of the run.
        let ways: [ScrollCosts.Scroll] = [.alone, .library, .held]
        for way in ways + ways.reversed() { costs.scrolls[way, default: .init()] += try await scroll(way) }
        if !isOffScreen { costs.scrolls[.edge] = try await scrollAtTheEdge() }

        let half = drops / 2
        try await dropAlone(half)
        try await turn(to: .library)
        for _ in 0..<drops {
            for kind in [ScrollCosts.Drop.near, .jumped] {
                try await jump(to: 0)
                let row = try await take()
                if kind == .jumped { try await jump(to: farAway) }
                try note(try await letGo(from: row), kind)
            }
        }
        try await dropAlone(drops - half)
        try await dropAfterCrossing()
        for kind in ScrollCosts.Drop.allCases { if let problem = costs.drops[kind, default: .init()].problem { throw RunFailure("a drop \(kind.rawValue): \(problem)") } }
    }

    /// What the numbers were measured with.
    var conditions: String {
        "\(Self.items) items in one group, heights same, \(RunConditions.isReleaseBuild ? "release" : "debug") build, \(framesPerSecond) frames a second"
    }

    // MARK: The list

    private var scroller: NSScrollView? {
        func find(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(find).first }
        return find(view)
    }
    private var place: CGFloat { scroller?.contentView.bounds.minY ?? 0 }

    private func scroll(to y: CGFloat) {
        guard let scroller else { return }
        scroller.contentView.scroll(to: CGPoint(x: scroller.contentView.bounds.minX, y: y))
        scroller.reflectScrolledClipView(scroller.contentView)
    }

    /// Waits until the main thread has had next to nothing to do for a while, so that nothing before counts for what comes.
    private func rest() async throws {
        let from = CACurrentMediaTime()
        try await RunApp.wait("the main thread rests", limit: 5) {
            let busy = watch.turns.last { $0.work > 0.001 }?.end ?? 0
            return CACurrentMediaTime() - max(from, busy) >= 0.15
        }
        watch.clear(before: CACurrentMediaTime())
    }

    private func jump(to y: CGFloat) async throws {
        scroll(to: y)
        try await rest()
        // The end of a lazy list may move once its last rows are built.
        guard abs(place - y) < 1 else { throw RunFailure("the list does not go to \(y), but to \(place)") }
    }

    /// Builds the lists anew, also when they are shown in this way already: what is measured next has the same start each time.
    private func turn(to way: DragWay) async throws {
        for next in [way == .library ? DragWay.none : .library, way] {
            model.way = next
            try await rest()
            try await RunApp.wait("the rows are built again", limit: 3) { model.built.inList.now > 0 && scroller != nil }
        }
        try await jump(to: 0)
    }

    // MARK: Scrolling

    /// Does something at each frame of the display.
    /// - Parameter act: gets the number of the step, from 1.
    private func each(_ count: Int, _ act: @escaping (Int) -> Void = { _ in }) async throws -> ScrollCosts.Frames {
        // One more: the last step is over when the frame after it begins.
        var times: [Double] = [], places: [CGFloat] = []
        watch.clear(before: CACurrentMediaTime())
        model.built.clear(before: CACurrentMediaTime())
        watch.onTick = { [self] in
            guard times.count <= count else { return }
            times.append(CACurrentMediaTime())
            places.append(place)
            if times.count <= count { act(times.count) }
        }
        defer { watch.onTick = nil }
        try await RunApp.wait("\(count) frames are scrolled", limit: 5 + Double(count) / 30) { times.count > count }
        // The turn of that frame has to end as well.
        try await Task.sleep(for: .milliseconds(30))
        let steps = Array(times.dropLast()), first = times[0], until = times[count], turns = watch.turns
        return .init(
            work: ScrollCosts.work(of: steps, turns: turns, until: until), steps: count,
            late: MainThreadStops.find(turns: turns, ticks: watch.ticks, from: first, to: until, until: until, period: 1 / Double(framesPerSecond)).count,
            points: abs(places[count] - places[0]), evaluated: model.built.evaluations.count { $0 >= first && $0 < until }
        )
    }

    private func checked(_ frames: ScrollCosts.Frames, _ name: String) throws -> ScrollCosts.Frames {
        if let problem = frames.problem { throw RunFailure("\(name): \(problem)") }
        return frames
    }

    /// - Parameter step: points for each frame.
    private func scroll(to end: CGFloat, step: CGFloat, _ name: String) async throws -> ScrollCosts.Frames {
        let start = place, way = end - start
        let one = try await each(Int((abs(way) / step).rounded(.up))) { [self] number in
            scroll(to: way > 0 ? min(end, start + CGFloat(number) * step) : max(end, start - CGFloat(number) * step))
        }
        guard abs(place - end) < 1 else { throw RunFailure("\(name): the list was scrolled to \(place), not to \(end)") }
        return try checked(one, name)
    }

    private func scroll(_ way: ScrollCosts.Scroll) async throws -> ScrollCosts.Frames {
        try await turn(to: way == .alone ? .none : .library)
        let row = way == .held ? try await take() : nil
        let one = try await scroll(to: CGFloat(frames) * Self.rowHeight, step: Self.rowHeight, way.rawValue)
        if let row { _ = try await letGo(from: row) }
        return one
    }

    /// Held at the lower edge the library scrolls by itself, faster and faster. It is measured at its full speed.
    private func scrollAtTheEdge() async throws -> ScrollCosts.Frames {
        try await turn(to: .library)
        let row = try await take()
        try await hand.move(to: Self.low)
        var last: [(time: Double, place: CGFloat)] = []
        watch.onTick = { [self] in last = last.suffix(30) + [(CACurrentMediaTime(), place)] }
        defer { watch.onTick = nil }
        try await RunApp.wait("the list scrolls at full speed at its edge", limit: 12) {
            guard last.count > 30, let from = last.first, let to = last.last, to.time > from.time else { return false }
            return Double(to.place - from.place) / (to.time - from.time) >= 0.98 * Self.fullSpeed
        }
        let one = try checked(try await each(frames), ScrollCosts.Scroll.edge.rawValue)
        // Else it was near the end of the list, or slowed down.
        guard Double(one.points) >= 0.9 * Self.fullSpeed * Double(frames) / Double(framesPerSecond) else {
            throw RunFailure("the list went only \(one.points) points at its edge")
        }
        try await hand.move(to: Self.middle)
        _ = try await letGo(from: row)
        return one
    }

    // MARK: Drops

    /// The row that is taken: the first one that lies wholly below 100 points.
    private var taken: (row: Int, y: CGFloat) {
        let top = DemoGroup.headingHeight - place, row = Int(((100 - top) / Self.rowHeight).rounded(.up))
        return (row, top + (CGFloat(row) + 0.5) * Self.rowHeight)
    }

    /// - Returns: the place of the item in its group.
    private func take() async throws -> Int {
        let (row, y) = taken
        try await hand.drag(from: CGPoint(x: Self.middle.x, y: y), to: Self.middle)
        try await rest()
        return row
    }

    /// - Returns: the most work in one turn after the release, and how many rows further the item is now.
    private func letGo(from row: Int) async throws -> (work: Double, rows: Int) {
        let item = model.long[0].items[row].id
        model.calls = []
        let release = CACurrentMediaTime()
        _ = try await hand.letGo(at: Self.middle)
        try await Task.sleep(for: .seconds(DropFrames.window))
        let work = Turn.mostWork(in: watch.turns, from: release, to: release + DropFrames.window) * 1000
        // If it was not held all the time, no number of it means anything.
        guard model.calls.count == 1, model.calls[0].changed, model.calls[0].item == item, let now = model.long[0].items.firstIndex(where: { $0.id == item }) else {
            throw RunFailure("the held item was not moved: \(model.calls.count) moves")
        }
        return (work, now - row)
    }

    private func note(_ one: (work: Double, rows: Int), _ kind: ScrollCosts.Drop) throws {
        let wanted = kind == .near ? 0 : Int(farAway / Self.rowHeight)
        // Less than what fills the window. After a jump the list places its rows by an estimate of what lies above them.
        guard abs(abs(one.rows) - wanted) < (kind == .jumped ? max(Self.rowsInView, wanted / 50) : Self.rowsInView) else {
            throw RunFailure("a drop \(kind.rawValue): the item was moved by \(one.rows) rows, not by about \(wanted)")
        }
        costs.drops[kind, default: .init()].whole.append(one.work)
        costs.drops[kind, default: .init()].rows.append(one.rows)
    }

    /// The same moves by the app alone, with the list at the same places.
    private func dropAlone(_ count: Int) async throws {
        try await turn(to: .none)
        for _ in 0..<count {
            for kind in [ScrollCosts.Drop.near, .jumped] {
                try await jump(to: 0)
                let row = taken.row
                if kind == .jumped { try await jump(to: farAway) }
                try await moveAlone(from: row, kind)
            }
        }
    }

    private func moveAlone(from row: Int, _ kind: ScrollCosts.Drop) async throws {
        let items = model.long[0].items, item = items[row].id, seen = items.indices.filter { model.built.itemsInList[items[$0].id] != nil }
        guard !seen.isEmpty else { throw RunFailure("a move without the library, \(kind.rawValue): no row is in view") }
        // After a jump the list places its rows by an estimate, so there the row in the middle is asked for.
        let under = kind == .jumped ? seen[seen.count / 2] : Int((place + Self.middle.y - DemoGroup.headingHeight) / Self.rowHeight)
        // In a turn of its own, as a release is.
        try await Task.sleep(for: .milliseconds(30))
        let start = CACurrentMediaTime()
        model.move(item, toGroup: model.long[0].id, before: items[under].id)
        try await Task.sleep(for: .seconds(DropFrames.window))
        guard model.built.itemsInList[item] != nil, let now = model.long[0].items.firstIndex(where: { $0.id == item }) else {
            throw RunFailure("a move without the library, \(kind.rawValue): the item is not in view after it")
        }
        costs.drops[kind, default: .init()].alone.append(Turn.mostWork(in: watch.turns, from: start, to: start + DropFrames.window) * 1000)
        costs.drops[kind, default: .init()].aloneRows.append(now - row)
    }

    /// Every row in between is built on the way, a window full for each frame: at one row a frame it would take over a
    /// minute. Only one drop with the library and one without, as each takes over 5 s.
    private func dropAfterCrossing() async throws {
        for way in [DragWay.none, .library] {
            try await turn(to: way)
            let row = way == .library ? try await take() : taken.row
            _ = try await scroll(to: farAway, step: Self.size.height, "scrolling through the rows")
            try await rest()
            if way == .library { try note(try await letGo(from: row), .crossed) }
            else { try await moveAlone(from: row, .crossed) }
        }
    }
}
