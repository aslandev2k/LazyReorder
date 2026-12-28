import LazyReorder
import Observation
import SwiftUI

/// How the lists of the demo are dragged.
nonisolated enum ReorderProvider: String, CaseIterable, Sendable {
    case none
    /// SwiftUI's own `reorderable()`, macOS 27 and later.
    case system
    /// The library of this package.
    case library

    static var possible: [ReorderProvider] {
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
    let didChangeOrder: Bool
    /// When the call came, in seconds of the media clock.
    let time: Double
    /// Processor time of the app's own work in the call, in seconds.
    let workSeconds: Double
    /// Where the item was and where it is, as the library told them. None: SwiftUI's own way tells neither.
    var source: LazyReorderPlace<Int, Int>? = nil
    var destination: LazyReorderPlace<Int, Int>? = nil

    /// The keys of the file a run writes stay as they are, whatever the names here.
    private enum CodingKeys: String, CodingKey {
        case item, group, before
        case didChangeOrder = "changed"
        case time = "at"
        case workSeconds = "work"
    }
}

/// What the views of the demo that react to a drag were told, for the runs that measure them.
final class ReactionLog {
    /// A row that is told of the place was evaluated, at a time of the media clock.
    struct ToldRow: Equatable {
        let item: Int
        /// None: the item is refused there.
        let edge: VerticalEdge?
        let time: Double
    }

    /// How long the reaction of a row that is told takes: the run with a slow one.
    var secondsOfRow = 0.0
    /// Only noted while recording.
    private(set) var toldRows: [ToldRow] = []
    /// How often a view around a list was evaluated with the item over its group.
    private(set) var toldGroupCount = 0
    var isRecording = false { didSet { (toldRows, toldGroupCount) = ([], 0) } }

    func noteRow(_ item: Int, isNearest: Bool, edge: VerticalEdge?) {
        guard isNearest || edge != nil else { return }
        if isRecording { toldRows.append(ToldRow(item: item, edge: edge, time: CACurrentMediaTime())) }
        // As slow code of an app is: the main thread stands still.
        if secondsOfRow > 0 { usleep(useconds_t(secondsOfRow * 1_000_000)) }
    }

    func noteGroup(isTargeted: Bool) { if isRecording, isTargeted { toldGroupCount += 1 } }
}

@Observable final class DemoModel {
    private(set) var firstList: [DemoGroup]
    private(set) var secondList: [DemoGroup]
    var provider: ReorderProvider
    /// The item that is painted so that the recorder finds it in a picture of the screen.
    var markedItem: Int?
    var mark = MarkedPixels.Mark.fuchsia
    var showsScrollers = true
    var look: DemoLook
    /// Every call of the move since the start, for the window to show.
    private(set) var moveHistory: [MoveCall] = []
    @ObservationIgnored var movesSinceReset: [MoveCall] = []
    /// Told in each call, before anything of it is drawn.
    @ObservationIgnored var didMove: () -> Void = {}
    @ObservationIgnored let built = BuiltRowCounter()
    @ObservationIgnored let controls = ControlLog()
    @ObservationIgnored let reactions = ReactionLog()
    /// What the system said of the drag, in order, each once.
    @ObservationIgnored private(set) var phases: [String] = []
    /// Whether an item is held now, as the system or the library says.
    @ObservationIgnored private(set) var isHeld = false
    /// What the library told last of a drag.
    private(set) var lastDragChange: LazyReorderDrag<DemoItem.ID, DemoGroup.ID>?
    /// What happened in the drags since this was emptied, for the checks.
    @ObservationIgnored var dragEventsSinceReset: [LazyReorderDragEvent] = []
    /// When an item was last let go, in seconds of the media clock.
    @ObservationIgnored private(set) var lastReleaseTime = 0.0
    @ObservationIgnored private let change: ChangeWhileHeld?
    /// How long an item is held before the change comes.
    @ObservationIgnored private let changeDelay: Duration
    @ObservationIgnored private var changing: Task<Void, Never>?

    init(
        lists: DemoLists = .sample(), provider: ReorderProvider = .none, markedItem: Int? = nil,
        look: DemoLook = DemoLook(), change: ChangeWhileHeld? = nil, changeDelay: Duration = .seconds(1)
    ) {
        self.look = look
        self.change = change
        self.changeDelay = changeDelay
        firstList = lists.firstList
        secondList = lists.secondList
        self.provider = provider
        self.markedItem = markedItem
    }

    var lists: DemoLists { DemoLists(firstList: firstList, secondList: secondList) }

    func clearPhases() { phases = [] }

    func note(_ phase: DragSession.Phase) {
        let text = "\(phase)"
        if phases.last != text { phases.append(text) }
        let isHeld = switch phase {
        case .initial, .active: true
        default: false
        }
        setHeld(isHeld)
    }

    /// What the library tells of a drag.
    func note(_ drag: LazyReorderDrag<DemoItem.ID, DemoGroup.ID>) {
        setHeld(drag.isInProgress)
        dragEventsSinceReset.append(drag.event)
        lastDragChange = drag
    }

    /// An item is held from now on, or no longer.
    func setHeld(_ isHeld: Bool) {
        if self.isHeld, !isHeld { lastReleaseTime = CACurrentMediaTime() }
        if self.isHeld != isHeld { changeWhileHeld(isHeld) }
        self.isHeld = isHeld
    }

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
        if lists.firstList != firstList { firstList = lists.firstList }
        if lists.secondList != secondList { secondList = lists.secondList }
    }

    /// Opens a closed group, or closes an open one.
    func toggle(_ group: Int) {
        var lists = lists
        for index in lists.firstList.indices where lists.firstList[index].id == group { lists.firstList[index].isOpen.toggle() }
        for index in lists.secondList.indices where lists.secondList[index].id == group { lists.secondList[index].isOpen.toggle() }
        write(lists)
    }

    /// Every move of the library ends here: of a drop, and of the menu of a row.
    func perform(_ move: LazyReorderMove<DemoItem.ID, DemoGroup.ID>) {
        self.move(move.itemID, toGroup: move.destination.groupID, before: move.destination.nextItemID, source: move.source, destination: move.destination)
    }

    func move(_ id: Int, toGroup group: Int, before next: Int?, source: LazyReorderPlace<Int, Int>? = nil, destination: LazyReorderPlace<Int, Int>? = nil) {
        let time = CACurrentMediaTime(), start = RecordingClock.threadCPUSeconds()
        var lists = lists
        let didChangeOrder = lists.move(id, toGroup: group, before: next)
        if didChangeOrder { write(lists) }
        let call = MoveCall(
            item: id, group: group, before: next, didChangeOrder: didChangeOrder, time: time, workSeconds: RecordingClock.threadCPUSeconds() - start,
            source: source, destination: destination
        )
        movesSinceReset.append(call)
        moveHistory.append(call)
        didMove()
    }
}
