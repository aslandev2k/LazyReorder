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
    var showsScrollers = true
    @ObservationIgnored var calls: [MoveCall] = []
    @ObservationIgnored let built = BuiltItems()
    /// What the system said of the drag, in order, each once.
    @ObservationIgnored private(set) var phases: [String] = []
    /// Whether the system holds an item now.
    @ObservationIgnored private(set) var isHeld = false
    /// When the system last let go of an item, in seconds of the media clock.
    @ObservationIgnored private(set) var endedAt = 0.0

    init(lists: DemoLists = .sample(), way: DragWay = .none, markedItem: Int? = nil) {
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
        if self.isHeld, !isHeld { endedAt = CACurrentMediaTime() }
        self.isHeld = isHeld
    }

    func move(_ id: Int, toGroup group: Int, before next: Int?) {
        let at = CACurrentMediaTime(), start = Clock.threadWork()
        var lists = lists
        let changed = lists.move(id, toGroup: group, before: next)
        // A list that stays the same is not written, so it is not drawn again.
        if changed, lists.long != long { long = lists.long }
        if changed, lists.short != short { short = lists.short }
        calls.append(MoveCall(item: id, group: group, before: next, changed: changed, at: at, work: Clock.threadWork() - start))
    }
}
