import Observation
import SwiftUI

/// How the lists of the demo are dragged.
nonisolated enum DragWay: String, CaseIterable, Sendable {
    case none
    /// SwiftUI's own `reorderable()`, macOS 27 and later.
    case system
    /// The library of this package.
    case library

    static var possible: [DragWay] {
        // `reorderable()` came with the SDK of Swift 6.4. An older one still builds the demo, without it.
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) { return [.none, .system, .library] }
        #endif
        return [.none, .library]
    }
}

/// One call of the app's move code.
nonisolated struct MoveCall: Codable, Equatable, Sendable {
    let item: Int
    let group: Int
    /// The item it is put before. None: the end of the group.
    let before: Int?
    /// Whether the order is another one after it.
    let changed: Bool
    /// When the call came, in seconds of the media clock.
    let at: Double
    /// Processor time of the app's own work in the call, in seconds.
    let work: Double
}

@Observable final class DemoModel {
    private(set) var long: [DemoGroup]
    private(set) var short: [DemoGroup]
    var way: DragWay
    /// The item that is painted so that the recorder finds it in a picture of the screen.
    var markedItem: Int?
    var mark = MarkedPixels.Mark.fuchsia
    var showsScrollers = true
    var look: DemoLook
    /// Every call of the move since the start, for the window to show.
    private(set) var told: [MoveCall] = []
    @ObservationIgnored var calls: [MoveCall] = []
    /// Told in each call, before anything of it is drawn.
    @ObservationIgnored var called: () -> Void = {}
    @ObservationIgnored let built = BuiltItems()
    @ObservationIgnored let controls = ControlLog()
    /// What the system said of the drag, in order, each once.
    @ObservationIgnored private(set) var phases: [String] = []
    /// Whether an item is held now. Known of the system's drag, and of the library's when the list changes meanwhile.
    @ObservationIgnored private(set) var isHeld = false
    /// When an item was last let go, in seconds of the media clock.
    @ObservationIgnored private(set) var endedAt = 0.0
    @ObservationIgnored private let change: HoldChange?
    /// How long an item is held before the change comes.
    @ObservationIgnored private let changeDelay: Duration
    @ObservationIgnored private var changing: Task<Void, Never>?

    init(
        lists: DemoLists = .sample(), way: DragWay = .none, markedItem: Int? = nil,
        look: DemoLook = DemoLook(), change: HoldChange? = nil, changeDelay: Duration = .seconds(1)
    ) {
        self.look = look
        self.change = change
        self.changeDelay = changeDelay
        long = lists.long
        short = lists.short
        self.way = way
        self.markedItem = markedItem
    }

    var lists: DemoLists { DemoLists(long: long, short: short) }

    func clearPhases() { phases = [] }

    func note(_ phase: DragSession.Phase) {
        let text = "\(phase)"
        if phases.last != text { phases.append(text) }
        let isHeld = switch phase {
        case .initial, .active: true
        default: false
        }
        hold(isHeld)
    }

    /// An item is held from now on, or no longer.
    func hold(_ isHeld: Bool) {
        if self.isHeld, !isHeld { endedAt = CACurrentMediaTime() }
        if self.isHeld != isHeld { changeWhileHeld(isHeld) }
        self.isHeld = isHeld
    }

    var changesWhileHeld: Bool { change != nil }

    private func changeWhileHeld(_ isHeld: Bool) {
        changing?.cancel()
        guard isHeld, let change else { return }
        changing = Task {
            try? await Task.sleep(for: changeDelay)
            // Also when the item was let go just as the time was over.
            guard !Task.isCancelled else { return }
            var lists = lists
            if lists.apply(change) { write(lists) }
        }
    }

    /// As an app changes it at any time. Returns whether the item is there.
    @discardableResult func setHeight(_ height: CGFloat, of id: Int) -> Bool {
        var lists = lists
        guard lists.setHeight(height, of: id) else { return false }
        write(lists)
        return true
    }

    /// A list that stays the same is not written, so it is not drawn again.
    private func write(_ lists: DemoLists) {
        if lists.long != long { long = lists.long }
        if lists.short != short { short = lists.short }
    }

    /// Opens a closed group, or closes an open one.
    func toggle(_ group: Int) {
        var lists = lists
        for index in lists.long.indices where lists.long[index].id == group { lists.long[index].isOpen.toggle() }
        for index in lists.short.indices where lists.short[index].id == group { lists.short[index].isOpen.toggle() }
        write(lists)
    }

    func move(_ id: Int, toGroup group: Int, before next: Int?) {
        let at = CACurrentMediaTime(), start = Clock.threadWork()
        var lists = lists
        let changed = lists.move(id, toGroup: group, before: next)
        if changed { write(lists) }
        let call = MoveCall(item: id, group: group, before: next, changed: changed, at: at, work: Clock.threadWork() - start)
        calls.append(call)
        told.append(call)
        called()
    }
}
