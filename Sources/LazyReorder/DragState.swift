import Observation
import QuartzCore
import os
import SwiftUI

extension Transaction {
    /// Which pass of `DragState.applyWaitingChanges` it is, so that its transaction is like no other. It changes nothing.
    @Entry fileprivate var waitingChangesPass: WaitingChangesPass?
}

enum WaitingChangesPass { case first, second }

/// What a row that is built now tells the container, and what the container tells it.
@Observable final class RowRecord<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: EnclosingRow {
    /// `nil`: nothing was said yet, the row asks the container.
    var isDimmed: Bool?
    // Read by the views of the app in the row, and written at most once a frame.
    private(set) var isNearestToPointer = false
    private(set) var isDropLineAfterItem: Bool?
    private(set) var readerIdentity = 0
    /// Whether a view of the app reads one of the two values, and where that is said.
    @ObservationIgnored private(set) var isRead = false
    @ObservationIgnored weak var reading: DragReading?
    /// A value was set and then taken back in this drag: an animation of the app may still fade it out.
    @ObservationIgnored private var hasTakenBack = false
    /// Whether it is among the rows that were told something in this drag.
    @ObservationIgnored fileprivate var isListedAsTold = false

    /// In list space, see `ListDirection`.
    @ObservationIgnored var row: RowFrame<ItemID, GroupID>?
    /// Its place as it was told in the window, not in list space, in a column of a split view. `row` is counted from it.
    /// `nil`: it was told in the container.
    @ObservationIgnored fileprivate var frameInWindow: RowFrame<ItemID, GroupID>?
    /// The group it is in, with its items, and where it was there when it was last looked for.
    @ObservationIgnored private(set) var groupID: GroupID?
    @ObservationIgnored private(set) var groupRecord: GroupRecord<ItemID>?
    /// What the view that built the row said of its group. `groupRecord` is another one once the row went to another
    /// group.
    @ObservationIgnored weak var groupRecordOfItsView: GroupRecord<ItemID>?
    @ObservationIgnored fileprivate var index: Int?
    /// The `RowContent` of the row.
    @ObservationIgnored var content: AnyObject?
    /// It came from another group: from then on its content is told, not evaluated.
    var hasChangedGroup: Bool { canDragInNewGroup != nil }
    /// Asks the app whether the item can be dragged, in the group it came to. `nil`: its `ForEach` says it.
    fileprivate(set) var canDragInNewGroup: (() -> Bool)?
    /// It was out of view: it may be in any group by now, or show what its item was.
    @ObservationIgnored fileprivate var needsGroupCheck = false
    /// It was out of view and was not told of its place since: `row` may be from before its list moved. One that comes
    /// back to the same place is not told of it, and keeps this: in doubt it is in the same list. So it can't be told
    /// by `needsGroupCheck`, which ends as soon as the row was looked at.
    @ObservationIgnored fileprivate(set) var isFrameOutdated = false
    /// How many updates there had been when it was made ready, if it is not in view yet.
    @ObservationIgnored fileprivate var groupUpdateCountWhenBuilt: Int?
    /// Its item was in no group that was looked through. It may be in one that is told of later.
    @ObservationIgnored fileprivate(set) var isItemMissing = false

    func moveToGroup(_ group: GroupID, _ groupRecord: GroupRecord<ItemID>) {
        self.groupRecord = groupRecord
        self.groupID = group
        if let row, row.group != group { self.row = RowFrame(id: row.id, group: group, frame: row.frame, list: row.list) }
    }

    /// Whether the app lets the item be dragged. Read once, at the press.
    @ObservationIgnored var canDrag = true
    @ObservationIgnored let handles = RowHandles()
    /// The look where the row stands, as it was last evaluated. `nil`: the default.
    @ObservationIgnored var look: ReorderLook?
    /// The size the row is drawn with, told with its frame: in its own points, which are not those of the container when
    /// the list is scaled.
    @ObservationIgnored var size = CGSize.zero

    func noteRead() {
        guard !isRead else { return }
        isRead = true
        reading?.noteRowRead()
    }

    /// What the views read from now on.
    fileprivate func tell(isNearestToPointer: Bool, isDropLineAfterItem: Bool?) {
        if self.isNearestToPointer != isNearestToPointer {
            if self.isNearestToPointer { hasTakenBack = true }
            self.isNearestToPointer = isNearestToPointer
        }
        if self.isDropLineAfterItem != isDropLineAfterItem {
            if self.isDropLineAfterItem != nil { hasTakenBack = true }
            self.isDropLineAfterItem = isDropLineAfterItem
        }
    }

    /// The drag is over: nothing is set. One that had lost a value before, also an edge for the other one, gets readers of
    /// a new identity.
    fileprivate func takeBack() {
        if hasTakenBack { readerIdentity += 1 }
        tell(isNearestToPointer: false, isDropLineAfterItem: nil)
        (hasTakenBack, isListedAsTold) = (false, false)
    }

    /// Whether a press here may take the item. The row must have told its place.
    /// - Parameter point: in list space.
    func canStartDrag(at point: CGPoint, listDirection: ListDirection = .downward) -> Bool {
        guard canDrag, let kept = row?.frame, kept.width > 0, kept.height > 0 else { return false }
        // The handles are told in the points of the row as it is drawn.
        let frame = listDirection.fromListSpace(kept), point = listDirection.fromListSpace(point)
        return handles.canStartDrag(at: CGPoint(
            x: (point.x - frame.minX) * size.width / frame.width, y: (point.y - frame.minY) * size.height / frame.height
        ))
    }
}

/// Where the picture that follows the pointer is held.
struct HeldPicture {
    /// The held item, for a picture the app draws. `nil`: the overlay shows what the row looked like.
    let item: Any?
    /// The part of the row that was seen.
    let size: CGSize
    /// The point it was taken at, from its top left corner.
    let grabPoint: CGPoint
    /// Which press took it.
    let pressNumber: Int
    /// What the row looked like, for a preview of the app's own. `nil`: none was taken.
    let rowImage: CGImage?
    /// The size of that picture, its edges on whole pixels, and its pixels in a point.
    let rowImageSize: CGSize
    let rowImageScale: CGFloat
}

/// What the app said of a place the pointer meant. A class, so that the watch of its question can tell when it is kept no
/// longer, see `DragState.ask`.
private final class DropAnswer<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    var place: AskedPlace<ItemID, GroupID>
    /// What `allowsMove` of the container was asked about. `nil`: it was not.
    let move: LazyReorderMove<ItemID, GroupID>?
    var isAllowed = false

    init(place: AskedPlace<ItemID, GroupID>, move: LazyReorderMove<ItemID, GroupID>?) {
        self.place = place
        self.move = move
    }
}

/// Rows, or spaces of empty groups, whose place another one of the same item or group has taken while they are still
/// there. So does a list that is replaced through its id: the view on its way out builds them once more, after the new one,
/// and goes. Empty nearly always. Weak: one that is never told to have gone is not kept alive.
struct DisplacedRecords<Key: Hashable, Record: AnyObject> {
    private struct Displaced { weak var record: Record? }
    private var records: [Key: [Displaced]] = [:]
    var isEmpty: Bool { records.isEmpty }

    /// `record` counts from now on, in place of `previous`.
    mutating func displace(_ previous: Record?, by record: Record, for key: Key) {
        let displaced = previous === record ? nil : previous
        guard displaced != nil || !records.isEmpty else { return }
        remove(record, for: key)
        guard let displaced else { return }
        remove(displaced, for: key)
        records[key, default: []].append(Displaced(record: displaced))
    }

    /// One that is gone, or that counts again, is none of them any more.
    mutating func remove(_ record: Record, for key: Key) {
        guard !records.isEmpty, let left = records[key]?.filter({ $0.record != nil && $0.record !== record }) else { return }
        records[key] = left.isEmpty ? nil : left
    }

    /// Of those that are still there, the one that was displaced last: it is taken out.
    mutating func takeLast(for key: Key) -> Record? {
        guard !records.isEmpty else { return nil }
        let last = records[key]?.last { $0.record != nil }?.record
        if let last { remove(last, for: key) } else { records[key] = nil }
        return last
    }
}

/// Read by the watch of each question to the app. Raised before the next one, it ends that watch.
@Observable private final class WatchStopper { var stoppedWatchCount = 0 }

/// One drag at a time in one container. It outlives every row, so a row that is taken down while it
/// is held takes nothing with it.
@Observable final class DragState<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    typealias Move = LazyReorderMove<ItemID, GroupID>
    typealias Place = DropPlace<ItemID, GroupID>
    typealias Target = DropTarget<ItemID, GroupID>
    typealias Record = RowRecord<ItemID, GroupID>
    typealias Items = GroupItems<ItemID>
    typealias Drag = LazyReorderDrag<ItemID, GroupID>

    // Seen by the layer above the lists only. A pointer move writes `line` and `highlight` when they change, and
    // `pointer`, which only what moves a preview of the app's own reads.
    private(set) var heldPicture: HeldPicture?
    private(set) var pointer = CGPoint.zero
    /// Where a preview of the app's own draws the point the row was taken at, from the top left corner of the area of the
    /// row: what the first row picture in it says. `nil`: it has none, so it is held by its size.
    private(set) var grabPointInPreview: CGPoint?
    /// That point as each row picture of the preview told it, in the order in which they told it first.
    @ObservationIgnored private var grabPointsOfRowPictures: [(pictureID: Namespace.ID, grabPoint: CGPoint)] = []
    /// In the list space of `listDirectionOfLine`: `drawnLine` is the line on screen.
    private(set) var line: CGRect?
    /// The way the list of `line` goes. Written only when a line is there and that is another way than before.
    private(set) var listDirectionOfLine = ListDirection.downward
    /// What the app's own line is told. Only kept where an app draws one.
    private(set) var dropLineState: LazyReorderDropLineState<GroupID>?
    /// Whether the app draws the line itself.
    @ObservationIgnored var appDrawsLine = false
    /// The background of the empty group under the pointer, as it is drawn: not in list space. There is never a line too.
    private(set) var highlight: CGRect?
    /// The look where the line or that background is: of its row, empty group or heading. `nil`: the default.
    private(set) var targetLook: ReorderLook?
    /// See `DropPlace.visibleYRange`, of the place of the line.
    private(set) var visibleYRangeOfLine: ClosedRange<CGFloat>?
    /// How often `applyWaitingChanges` was called, once for each of its passes: each is read by one view, and by nothing else.
    private(set) var firstPassCount = 0
    private(set) var secondPassCount = 0

    @ObservationIgnored private(set) var heldItemID: ItemID? {
        didSet { if (heldItemID == nil) != (oldValue == nil) { overlay?.otherButtonFilter.setActive(heldItemID != nil, in: overlay?.window) } }
    }
    @ObservationIgnored private(set) var heldGroupID: GroupID?
    /// A drop is being carried out, and the item still counts as held: a view of the app that is told of something now
    /// can't cancel it any more.
    @ObservationIgnored private var isCarryingOutDrop = false
    /// Where the button went down.
    @ObservationIgnored private var pressLocation = CGPoint.zero
    /// Where the held item was in its group when it was last looked for. `nil`: not looked for yet.
    @ObservationIgnored private var heldIndex: Int?
    /// Whether the row is dimmed and the line follows the pointer. Not yet in the turn that takes the picture.
    @ObservationIgnored private var isDropFeedbackShown = false
    /// The `allowsMove` of the container. `nil`: the app gives none.
    @ObservationIgnored private var allowsMove: ((Any, Move) -> Bool)?
    /// What the app said of the place under the pointer. Only that one is kept, see `isDropAllowed`.
    @ObservationIgnored private var dropAnswer: DropAnswer<ItemID, GroupID>?
    /// Whether what the app answered with has changed, and the place is still to be looked at again.
    @ObservationIgnored private var isDropAnswerOutdated = false
    @ObservationIgnored private let watchStopper = WatchStopper()
    #if DEBUG
    /// How many questions to the app are still watched: a test counts them.
    let openWatchCount = OSAllocatedUnfairLock(initialState: 0)
    #endif
    /// Every row of the held item that was built since the press: SwiftUI may keep one that is scrolled away.
    @ObservationIgnored private(set) var heldRowRecords: [Record] = []
    /// A press that holds nothing, or no longer: the rest of its drag is let go by.
    @ObservationIgnored private var isPressIgnored = false
    /// Counts the presses, so that the end of one never ends the next.
    @ObservationIgnored private(set) var pressNumber = 0
    /// Counts how often the held item was looked for because something had changed.
    @ObservationIgnored private var lookupNumber = 0

    @ObservationIgnored private(set) var rowRecords: [ItemID: Record] = [:]
    @ObservationIgnored private(set) var emptyGroups: [GroupID: EmptyGroupRecord<ItemID, GroupID>] = [:]
    @ObservationIgnored private(set) var displacedRows = DisplacedRecords<ItemID, Record>()
    @ObservationIgnored private(set) var displacedEmptyGroups = DisplacedRecords<GroupID, EmptyGroupRecord<ItemID, GroupID>>()
    /// Where the headings tell of themselves.
    @ObservationIgnored let headings = HeadingRegistry<GroupID>()
    /// The groups the held item has opened.
    @ObservationIgnored var groupsOpenedByDrag: [GroupID: OpenedGroup] = [:]
    /// What the last release has left to do, see `drop`.
    @ObservationIgnored private var pendingFinish: Once?
    /// Counts how often the line, a background or what there is to tell has changed.
    @ObservationIgnored private var placeChangeCount = 0
    /// The group whose heading is under the pointer, also one that takes nothing, as it was last looked for.
    @ObservationIgnored private var headingGroupUnderPointer: GroupID?
    /// The row the pointer means a place beside, and whether the line is after its item: `nil` where the item is refused
    /// there.
    @ObservationIgnored private weak var rowUnderPointer: Record?
    @ObservationIgnored private var isLineAfterItemUnderPointer: Bool?
    /// The row that the views in it were last told of, and all that were told in this drag.
    @ObservationIgnored private weak var toldRow: Record?
    @ObservationIgnored private var toldRows: [WeakRecord] = []
    /// Whether a group that the pointer is not in takes the held item at its end: asked once, and again when outdated.
    @ObservationIgnored private var endAnswers: [GroupID: EndAnswer] = [:]
    @ObservationIgnored private let endWatchStopper = WatchStopper()
    /// Whether answers were let go of whose watches are still to be ended.
    @ObservationIgnored private var hasDroppedEndAnswers = false
    /// The groups opened by the drag whose heading still takes the item, as it was last looked for.
    @ObservationIgnored private var openedGroupsTakingByHeading: Set<GroupID> = []
    /// How long the item has been on a heading, and what looks again when a pointer stands still there long enough.
    @ObservationIgnored var headingHold = HeadingHold<GroupID>()
    @ObservationIgnored var headingOpenTask: Task<Void, Never>?
    /// The pulse around the heading of a group that does not show the item, with its size and the margins of its list.
    @ObservationIgnored var headingPulse: (band: DragOverlayView.Pulse, record: HeadingRecord<GroupID>, group: GroupID, place: HeadingFrame, margins: EdgeScroller.Margins)?
    @ObservationIgnored private(set) var groupRecords: [GroupID: GroupRecord<ItemID>] = [:]
    /// The groups that were told of since the rows last followed their items.
    @ObservationIgnored private var changedGroups: Set<GroupID> = []
    /// Counts how often a group was told of.
    @ObservationIgnored private var groupUpdateCount = 0
    @ObservationIgnored private var isRowUpdateScheduled = false
    /// Whether a row in view may be one that came back, see `RowRecord.needsGroupCheck`.
    @ObservationIgnored private var hasRowsToCheck = false
    @ObservationIgnored private(set) var groupOrder = GroupOrder<GroupID>([])
    /// The way of the lists that say none of their own.
    @ObservationIgnored private(set) var defaultListDirection = ListDirection.downward
    /// The ways that other lists go. Empty nearly always: then all go the default way, and no place is passed over and no
    /// list looked for. Looked up anew at each press, and added to by each place that is told.
    @ObservationIgnored private(set) var otherListDirections: Set<ListDirection> = []
    /// See `listDirectionUnderPointer`. Only kept where lists go different ways.
    @ObservationIgnored private var foundListDirection = ListDirection.downward
    /// The way of the list under the pointer, as it was last looked for.
    var listDirectionUnderPointer: ListDirection { otherListDirections.isEmpty ? defaultListDirection : foundListDirection }
    /// The way of the list the held item was taken from, as it was at the press.
    @ObservationIgnored private var heldListDirection = ListDirection.downward
    /// As it is told, not in list space.
    @ObservationIgnored var containerBounds: CGRect?
    /// In the list space of the list under the pointer.
    var containerBoundsInListSpace: CGRect? { containerBounds.map { listDirectionUnderPointer.toListSpace($0) } }
    /// `pointer` and `pressLocation` are where they are on screen.
    var pointerInListSpace: CGPoint { listDirectionUnderPointer.toListSpace(pointer) }
    /// Where the container is drawn in the window, as it was last told.
    @ObservationIgnored private var containerPlace: DrawnPlace?
    /// The upper left corner of the window on the screen when the pointer was last right, its y downwards.
    @ObservationIgnored private var windowCorner = CGPoint.zero
    @ObservationIgnored weak var overlay: DragOverlayView? {
        didSet {
            overlay?.edgeScroller.didChangeSize = { [weak self] in self?.scheduleDropTargetUpdate(isResized: true) }
            overlay?.edgeScroller.headings = { [weak self] in self?.headingFrames(of: $0) ?? [] }
            // A heading may be held on while the list scrolls, and no group opens then.
            overlay?.edgeScroller.didStopScrolling = { [weak self] in self?.findPlace() }
            overlay?.windowResized = { [weak self] in
                guard let self, heldItemID != nil else { return }
                // SwiftUI lays out a turn later, and an event before that would already count from the new layout: the
                // drop would miss the line, and a movement would count the way twice. The window is asked, not its content
                // view: the app may resize it from inside a layout, and AppKit then complains about the view's.
                overlay?.window?.layoutIfNeeded()
                // It tells nothing when the container has the same place in the window.
                keepUnderMouse()
            }
        }
    }
    /// How long a list that has lost its place is searched, and with how many steps. Only a test hands in others.
    @ObservationIgnored var searchTime = LostPlaceSearch.timeLimit
    @ObservationIgnored var searchSteps = Int.max
    /// Of every row that has told its place since the container was shown, in all its lists. Only a list that has had rows
    /// of different heights is searched when it loses its place. So one with rows of one height is searched as well once
    /// another list of the container, or an earlier look of this one, had other heights.
    @ObservationIgnored private var rowHeights: [ListDirection: RowHeights] = [:]
    /// Whether a drop that moves an item shows the pulse.
    @ObservationIgnored var showsPulse = false
    /// The pulses that run now, each with its item's row, where that stood when it was last told, and the margins of its
    /// list. Empty nearly always.
    @ObservationIgnored private(set) var pulses: [ItemID: (band: DragOverlayView.Pulse, record: Record, row: RowFrame<ItemID, GroupID>, margins: EdgeScroller.Margins)] = [:]
    /// Whether the app lets the lists of the container scroll.
    @ObservationIgnored var isScrollEnabled = true { didSet { listChanged() } }
    /// Whether the update of a drop is still to be drawn.
    @ObservationIgnored private(set) var areAnimationsDisabled = false
    /// The item of the last drop, and the group and about the place in it that it was dropped at, until that is drawn.
    @ObservationIgnored private var lastDrop: (item: ItemID, group: GroupID, index: Int)?
    /// What the app is told of each drag. `nil`: it is told nothing.
    @ObservationIgnored var onDragChange: ((Drag) -> Void)?
    /// The group under the pointer, as it was last looked for.
    @ObservationIgnored private var targetedGroup = TargetedGroup<GroupID>()
    /// What was told last of the drag that goes on.
    @ObservationIgnored private var toldDrag: Drag?
    /// Tells what has changed, a frame after it was found.
    @ObservationIgnored private var dragChangeTask: Task<Void, Never>?

    #if DEBUG
    /// How often the drag was told, to the views of the app or to `onDragChange`: a test counts it.
    @ObservationIgnored private(set) var tellingCount = 0
    /// How often the wrapper of a row was evaluated: a test counts it.
    @ObservationIgnored var rowEvaluationCount = 0
    /// How often a row told its place: a test counts it.
    @ObservationIgnored var rowFrameUpdateCount = 0
    /// How many rows were looked at to find those that have to follow their items: a test counts them.
    @ObservationIgnored private(set) var rowsLookedAt = 0
    /// How many steps were made to bring back a list that had lost its place, and how often it was given up: a test
    /// counts them.
    @ObservationIgnored private(set) var searchStepCount = 0
    @ObservationIgnored private(set) var failedSearchCount = 0
    /// How often a list that was given up was brought back to a row it had shown.
    @ObservationIgnored private(set) var returnToShownRowCount = 0
    /// The rows SwiftUI showed as the last search began, in this very list: it does not lose its place the same way in two.
    @ObservationIgnored private(set) var rowsShownWhenPlaceWasLost: [ItemID: CGRect] = [:]
    /// How many groups had their items counted at the release of the last drop: a test counts them.
    @ObservationIgnored private(set) var countedGroupCount = 0
    /// Whether the app was told of a group that is shown but was not given.
    @ObservationIgnored private(set) var hasWarnedOfUnknownGroup = false
    /// The looks for such a group that are still to come, one at most for each.
    @ObservationIgnored private(set) var unknownGroupChecks: [GroupID: Task<Void, Never>] = [:]
    /// Whether the app was told of a row that came into a group with rows of another type.
    @ObservationIgnored private(set) var hasWarnedOfOtherRowType = false
    /// Whether the app was told of two `LazyReorderForEach` with one group.
    @ObservationIgnored private(set) var hasWarnedOfSharedGroup = false
    /// Whether the app was told of a closed group with no heading.
    @ObservationIgnored var hasWarnedOfMissingHeading = false
    /// Whether the app was told that its items stand side by side in a list that is to run downward.
    @ObservationIgnored private(set) var hasWarnedOfItemsSideBySide = false
    /// The look for such items that is still to come.
    @ObservationIgnored private(set) var itemsSideBySideCheck: Task<Void, Never>?
    @ObservationIgnored private weak var lastPlacedRecord: Record?
    #endif

    init() {
        headings.didChange = { [weak self] in self?.headingChanged($0) }
        headings.didTurn = { [weak self] in self?.listTurned(to: $0) }
        headings.reading.didReadMore = { [weak self] in self?.scheduleDragChange() }
    }

    // MARK: The ways of the lists

    /// The way the lists go that say none of their own. The container says it before a row tells its place. Safe to call
    /// while views are updated: only what no view observes is written. What is kept of a list that goes by it is turned
    /// as its views are evaluated, see `updateListDirection(_:of:)`.
    func updateListDirection(_ direction: ListDirection) {
        guard direction != defaultListDirection else { return }
        defaultListDirection = direction
        rowHeights = [:]
    }

    /// A row says which way its list goes. SwiftUI does not tell a place again that has not moved, so what is kept of one
    /// that goes another way now is turned here. Safe to call while views are updated.
    func updateListDirection(_ direction: ListDirection, of record: Record) {
        guard let row = record.row, row.list.listDirection != direction else { return }
        record.row = RowFrame(id: row.id, group: row.group, frame: direction.toListSpace(row.list.listDirection.fromListSpace(row.frame)), list: row.list.turned(to: direction))
        listTurned(to: direction)
    }

    /// The same for the space of an empty group.
    func updateListDirection(_ direction: ListDirection, of record: EmptyGroupRecord<ItemID, GroupID>) {
        guard let space = record.emptyGroup, space.list.listDirection != direction else { return }
        let frame = direction.toListSpace(space.list.listDirection.fromListSpace(space.frame))
        // What is known of the size of its list was counted the other way.
        record.emptyGroup = EmptyGroupFrame(group: space.group, frame: frame, list: space.list.turned(to: direction))
        listTurned(to: direction)
    }

    /// A list that was told of goes this way now: what is held was taken from lists as they were, and is let go.
    private func listTurned(to direction: ListDirection) {
        noteListDirection(direction)
        letGoAsAListTurned()
    }

    /// In a turn of its own: told while views are updated, and the app is told of a cancel.
    private func letGoAsAListTurned() {
        guard isDragActive else { return }
        let pressNumber = pressNumber
        Task { if pressNumber == self.pressNumber { cancel() } }
    }

    private func noteListDirection(_ direction: ListDirection) {
        if direction != defaultListDirection { otherListDirections.insert(direction) }
    }

    /// Which ways the lists go that are built now.
    private func updateOtherListDirections() {
        var found = Set(rowRecords.values.compactMap(\.row?.list.listDirection))
        found.formUnion(emptyGroups.values.compactMap(\.emptyGroup?.list.listDirection))
        found.formUnion(headings.headingFrames.map(\.list.listDirection))
        found.remove(defaultListDirection)
        otherListDirections = found
    }

    /// The places of the lists that go one way: those of others are in another list space, and can't be compared.
    private func rowFrames(of direction: ListDirection) -> [RowFrame<ItemID, GroupID>] {
        let all = rowRecords.values.compactMap(\.row)
        return otherListDirections.isEmpty ? all : all.filter { $0.list.listDirection == direction }
    }

    private func emptyGroupFrames(of direction: ListDirection) -> [EmptyGroupFrame<GroupID>] {
        let all = emptyGroups.values.compactMap(\.emptyGroup)
        return otherListDirections.isEmpty ? all : all.filter { $0.list.listDirection == direction }
    }

    func headingFrames(of direction: ListDirection) -> [HeadingFrame] {
        let all = headings.headingFrames
        return otherListDirections.isEmpty ? all : all.filter { $0.list.listDirection == direction }
    }

    /// The lists the pointer is over, the innermost first: the smallest of those that show it. Each is asked in its own
    /// list space. Only looked for where lists go different ways.
    private func listsUnderPointer() -> [ListArea] {
        var found: [(list: ListArea, size: CGFloat)] = []
        func add(_ list: ListArea) {
            guard let viewport = list.viewport, !found.contains(where: { $0.list.isSameList(as: list) }) else { return }
            found.append((list, viewport.width * viewport.height))
        }
        for list in listViewports() where list.viewport?.contains(list.listDirection.toListSpace(pointer)) == true { add(list) }
        // In a margin of a list, which its rows don't say.
        if let edges = overlay?.edgeScroller, let scrolledList = edges.scrolledList,
           edges.viewportWithMargins?.contains(scrolledList.listDirection.toListSpace(pointer)) == true {
            add(scrolledList.list)
        }
        guard found.isEmpty else { return found.sorted { $0.size < $1.size }.map(\.list) }
        // A list that does not scroll says not where it is seen: the one that has the nearest place.
        let places = rowRecords.values.compactMap(\.row).map { ($0.list, $0.frame) } + emptyGroups.values.compactMap(\.emptyGroup).map { ($0.list, $0.frame) }
            + headings.headingFrames.map { ($0.list, $0.frame) }
        var nearest: (list: ListArea, distance: CGFloat)?
        for (list, frame) in places where list.viewport == nil {
            let point = list.listDirection.toListSpace(pointer)
            let distance = hypot(max(frame.minX - point.x, point.x - frame.maxX, 0), max(frame.minY - point.y, point.y - frame.maxY, 0))
            if distance < nearest?.distance ?? .infinity { nearest = (list, distance) }
        }
        return nearest.map { [$0.list] } ?? []
    }

    private func updateListDirectionUnderPointer() {
        guard !otherListDirections.isEmpty else { return }
        foundListDirection = listsUnderPointer().first?.listDirection ?? defaultListDirection
    }

    /// The list under the pointer as the window knows it, where it goes the way of the one that was found there.
    var edgesUnderPointer: EdgeScroller? {
        overlay.flatMap { $0.edgeScroller.isListUnderPointer(going: listDirectionUnderPointer) ? $0.edgeScroller : nil }
    }

    // MARK: Rows and groups

    /// A group is shown for the first time, or its items have changed. Safe to call while views are updated.
    func updateItems(_ items: Items, for id: GroupID) { updateItems(GroupRecord(items), for: id) }

    func updateItems(_ groupRecord: GroupRecord<ItemID>, for id: GroupID) {
        // Two sections by their place that are swapped: what it told of the other group is not so any more.
        if let last = groupRecord.groupID?.base as? GroupID, last != id, groupRecords[last] === groupRecord { groupRecords[last] = nil }
        groupRecord.groupID = id
        groupRecords[id] = groupRecord
        groupUpdateCount += 1
        if !rowRecords.isEmpty { scheduleRowUpdate(for: id) }
        if heldItemID != nil, heldGroupID == id { Task { letGoIfDeleted() } }
        outdateDropAnswer()
        // A view may read about this group, which was not known until now, or what takes the item for it has changed.
        if heldItemID != nil, headings.reading.isRead { scheduleDragChange() }
        #if DEBUG
        warnLaterIfUnknownGroup(id)
        #endif
    }

    #if DEBUG
    /// Looked at later: the container may be told of a new group after its rows are, and a view on its way out tells of
    /// its group after the container was given others.
    private func warnLaterIfUnknownGroup(_ id: GroupID) {
        guard !hasWarnedOfUnknownGroup, !groupOrder.contains(id), unknownGroupChecks[id] == nil else { return }
        unknownGroupChecks[id] = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.groupWarningDelay)) != nil else { return }
            self?.warnIfUnknownGroup(id)
        }
    }

    /// Only of a group that is on screen by then. One that comes into view later is looked at again.
    private func warnIfUnknownGroup(_ id: GroupID) {
        unknownGroupChecks[id] = nil
        let isOnScreen = rowRecords.values.contains { $0.row?.group == id } || emptyGroups[id] != nil
            || headings.records.values.contains { $0.groupID == id }
        guard isOnScreen, !groupOrder.contains(id), !hasWarnedOfUnknownGroup else { return }
        hasWarnedOfUnknownGroup = true
        print("LazyReorder: the group \(id) is in the list, but not among the ids given to lazyReorderContainer(for:in:), so its rows can't be dragged and it takes none.")
    }
    #endif

    /// Which groups the list has, in their order. Safe to call while views are updated.
    ///
    /// The app says it: SwiftUI builds only the groups on screen, and tells nobody of one that is deleted.
    func updateGroupOrder(_ ids: [GroupID]) {
        guard ids != groupOrder.ids else { return }
        groupOrder = GroupOrder(ids)
        #if DEBUG
        // One that is given now has the whole time again, should it be left out later.
        for id in ids { unknownGroupChecks.removeValue(forKey: id)?.cancel() }
        #endif
        // What the app deleted is not kept alive here. One that comes back is told of by its rows, or by its empty
        // space: when they appear, or now if they never went.
        groupRecords = groupRecords.filter { groupOrder.contains($0.key) }
        for record in rowRecords.values { if let group = record.groupID { registerAgain(group, record.groupRecord) } }
        for (group, record) in emptyGroups { registerAgain(group, record.groupRecord) }
        for (group, headed) in headings.statusByGroup { registerAgain(group, headed.groupRecord as? GroupRecord<ItemID>) }
        headings.keepGroups(where: groupOrder.contains)
        // A group whose heading is still told of stays open until the drag is over, and is closed then, also when it has
        // come back by then. Nothing observed is written here: this is a view update.
        groupsOpenedByDrag = groupsOpenedByDrag.filter { headings.statusByGroup[$0.key] != nil }
        if heldItemID != nil {
            dropAnswer = nil
            outdateEndAnswers()
            Task {
                letGoIfDeleted()
                findPlace()
            }
        }
    }

    /// The rule of the app for every place. Safe to call while views are updated: it is not asked from here.
    ///
    /// Each update of the container gives another closure, and what it holds may have changed.
    func updateAllowsMove(_ allowsMove: ((Any, Move) -> Bool)?) {
        self.allowsMove = allowsMove
        outdateDropAnswer()
    }

    /// What the app answered with may have changed: the place under the pointer is looked at again, in the next turn. With
    /// no `allowsMove` and nothing that was asked, there is nothing to do. Safe to call while views are updated.
    private func outdateDropAnswer() {
        outdateEndAnswers()
        guard isDragActive, dropAnswer != nil || allowsMove != nil else { return }
        dropAnswer = nil
        isDropAnswerOutdated = true
        scheduleDropTargetUpdate()
    }

    /// A group that came back with nothing evaluated: known from now on, also when what told of it is gone again.
    /// Not when its view tells of another group by now: sections by their place that were swapped.
    private func registerAgain(_ group: GroupID, _ groupRecord: GroupRecord<ItemID>?) {
        if groupRecords[group] == nil, groupOrder.contains(group), groupRecord?.groupID == AnyHashable(group) { groupRecords[group] = groupRecord }
    }

    #if DEBUG
    private func warnOfOtherRowType(_ id: ItemID) {
        guard !hasWarnedOfOtherRowType else { return }
        hasWarnedOfOtherRowType = true
        print("LazyReorder: the row of \(id) shows what it was in its old group, because the rows of its new group are views of another type. Use one type of view in all groups of a list.")
    }
    #endif

    #if DEBUG
    /// How long what is wrong with a group has to stay so before the app is told: while it changes from one list to another
    /// with an animation, the views of both are there for a moment.
    static var groupWarningDelay: Duration { .seconds(1) }

    /// Two `LazyReorderForEach` with one group: only what the last one tells is known, so the rows of the other can't be
    /// dragged, nothing can be dropped beside them, and what is dropped on its empty space goes to the last one. Looked
    /// at when that is tried.
    /// - Parameter isShared: whether there are two now. Asked once more after a while.
    private func warnIfShared(_ isShared: @escaping (DragState) -> Bool) {
        guard !hasWarnedOfSharedGroup, isShared(self) else { return }
        Task { [weak self] in
            try? await Task.sleep(for: Self.groupWarningDelay)
            guard let self, !hasWarnedOfSharedGroup, isShared(self) else { return }
            hasWarnedOfSharedGroup = true
            print("LazyReorder: two LazyReorderForEach in one container have the same group, or both have none, so only the rows of one of them can be dragged. Give each a group of its own, and all of them to lazyReorderContainer(for:in:).")
        }
    }

    /// - Parameter id: of a row that was pressed or dropped beside.
    private func warnIfShared(row id: ItemID) {
        guard let record = rowRecords[id] else { return }
        warnIfShared { state in
            guard state.rowRecords[id] === record, let group = record.groupID, let own = record.groupRecord, let known = state.groupRecords[group], own !== known else { return false }
            return own.items?.index(of: id, near: own.lastFoundIndex) != nil && known.items?.index(of: id, near: known.lastFoundIndex) == nil
        }
    }

    /// - Parameter group: one whose empty space was dropped on.
    private func warnIfShared(emptyGroup group: GroupID) {
        guard let emptyGroup = emptyGroups[group] else { return }
        warnIfShared { state in
            guard state.emptyGroups[group] === emptyGroup, let own = emptyGroup.groupRecord, let known = state.groupRecords[group], own !== known else { return false }
            return own.items?.count == 0 && (known.items?.count ?? 0) > 0
        }
    }
    #endif

    func items(of id: GroupID) -> Items? { groupRecords[id]?.items }

    /// The rows follow their items as soon as SwiftUI is done with its update: with the first thing it tells of
    /// a row, or in the next turn when it tells nothing.
    private func scheduleRowUpdate(for group: GroupID) {
        changedGroups.insert(group)
        guard !isRowUpdateScheduled else { return }
        isRowUpdateScheduled = true
        Task {
            isRowUpdateScheduled = false
            updateRowsThatChangedGroup()
        }
    }

    /// Finds the rows whose items are in another group now, and gives them, and those that came before, their content.
    ///
    /// Only after data has changed, or for a row that comes back into view, never on a pointer move. It looks at
    /// rows on screen, each beside where it was, and through a group only for an item that is gone from its own.
    func updateRowsThatChangedGroup() {
        // Every row that is built calls this after each update of its group. SwiftUI may have kept many out of view.
        guard !changedGroups.isEmpty || hasRowsToCheck else { return }
        let changed = changedGroups
        self.changedGroups = []
        hasRowsToCheck = false
        #if DEBUG
        rowsLookedAt += rowRecords.count
        #endif
        let rows = rowRecords.filter { _, record in
            guard let group = record.groupID else {
                if record.needsGroupCheck { hasRowsToCheck = true }
                return false
            }
            return record.needsGroupCheck || !changed.isEmpty && (record.isItemMissing || changed.contains(group) || groupRecords[group] == nil)
        }
        guard !rows.isEmpty else { return }
        var hasLeft = false
        for (id, record) in rows.sorted(by: { ($0.value.row?.frame.minY ?? 0) < ($1.value.row?.frame.minY ?? 0) }) {
            guard let group = record.groupID else { continue }
            // One that is lost was looked for in all groups: from then on only in those that are told of.
            let isLost = record.isItemMissing && !record.needsGroupCheck
            var hasMoved = false
            // The item of a drop is looked for where it went first: its old group would be looked through to its end.
            let dropped = lastDrop.flatMap { drop -> (GroupID, Int)? in
                guard drop.item == id, drop.group != group, let there = groupRecords[drop.group] else { return nil }
                return there.items?.index(of: id, near: drop.index, reach: 4).map { (drop.group, $0) }
            }
            if dropped == nil, !isLost || changed.contains(group), let groupRecord = groupRecords[group], let count = groupRecord.items?.count,
               // Beside the row above it. Else its group may start or end in view.
               let index = groupRecord.items?.index(of: id, near: record.index ?? groupRecord.lastFoundIndex + 1, groupRecord.lastFoundIndex, or: record.index == nil ? [0, count - 1] : []) {
                record.index = index
                groupRecord.lastFoundIndex = index
                // The same group in another view of the list, and the row was kept: that view does not evaluate it.
                if record.groupRecord !== groupRecord {
                    record.moveToGroup(group, groupRecord)
                    hasMoved = true
                }
            } else if let (next, index) = dropped ?? findItem(id, in: changed.subtracting([group]))
                // A group out of view may still list an item that has left it, so the others come last.
                ?? (isLost ? nil : findItem(id, in: Set(groupRecords.keys).subtracting(changed).subtracting([group]))), let items = groupRecords[next] {
                if isInOtherList(next, than: record) {
                    // The stack there builds a row of its own, and this one is soon gone, as it is.
                    record.needsGroupCheck = false
                    record.isItemMissing = true
                    continue
                }
                // Into a group that is closed: this row is soon gone too.
                if !isShowingRows(next) {
                    record.needsGroupCheck = false
                    record.isItemMissing = true
                    continue
                }
                record.index = index
                record.moveToGroup(next, items)
                (hasMoved, hasLeft) = (true, true)
            } else {
                // Its new group may be told of later in this update. Or it is deleted, and its row soon gone.
                record.needsGroupCheck = false
                record.isItemMissing = true
                continue
            }
            record.needsGroupCheck = false
            record.isItemMissing = false
            guard hasMoved || record.hasChangedGroup, let index = record.index else { continue }
            let now = record.groupRecord?.items
            record.canDragInNewGroup = { now?.canDrag(index) ?? true }
            guard let content = record.content, let show = record.groupRecord?.showContent else { continue }
            let isShown = show(content, id, index)
            #if DEBUG
            if !isShown { warnOfOtherRowType(id) }
            #else
            _ = isShown
            #endif
        }
        if hasLeft { findPlace() }
        for id in pulses.keys { movePulse(of: id) }
    }

    /// Whether a group is seen in another part of the container than a row: SwiftUI takes no row from list to list.
    ///
    /// What a row that came back knows of its place may be from before its list moved: then it is not asked about, and
    /// does not count among the rows of the group. In doubt it is the same list: that
    /// costs one row made once more, and the other way round a row would stay as it was in its old group.
    private func isInOtherList(_ group: GroupID, than row: Record) -> Bool {
        // A list that goes another way is another one, also where nothing of the group is built now.
        if let here = row.row?.list.listDirection, let there = groupRecords[group]?.listDirection, here != there { return true }
        guard !row.isFrameOutdated, let here = row.row?.viewport else { return false }
        var there = rowRecords.values.filter { $0 !== row && !$0.isFrameOutdated && $0.row?.group == group }.compactMap(\.row?.viewport)
        if let record = emptyGroups[group], !record.isFrameOutdated, let viewport = record.emptyGroup?.viewport { there.append(viewport) }
        return !there.isEmpty && !there.contains { $0.insetBy(dx: 1, dy: 1).intersects(here) }
    }

    private func findItem(_ id: ItemID, in groups: Set<GroupID>) -> (GroupID, Int)? {
        for group in groups { if let index = items(of: group)?.index(of: id, near: heldIndex ?? 0, self.groupRecords[group]?.lastFoundIndex ?? 0) { return (group, index) } }
        return nil
    }

    /// Whether the held item is still in the group it was taken from, that group in the list, and the item not locked since.
    private func isHeldThere() -> Bool {
        guard let heldItemID, let heldGroupID, groupOrder.contains(heldGroupID), let group = items(of: heldGroupID) else { return false }
        // In a group of 10,000 it takes a moment without a guess.
        let guesses = heldIndex == nil ? heldRowRecords.last { $0.row != nil && !$0.isFrameOutdated }?.row.map { self.likelyIndexes(of: $0, isInFirstList: true) } : nil
        guard let index = group.index(of: heldItemID, near: heldIndex ?? guesses?.first ?? 0, or: guesses ?? []) else { return false }
        heldIndex = index
        return group.canDrag(index)
    }

    /// - Parameter isInFirstList: whether the row is in the list the item was taken from. If not, it is in the one under
    ///   the pointer.
    private func likelyIndexes(of row: RowFrame<ItemID, GroupID>, isInFirstList: Bool) -> [Int] {
        guard let count = items(of: row.group)?.count else { return [] }
        // Rows and empty groups in one shape, for only the group, the frame and the viewport of each are read.
        let rows = rowRecords.values.compactMap(\.row).map { EmptyGroupFrame(group: $0.group, frame: $0.frame, list: $0.list) }
        return PlaceGuess.likelyIndexes(
            of: row, among: rows + emptyGroups.values.compactMap(\.emptyGroup), count: count, groups: { groupOrder.ids.map { ($0, shownCount(of: $0)) } },
            at: overlay?.edgeScroller.depth(of: row.frame.midY, isInFirstList: isInFirstList)
        )
    }

    /// The app says whether an item can be dragged. Safe to call while views are updated.
    func updateCanDrag(_ canDrag: Bool, for id: ItemID, _ record: Record) {
        record.canDrag = canDrag
        if !canDrag, heldItemID == id { Task { letGoIfDeleted() } }
    }

    /// Also if it was locked. Looks through the held item's group if it is gone, so only when that has changed, never on
    /// a pointer move.
    ///
    /// Called when the held item's row is taken down, too. From then on no row asks for its lock, so this
    /// listens to what the app looked at to say it.
    func letGoIfDeleted() {
        // Not one that is let go: what is left of that is done as it was let go.
        guard isDragActive else { return }
        lookupNumber += 1
        let look = lookupNumber
        let isThere = withObservationTracking { isHeldThere() } onChange: { [weak self] in
            // Told before the change: a turn later it is made.
            Task { @MainActor [weak self] in
                // Only the last look counts, so that they never add up.
                guard let self, look == self.lookupNumber else { return }
                self.letGoIfDeleted()
            }
        }
        if !isThere { cancel() }
    }

    /// Whether a row that says nothing of its own yet has to be dimmed. It is known from then on, so
    /// that it is not left dimmed when it is never shown.
    func isHeld(_ id: ItemID, _ record: Record) -> Bool {
        guard heldItemID == id else { return false }
        // The one that came last is the last of them: it says where the item was last seen.
        if heldRowRecords.last !== record { heldRowRecords.removeAll { $0 === record }; heldRowRecords.append(record) }
        return true
    }

    /// Counts a place that was told in the window from the container, as that is drawn now. Until the container has told
    /// where it is, the place stays as it was told.
    private func convertToContainer(_ record: Record) {
        defer { correctViewport(of: record) }
        guard let frameInWindow = record.frameInWindow, let row = record.row, let containerPlace else { return }
        record.row = row.list.listDirection.toListSpace(RowFrame(id: row.id, group: row.group, frame: containerPlace.convertFromWindow(frameInWindow.frame), viewport: frameInWindow.viewport.map(containerPlace.convertFromWindow)))
    }

    private func convertToContainer(_ record: EmptyGroupRecord<ItemID, GroupID>) {
        defer { correctViewport(of: record) }
        guard let frameInWindow = record.frameInWindow, let emptyGroup = record.emptyGroup, let containerPlace else { return }
        var new = emptyGroup.list.listDirection.toListSpace(EmptyGroupFrame(group: emptyGroup.group, frame: containerPlace.convertFromWindow(frameInWindow.frame), viewport: frameInWindow.viewport.map(containerPlace.convertFromWindow)))
        (new.listContentSize, new.previousHeights) = (emptyGroup.listContentSize, emptyGroup.previousHeights)
        record.emptyGroup = new
    }

    private func convertToContainer(_ record: HeadingRecord<GroupID>) {
        defer { correctViewport(of: record) }
        guard let frameInWindow = record.frameInWindow, let heading = record.heading, let containerPlace else { return }
        record.heading = heading.list.listDirection.toListSpace(HeadingFrame(frame: containerPlace.convertFromWindow(frameInWindow.frame), viewport: frameInWindow.viewport.map(containerPlace.convertFromWindow)))
    }

    /// SwiftUI tells the rows of a list that runs from right to left where it is seen, and for a short list not where
    /// that is: see ``EdgeScroller/viewport(told:)``.
    private func correctViewport(of record: Record) {
        guard let row = record.row, row.list.listDirection == .leftward, let viewport = row.viewport else { return }
        record.row = RowFrame(id: row.id, group: row.group, frame: row.frame, list: corrected(viewport))
    }

    private func correctViewport(of record: EmptyGroupRecord<ItemID, GroupID>) {
        guard let space = record.emptyGroup, space.list.listDirection == .leftward, let viewport = space.viewport else { return }
        record.emptyGroup = EmptyGroupFrame(group: space.group, frame: space.frame, list: corrected(viewport), listContentSize: space.listContentSize, previousHeights: space.previousHeights)
    }

    private func correctViewport(of record: HeadingRecord<GroupID>) {
        guard let heading = record.heading, heading.list.listDirection == .leftward, let viewport = heading.viewport else { return }
        record.heading = HeadingFrame(frame: heading.frame, list: corrected(viewport))
    }

    /// - Parameter viewport: of a list from right to left, in its list space.
    private func corrected(_ viewport: CGRect) -> ListArea {
        let direction = ListDirection.leftward
        let right = overlay.map { direction.toListSpace($0.edgeScroller.viewport(told: direction.fromListSpace(viewport))) }
        return ListArea(viewport: right ?? viewport, listDirection: direction)
    }

    /// A heading came, went or moved: it may lie over another part of its list now.
    private func headingChanged(_ record: HeadingRecord<GroupID>) {
        convertToContainer(record)
        if let direction = record.heading?.list.listDirection { noteListDirection(direction) }
        if let group = record.groupID {
            registerAgain(group, headings.statusByGroup[group]?.groupRecord as? GroupRecord<ItemID>)
            #if DEBUG
            // A heading alone is no mistake: only of a group that a `LazyReorderForEach` told of.
            if groupRecords[group] != nil { warnLaterIfUnknownGroup(group) }
            #endif
        }
        for id in pulses.keys { movePulse(of: id) }
        moveHeadingPulse()
        listChanged()
    }

    func appeared(_ id: ItemID, _ record: Record) {
        displacedRows.displace(rowRecords[id], by: record, for: id)
        rowRecords[id] = record
        // The container may have moved while the row was out of view, and SwiftUI may tell it nothing now.
        convertToContainer(record)
        if let direction = record.row?.list.listDirection { noteListDirection(direction) }
        if let readyAt = record.groupUpdateCountWhenBuilt, readyAt != groupUpdateCount { record.needsGroupCheck = true }
        record.groupUpdateCountWhenBuilt = nil
        if record.needsGroupCheck { hasRowsToCheck = true }
        if let group = record.groupID {
            registerAgain(group, record.groupRecord)
            #if DEBUG
            warnLaterIfUnknownGroup(group)
            #endif
        }
        updateRowsThatChangedGroup()
        // It may have been told where it is before it appeared, and only counts from now on.
        defer { if record.row != nil { listChanged() } }
        guard isHeld(id, record) else { return }
        if record.isDimmed != true { record.isDimmed = true }
    }

    /// - Parameters:
    ///   - told: as it is drawn, not in list space.
    ///   - isInWindow: whether the row is told in the window, and not in the container.
    ///   - listDirection: the way its list goes. `nil`: the default one.
    func placed(_ told: RowFrame<ItemID, GroupID>, _ record: Record, isInWindow: Bool = false, listDirection: ListDirection? = nil) {
        #if DEBUG
        rowFrameUpdateCount += 1
        #endif
        let direction = listDirection ?? defaultListDirection
        noteListDirection(direction)
        // The held item's list was turned: also where the app builds other views for that, which know of no way before.
        if direction != heldListDirection, heldItemID != nil, told.group == heldGroupID { letGoAsAListTurned() }
        let row = direction.toListSpace(told)
        record.row = row
        record.frameInWindow = isInWindow ? told : nil
        convertToContainer(record)
        record.isFrameOutdated = false
        #if DEBUG
        warnIfItemsStandSideBySide(record)
        #endif
        rowHeights[direction, default: RowHeights()].add(row.frame.height)
        // In list space the width of a row is its height in a horizontal list.
        if direction != .downward, let width = record.row?.frame.width { record.groupRecord?.seenRowHeight.see(width) }
        // Made ready before it is in view: what is told of the groups until it appears it misses.
        if record.groupUpdateCountWhenBuilt == nil, rowRecords[row.id] !== record { record.groupUpdateCountWhenBuilt = groupUpdateCount }
        if !changedGroups.isEmpty { updateRowsThatChangedGroup() }
        if !pulses.isEmpty { movePulse(of: row.id) }
        listChanged()
    }

    #if DEBUG
    /// Two rows of one list side by side while that list is to run downward: its axis was left out. One item looks the
    /// same both ways. Only looks at the row that was told before this one, and once more a while later: as a list changes
    /// from across to downward, its cards are told where they still stand, side by side.
    private func warnIfItemsStandSideBySide(_ record: Record) {
        defer { lastPlacedRecord = record }
        guard !hasWarnedOfItemsSideBySide, itemsSideBySideCheck == nil, let last = lastPlacedRecord, standSideBySide(last, record) else { return }
        itemsSideBySideCheck = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.groupWarningDelay)) != nil else { return }
            self?.warnIfItemsStillStandSideBySide()
        }
    }

    /// Of all the rows that are there by now: the two that were seen side by side may be gone.
    private func warnIfItemsStillStandSideBySide() {
        itemsSideBySideCheck = nil
        let records = Array(rowRecords.values)
        guard records.contains(where: { one in records.contains { standSideBySide(one, $0) } }) else { return }
        hasWarnedOfItemsSideBySide = true
        print("LazyReorder: the items of a list stand side by side, as in a LazyHStack. Give lazyReorderContainer listAxis: .horizontal, or put lazyReorderListAxis(.horizontal) on the scroll view of this list, or an item lands in another place than the line shows.")
    }

    /// Side by side is level at the top, in the middle or at the bottom, as a `LazyHStack` can set them.
    private func standSideBySide(_ one: Record, _ other: Record) -> Bool {
        guard one !== other, !one.isFrameOutdated, !other.isFrameOutdated, let oneRow = one.row, let otherRow = other.row,
              otherRow.list.listDirection == .downward, oneRow.group == otherRow.group, oneRow.list.isSameList(as: otherRow.list)
        else { return false }
        let first = oneRow.frame, second = otherRow.frame
        return (abs(first.minY - second.minY) < 0.5 || abs(first.midY - second.midY) < 0.5 || abs(first.maxY - second.maxY) < 0.5)
            && (first.maxX <= second.minX + 0.5 || second.maxX <= first.minX + 0.5)
    }
    #endif

    func disappeared(_ id: ItemID, _ record: Record) {
        // It misses what happens until it comes back, also when its list moves in the window.
        record.needsGroupCheck = true
        record.isFrameOutdated = true
        // An item that went to another group may have its new row before the old one is gone.
        if rowRecords[id] === record {
            rowRecords[id] = nil
            // One that it had displaced is still there: it counts again, as one that comes back.
            if let displaced = displacedRows.takeLast(for: id) {
                // Before it is looked where its item is.
                restoreGroupRecord(displaced.groupRecordOfItsView, insteadOf: record.groupRecordOfItsView)
                displaced.needsGroupCheck = true
                appeared(id, displaced)
            }
        } else {
            displacedRows.remove(record, for: id)
            restoreGroupRecord(rowRecords[id]?.groupRecordOfItsView, insteadOf: record.groupRecordOfItsView)
        }
        if !pulses.isEmpty { movePulse(of: id) }
        // The record keeps its frame: a row that comes back to the same place is not told of it again.
        // Scrolled away an item is still held. Deleted it is not.
        if heldItemID == id { letGoIfDeleted() }
        listChanged()
    }

    /// A view that is on its way out may have told of a group last, with what its parent had handed to it, such as a
    /// lock. As one of its rows or spaces goes while one of another view of the group stays, what that one said counts.
    private func restoreGroupRecord(_ staying: GroupRecord<ItemID>?, insteadOf leaving: GroupRecord<ItemID>?) {
        guard let staying, let leaving, staying !== leaving, staying.groupID == leaving.groupID,
              let group = leaving.groupID?.base as? GroupID, groupRecords[group] === leaving
        else { return }
        updateItems(staying, for: group)
    }

    /// Rows came, went or moved, also under a pointer that stands still.
    private func listChanged() {
        if defaultListDirection != .downward || !otherListDirections.isEmpty { for (group, record) in emptyGroups { sizeClearSpace(of: group, record) } }
        guard heldItemID != nil, isDropFeedbackShown else { return }
        updateDropTarget()
        // Not the pointer but the list may have moved, or be gone, and another one may be there. Rows are told of it
        // before the views are where they belong.
        scheduleDropTargetUpdate()
    }

    private func updateDropTarget() {
        findPlace()
        overlay?.edgeScroller.isScrollingDisabled = !isScrollEnabled
        overlay?.edgeScroller.listChanged()
    }

    func appeared(_ group: GroupID, _ record: EmptyGroupRecord<ItemID, GroupID>) {
        displacedEmptyGroups.displace(emptyGroups[group], by: record, for: group)
        emptyGroups[group] = record
        convertToContainer(record)
        if let direction = record.emptyGroup?.list.listDirection { noteListDirection(direction) }
        registerAgain(group, record.groupRecord)
        #if DEBUG
        warnLaterIfUnknownGroup(group)
        #endif
        if !changedGroups.isEmpty { updateRowsThatChangedGroup() }
        if record.emptyGroup != nil { listChanged() }
    }

    func placed(_ told: EmptyGroupFrame<GroupID>, _ record: EmptyGroupRecord<ItemID, GroupID>, isInWindow: Bool = false, listDirection: ListDirection? = nil) {
        let direction = listDirection ?? defaultListDirection
        noteListDirection(direction)
        if direction != heldListDirection, heldItemID != nil, told.group == heldGroupID { letGoAsAListTurned() }
        let emptyGroup = direction.toListSpace(told)
        record.emptyGroup = heldItemID == nil ? emptyGroup : emptyGroup.following(record.emptyGroup)
        record.frameInWindow = isInWindow ? told : nil
        convertToContainer(record)
        record.isFrameOutdated = false
        listChanged()
    }

    /// The clear space of an empty group in a horizontal list is as high as the first row after the group in its list:
    /// what that list would take its height from without the space.
    private func sizeClearSpace(of group: GroupID, _ record: EmptyGroupRecord<ItemID, GroupID>) {
        guard let space = record.emptyGroup, space.list.listDirection != .downward, let index = groupOrder.ids.firstIndex(of: group),
              let next = groupOrder.ids[(index + 1)...].first(where: { (items(of: $0)?.count ?? 0) > 0 }),
              let first = items(of: next)?.id(0), let row = rowRecords[first]?.row, row.list.isSameList(as: space.list)
        else { return }
        record.groupRecord?.seenRowHeight.see(row.frame.width)
    }

    func disappeared(_ group: GroupID, _ record: EmptyGroupRecord<ItemID, GroupID>) {
        record.isFrameOutdated = true
        // As for a row.
        if emptyGroups[group] === record {
            emptyGroups[group] = nil
            if let displaced = displacedEmptyGroups.takeLast(for: group) {
                restoreGroupRecord(displaced.groupRecord, insteadOf: record.groupRecord)
                appeared(group, displaced)
            }
        } else {
            displacedEmptyGroups.remove(record, for: group)
            restoreGroupRecord(emptyGroups[group]?.groupRecord, insteadOf: record.groupRecord)
        }
        if !changedGroups.isEmpty { updateRowsThatChangedGroup() }
        listChanged()
    }

    /// Whether the list is looked at again soon: many rows may move in one update, and a list may grow more than once.
    @ObservationIgnored private var isDropTargetUpdateScheduled = false
    /// Whether the list under the pointer was told to hold more or less than before.
    @ObservationIgnored private var isListResized = false

    /// The list under the pointer may be another one, or it holds more or less than before: SwiftUI tells an empty group
    /// where it is before the list knows its new size. Told while views are laid out, so later, and once for all of it.
    private func scheduleDropTargetUpdate(isResized: Bool = false) {
        guard heldItemID != nil else { return }
        if isResized { self.isListResized = true }
        guard !isDropTargetUpdateScheduled else { return }
        isDropTargetUpdateScheduled = true
        Task {
            let isLost = overlay?.edgeScroller.isPointerOutsideList == true, isResized = self.isListResized
            let isOutdated = isDropAnswerOutdated
            (isDropTargetUpdateScheduled, self.isListResized, isDropAnswerOutdated) = (false, false, false)
            // The list has its new size now, so only the last height of an empty group counts.
            let followed = emptyGroups.values.filter { $0.emptyGroup?.previousHeights != nil }
            for record in followed { record.emptyGroup?.previousHeights = nil }
            // The same list as before, as nearly always: nothing is asked of the window.
            guard heldItemID != nil, isDropFeedbackShown, isLost || isResized || isOutdated || !followed.isEmpty else { return }
            if isLost { findList() }
            updateDropTarget()
        }
    }

    // MARK: The drag

    /// - Parameters:
    ///   - start: where the button went down.
    ///   - takesPicture: whether a picture of the row is taken.
    ///   - appDrawsPreview: whether the app draws what follows the pointer. It is told the item then, and a picture that
    ///     was taken is given to it and not shown by itself. Left out: when no picture is taken.
    func drag(from start: CGPoint, to point: CGPoint, takesPicture: Bool, appDrawsPreview: Bool? = nil) {
        // What is left of a drag that was cancelled changes nothing, also while that is still to be carried out.
        guard !isPressIgnored else { return }
        finishNowIfPending()
        let isFirst = heldItemID == nil
        if isFirst { startDrag(at: start, takesPicture: takesPicture, appDrawsPreview: appDrawsPreview ?? !takesPicture) }
        guard heldItemID != nil else { return }
        windowCorner = currentWindowCorner ?? windowCorner
        movePointer(to: point)
        // Three movements for three pieces of work, so that no turn has more than one of them.
        if isFirst { scheduleDropFeedback() } else if !isDropFeedbackShown { showDropFeedback() } else if heldIndex == nil {
            // Once for each drag: in a group of 10,000 it takes a moment. The drop then finds its neighbors at once.
            _ = isHeldThere()
        }
        followPointer()
    }

    private func movePointer(to point: CGPoint) {
        if pointer != point { pointer = point }
        if let heldPicture, heldPicture.item == nil {
            overlay?.movePicture(to: CGPoint(x: point.x - heldPicture.grabPoint.x, y: point.y - heldPicture.grabPoint.y))
        }
    }

    /// The top left corner of the area of the row in a preview of the app's own, so that the point the row was taken at is
    /// under the pointer. On whole pixels, where a picture is sharp.
    func previewOrigin(of held: HeldPicture) -> CGPoint {
        let grabPoint = grabPointInPreview ?? held.grabPoint
        let origin = CGPoint(x: pointer.x - grabPoint.x, y: pointer.y - grabPoint.y)
        return overlay?.alignedToPixels(CGRect(origin: origin, size: held.size)).origin ?? origin
    }

    /// A row picture in the preview is drawn with the point the row was taken at here.
    func rowPicture(_ pictureID: Namespace.ID, drawsGrabPointAt grabPoint: CGPoint) {
        guard heldPicture != nil else { return }
        if let index = grabPointsOfRowPictures.firstIndex(where: { $0.pictureID == pictureID }) {
            grabPointsOfRowPictures[index].grabPoint = grabPoint
        } else {
            grabPointsOfRowPictures.append((pictureID, grabPoint))
        }
        updateGrabPointInPreview()
    }

    func rowPictureDisappeared(_ pictureID: Namespace.ID) {
        grabPointsOfRowPictures.removeAll { $0.pictureID == pictureID }
        updateGrabPointInPreview()
    }

    private func updateGrabPointInPreview() {
        let grabPoint = grabPointsOfRowPictures.first?.grabPoint
        if grabPointInPreview != grabPoint { grabPointInPreview = grabPoint }
    }

    /// Downwards, as the places in the window are.
    private var currentWindowCorner: CGPoint? { overlay?.window.map { CGPoint(x: $0.frame.minX, y: -$0.frame.maxY) } }

    /// The container is drawn somewhere else in the window: the app has moved it.
    func containerDrawn(at place: DrawnPlace) {
        // One with no size has no points of its own: it has those of the last that had some, where it is now.
        guard let place = place.frame.isEmpty ? containerPlace?.moved(to: place.frame.origin) : place else { return }
        keepUnderMouse(place)
    }

    /// The app has moved the container on the screen, in its window or with a corner of that. A pointer that stands still
    /// on the screen is then another one in the container, so the picture is put there and the place looked for, as after
    /// a movement. Right away: a release in this turn counts from the new place, too.
    /// - Parameter place: of the container in the window. `nil`: the one it was told last.
    private func keepUnderMouse(_ place: DrawnPlace? = nil) {
        guard let place = place ?? containerPlace else { return }
        let last = containerPlace, lastCorner = windowCorner
        containerPlace = place
        // Those that are told in the window may stand still there while the container moves.
        var isCounted = false
        if last?.frame.origin != place.frame.origin {
            for record in rowRecords.values where record.frameInWindow != nil {
                convertToContainer(record)
                isCounted = true
            }
            for record in emptyGroups.values where record.frameInWindow != nil {
                convertToContainer(record)
                isCounted = true
            }
            for record in headings.records.values where record.frameInWindow != nil {
                convertToContainer(record)
                isCounted = true
            }
        }
        // After the pointer is moved. Some of them may have been told before the container was, and counted from where it
        // stood: the line and a pulse are not left there.
        defer {
            if isCounted {
                for id in pulses.keys { movePulse(of: id) }
                moveHeadingPulse()
                listChanged()
            }
        }
        windowCorner = currentWindowCorner ?? lastCorner
        // As if the window had stood still, and the container had gone the way of its corner too.
        let now = place.moved(to: CGPoint(x: place.frame.minX + windowCorner.x - lastCorner.x, y: place.frame.minY + windowCorner.y - lastCorner.y))
        guard isDragActive, let new = last?.point(pointer, stayingAsItGoesTo: now),
              // Not by what is left of the sums: then nothing has moved.
              abs(new.x - pointer.x) > 0.001 || abs(new.y - pointer.y) > 0.001
        else { return }
        movePointer(to: new)
        followPointer()
        // Told while views are laid out: the lists and the overlay may not be where they belong yet.
        scheduleDropTargetUpdate()
        // The picture was put on the pixels as the overlay stood, so it is put there once more.
        Task { movePointer(to: pointer) }
    }

    private func followPointer() {
        guard heldItemID != nil, isDropFeedbackShown else { return }
        findList()
        updateDropTarget()
    }

    private func findList() {
        overlay?.edgeScroller.updateList(under: pointer, from: pressLocation, lists: listViewports)
    }

    /// Where the lists are seen, as their rows and headings say.
    func listViewports() -> [ListArea] {
        // A list whose groups are all closed has neither rows nor spaces.
        let all = rowRecords.values.compactMap(\.row?.list) + emptyGroups.values.compactMap(\.emptyGroup?.list) + headings.headingFrames.map(\.list)
        return all.filter { $0.viewport != nil }
    }

    /// Those of the lists that go one way.
    func listViewports(of direction: ListDirection) -> [CGRect] {
        listViewports().filter { $0.listDirection == direction }.compactMap(\.viewport)
    }

    /// The row is dimmed and the line shown a frame after the picture, so that no turn has the work of
    /// both: with the next movement, or without one when the pointer stands still.
    private func scheduleDropFeedback() {
        let pressNumber = pressNumber
        Task {
            try? await Task.sleep(for: .milliseconds(8))
            guard pressNumber == self.pressNumber, heldItemID != nil else { return }
            showDropFeedback()
            followPointer()
        }
    }

    private func showDropFeedback() {
        guard !isDropFeedbackShown, !isFinishPending else { return }
        isDropFeedbackShown = true
        for record in heldRowRecords { record.isDimmed = true }
        scheduleDragChange()
        #if DEBUG
        warnIfHeadingIsMissing()
        #endif
    }

    /// The row under a press in a margin of its list: it is seen there, but does not say so. The window is asked for the
    /// list only when a row lies under the press, and that list is then the one of the drag.
    private func rowInMargin(at start: CGPoint) -> (key: ItemID, value: Record)? {
        let under = rowRecords.filter { $0.value.row.map { $0.frame.contains($0.list.listDirection.toListSpace(start)) } == true }
        guard !under.isEmpty, let edges = overlay?.edgeScroller else { return nil }
        // A list is found only where it is on top: not under a toolbar or a bar.
        edges.findFirstList(at: start, lists: listViewports)
        // In a margin at the side lies no row.
        return under.first { entry in
            guard let row = entry.value.row, let viewport = row.viewport else { return false }
            let point = row.list.listDirection.toListSpace(start)
            return point.x >= viewport.minX && point.x < viewport.maxX && edges.isUnderPointer(list: row.list)
        }
    }

    /// All that is seen of a row: also what lies in a margin of its list, where the row does not say so. A press that
    /// takes the row is in it.
    private func visiblePartWithMargins(of row: RowFrame<ItemID, GroupID>, pressedAt start: CGPoint) -> CGRect {
        // Nearly every press: the row lies between the margins, and the window is not asked.
        guard let viewport = row.viewport, row.frame.minY < viewport.minY - 0.5 || row.frame.maxY > viewport.maxY + 0.5, let edges = overlay?.edgeScroller
        else { return row.visiblePart }
        edges.findFirstList(at: start, lists: listViewports)
        let direction = row.list.listDirection
        guard edges.isListUnderPointer(going: direction) else { return row.visiblePart }
        return edges.visiblePart(of: row.frame, around: direction.toListSpace(start), in: viewport, viewports: listViewports(of: direction)) ?? row.visiblePart
    }

    /// Whether a press is on a heading, also on one that is seen in a margin of its list. What lies under it is not
    /// taken. A click or a button in it works as before: the library only takes nothing there.
    /// - Parameter point: as it is drawn.
    private func isHeading(at point: CGPoint) -> Bool {
        headings.headingFrames.contains { heading in
            let listPoint = heading.list.listDirection.toListSpace(point)
            guard heading.frame.contains(listPoint) else { return false }
            // Beside the part without margins only a heading of the list that is on top there counts.
            guard let viewport = heading.viewport, !viewport.contains(listPoint), let edges = overlay?.edgeScroller else { return true }
            edges.findFirstList(at: point, lists: listViewports)
            return edges.isUnderPointer(list: heading.list)
        }
    }

    private func startDrag(at start: CGPoint, takesPicture: Bool, appDrawsPreview: Bool) {
        // A press that comes before the last release is all done.
        pendingFinish?.run()
        pressNumber += 1
        updateOtherListDirections()
        // What was told before the list was on screen, or before AppKit had it, may not be right yet.
        if defaultListDirection == .leftward || otherListDirections.contains(.leftward) {
            for record in rowRecords.values { correctViewport(of: record) }
            for record in emptyGroups.values { correctViewport(of: record) }
            for record in headings.records.values { correctViewport(of: record) }
        }
        guard containerBounds?.contains(start) ?? true, overlay?.otherButtonFilter.isAnyDown != true, !isHeading(at: start),
              let (id, record) = rowRecords.first(where: { $0.value.row.map { $0.isUnder($0.list.listDirection.toListSpace(start)) } == true }) ?? rowInMargin(at: start),
              let row = record.row, groupOrder.contains(row.group),
              record.canStartDrag(at: row.list.listDirection.toListSpace(start), listDirection: row.list.listDirection)
        else {
            // A press that takes nothing leaves nothing of a list that was looked for.
            overlay?.edgeScroller.stop()
            return isPressIgnored = true
        }
        let listDirection = row.list.listDirection, listStart = listDirection.toListSpace(start)
        (foundListDirection, heldListDirection) = (listDirection, listDirection)
        #if DEBUG
        warnIfShared(row: id)
        #endif
        let all = visiblePartWithMargins(of: row, pressedAt: start)
        // Without what a heading lies over, which would be in the picture. The picture is of what is drawn.
        let seen = listDirection.fromListSpace(row.viewport.map { HeadingCover.areaBetweenHeadings(all, around: listStart.y, of: $0, without: headingFrames(of: listDirection)) } ?? all)
        var rowImage: CGImage?, rowImageSize = seen.size, rowImageScale: CGFloat = 1
        if takesPicture, let overlay {
            let area = overlay.alignedToPixels(seen)
            let image = overlay.renderPicture(of: area)
            if appDrawsPreview {
                (rowImage, rowImageSize, rowImageScale) = (image, area.size, overlay.window?.backingScaleFactor ?? 1)
            } else if let image {
                overlay.showPicture(image, at: area)
            }
        }
        let group = items(of: row.group)
        if appDrawsPreview {
            overlay?.edgeScroller.findFirstList(at: start, lists: listViewports)
            let guesses = likelyIndexes(of: row, isInFirstList: true)
            heldIndex = group?.index(of: id, near: guesses.first ?? 0, or: guesses)
        }
        heldPicture = HeldPicture(
            item: heldIndex.flatMap { group?.item($0) },
            size: seen.size, grabPoint: CGPoint(x: start.x - seen.minX, y: start.y - seen.minY),
            pressNumber: pressNumber, rowImage: rowImage, rowImageSize: rowImageSize, rowImageScale: rowImageScale
        )
        heldItemID = id
        pressLocation = start
        heldGroupID = row.group
        heldRowRecords = [record]
        let pressNumber = pressNumber
        // Held strongly: a list that goes away for good takes every other holder with it, and the end of the drag is
        // still to be told.
        overlay?.watchForCancel { [self] in if self.pressNumber == pressNumber { cancel() } }
    }

    /// What is under the pointer in a group the app named, also one that refuses the held item.
    private var targetUnderPointer: Target? {
        let edges = edgesUnderPointer, size = edges?.contentSize, pointer = pointerInListSpace, direction = listDirectionUnderPointer
        let target = targetAtOwnRowInMargin() ?? Target.find(
            at: edges?.clampedToRows(pointer) ?? pointer, in: containerBoundsInListSpace, viewportWithMargins: edges?.viewportWithMargins, rows: rowFrames(of: direction),
            emptyGroups: emptyGroupFrames(of: direction).map { $0.withListContentSize(size) }, headings: headingFrames(of: direction),
            acceptingHeadings: headingsThatAcceptDrop().filter { $0.heading.list.listDirection == direction }
        )
        return target.flatMap { groupOrder.contains($0.group) ? $0 : nil }
    }

    /// `nil` where the app refuses the held item: no item is taken there, and the places beside don't take it instead.
    private func dropTarget(_ underPointer: Target?) -> Target? {
        guard let underPointer else {
            // Back from there, the app is asked anew.
            dropAnswer = nil
            return nil
        }
        return isDropAllowed(at: underPointer) ? underPointer : nil
    }

    /// - Parameter target: what takes the item there. A heading may take none although its group does.
    private func targetedGroup(_ underPointer: Target?, takenBy target: Target?) -> TargetedGroup<GroupID> {
        var isTaken = target != nil
        if case .heading(let group, _) = target, !headings.status(of: group).settings.acceptsDrop { isTaken = false }
        return TargetedGroup(groupID: underPointer?.group, acceptsHeldItem: isTaken)
    }

    /// In a margin of its list the pointer means the held item's own row when no other row of the list is nearer to it, so
    /// that an item that is let go where it was taken stays there, also from the space beside its row. The line is then at
    /// that row, in the margin too, but not on a bar that the list makes room for. Nearer to another row, or to an
    /// empty group, it is as at the edge of the rows between the margins.
    private func targetAtOwnRowInMargin() -> Target? {
        let pointer = pointerInListSpace
        guard let heldItemID, let row = rowRecords[heldItemID]?.row, row.list.listDirection == listDirectionUnderPointer, let area = row.viewport, !area.contains(pointer),
              containerBoundsInListSpace?.contains(pointer) ?? true, let edges = overlay?.edgeScroller, edges.isUnderPointer(list: row.list), let seen = edges.viewportWithMargins, seen.contains(pointer),
              !isHeading(at: self.pointer)
        else { return nil }
        let list = rowRecords.values.compactMap(\.row).filter { $0.list == row.list }
        func distance(to frame: CGRect) -> CGFloat { max(frame.minY - pointer.y, pointer.y - frame.maxY, 0) }
        let own = distance(to: row.frame), empty = emptyGroups.values.compactMap(\.emptyGroup).filter { $0.list == row.list }
        let taking = headingsThatAcceptDrop().filter { $0.heading.list == row.list }
        guard (list.map(\.frame) + empty.map(\.frame) + taking.map(\.heading.frame)).allSatisfy({ distance(to: $0) >= own }) else { return nil }
        // With all that is seen of the list, so that the line is not held back at the margin. Never under a heading: below
        // the ones at the upper edge, or above them for a row that is seen only there, in the margin.
        let headings = headingFrames(of: row.list.listDirection)
        let below = HeadingCover.areaBelowHeadings(seen, of: area, under: headings)
        let isAbove = pointer.y < area.minY && row.frame.maxY <= below.minY
        let open = isAbove ? HeadingCover.areaBetweenHeadings(seen, around: pointer.y, of: area, without: headings) : below
        let shown = RowFrame(id: row.id, group: row.group, frame: row.frame, list: ListArea(viewport: open, listDirection: row.list.listDirection))
        return .beside(Place(beside: shown, at: pointer, in: list))
    }

    /// Whether the app lets the held item be dropped there: the `acceptsDrop` of a group it does not come from, and then
    /// the `allowsMove` of the container. So within its own group an item can always be moved, unless that one says no.
    ///
    /// The answer is kept while the pointer means the same place, and while a release there would make the same move.
    /// With no `allowsMove` one answer is for all of a group.
    private func isDropAllowed(at target: Target) -> Bool {
        guard let known = items(of: target.group) else { return false }
        let canTake = target.group == heldGroupID ? nil : known.acceptsDrop
        guard canTake != nil || allowsMove != nil else {
            dropAnswer = nil
            return true
        }
        let place = allowsMove == nil ? .group(target.group) : target.askedPlace
        if let dropAnswer, dropAnswer.place == place { return dropAnswer.isAllowed }
        var move: Move?
        if allowsMove != nil {
            // Over its own row nothing is looked for: it is its own place, and the search is not to fall into the turn
            // that dims the row.
            let isOverOwnRow = if case .beside(let row) = target { row.rowID == heldItemID } else { false }
            if !isOverOwnRow { move = heldItemID.flatMap { makeMove(of: $0, at: target, isForAllowsMove: true) } }
            guard let move else {
                // Its own place is never refused. An item that is gone is let go soon, and there is nothing to ask about.
                guard isOverOwnRow || heldItemPlace != nil else { return false }
                return ask(about: place, move: nil) { true }
            }
            // As after one row and before the next one.
            if let dropAnswer, dropAnswer.move == move {
                dropAnswer.place = place
                return dropAnswer.isAllowed
            }
        } else if !isHeldThere() {
            return false
        }
        // Read now, never kept from the press.
        guard let heldGroupID, let heldIndex, let item = items(of: heldGroupID)?.item(heldIndex) else { return false }
        return ask(about: place, move: move) { [allowsMove] in
            (canTake?(item) ?? true) && (move.map { allowsMove?(item, $0) ?? true } ?? true)
        }
    }

    /// Asks the app, and watches what it reads for the answer: when that changes, the place is looked at again. The watch
    /// of the question before ends first, so that they never add up.
    private func ask(about place: AskedPlace<ItemID, GroupID>, move: Move?, _ question: () -> Bool) -> Bool {
        // Let go of first: its watch then does nothing as it ends.
        dropAnswer = nil
        watchStopper.stoppedWatchCount += 1
        let answer = DropAnswer<ItemID, GroupID>(place: place, move: move)
        #if DEBUG
        let watchCount = openWatchCount
        watchCount.withLock { $0 += 1 }
        #endif
        answer.isAllowed = withObservationTracking {
            _ = watchStopper.stoppedWatchCount
            return question()
        } onChange: { [weak self, weak answer] in
            #if DEBUG
            watchCount.withLock { $0 -= 1 }
            #endif
            guard answer != nil else { return }
            // Told before the change: a turn later it is made.
            Task { @MainActor [weak self, weak answer] in
                guard answer != nil else { return }
                self?.outdateDropAnswer()
            }
        }
        dropAnswer = answer
        return answer.isAllowed
    }

    /// Whether the drag is over, and what that does is still to be done, see `drop`.
    private var isFinishPending: Bool { heldItemID != nil && pendingFinish?.action != nil }

    /// Whether an item is held by a drag that goes on.
    var isDragActive: Bool { heldItemID != nil && !isFinishPending }

    private func finishNowIfPending() {
        if isFinishPending { pendingFinish?.run() }
    }

    func findPlace() {
        guard heldItemID != nil, isDropFeedbackShown else { return }
        updateListDirectionUnderPointer()
        let underPointer = targetUnderPointer, new = dropTarget(underPointer)
        // The same rectangle in another list space is another line on screen.
        let isLineTurned = new?.line != nil && listDirectionOfLine != listDirectionUnderPointer
        if line != new?.line || isLineTurned {
            if isLineTurned { listDirectionOfLine = listDirectionUnderPointer }
            if line != new?.line { line = new?.line }
            placeChangeCount += 1
        }
        if appDrawsLine { updateDropLineState(new) }
        let targeted = targetedGroup(underPointer, takenBy: new)
        var painted = (new?.highlight).map { listDirectionUnderPointer.fromListSpace($0) }
        if case .heading = new, !targeted.acceptsHeldItem { painted = nil }
        if highlight != painted {
            highlight = painted
            placeChangeCount += 1
        }
        updateTargetLook(new)
        updateRowUnderPointer(underPointer, takenBy: new)
        updateOpenedGroups(new, underPointer: underPointer)
        var heading: GroupID?
        if case .heading(let group, _) = underPointer { heading = group }
        // What the heading of a group that the drag opened takes changes too, as its rows come.
        let openedTaking = Set(groupsOpenedByDrag.keys.filter(takesByHeading))
        let isHeadingChanged = heading != headingGroupUnderPointer || openedTaking != openedGroupsTakingByHeading
        headingGroupUnderPointer = heading
        openedGroupsTakingByHeading = openedTaking
        if targetedGroup != targeted || isHeadingChanged {
            targetedGroup = targeted
            placeChangeCount += 1
            scheduleDragChange()
        }
    }

    /// What the line and the background are drawn with there. Written only when it is another one, as they are.
    private func updateTargetLook(_ target: Target?) {
        var look: ReorderLook?, visibleYRange: ClosedRange<CGFloat>?
        switch target {
        case .beside(let place): (look, visibleYRange) = (rowRecords[place.rowID]?.look, place.visibleYRange)
        case .emptyGroup(let group, _): look = emptyGroups[group]?.look
        case .heading(let group, _): look = headings.status(of: group).look
        case nil: break
        }
        if targetLook !== look { targetLook = look }
        if visibleYRangeOfLine != visibleYRange { visibleYRangeOfLine = visibleYRange }
    }

    /// Which row is to be told of the place, a frame later.
    private func updateRowUnderPointer(_ underPointer: Target?, takenBy target: Target?) {
        var row: Record?, isAfter: Bool?
        if case .beside(let place) = underPointer {
            row = rowRecords[place.rowID]
            if target != nil { isAfter = place.isAfter }
        }
        guard rowUnderPointer !== row || isLineAfterItemUnderPointer != isAfter else { return }
        rowUnderPointer = row
        isLineAfterItemUnderPointer = isAfter
        // With no view in a row that reads, this changes nothing of when the others are told.
        guard headings.reading.isRowRead else { return }
        placeChangeCount += 1
        scheduleDragChange()
    }

    /// Written only when it is another one, so that a line that only moves evaluates nothing of the app.
    private func updateDropLineState(_ target: Target?) {
        let told: LazyReorderDropLineState<GroupID>? = if case .beside(let place) = target { .init(length: place.line.width, groupID: place.group) } else { nil }
        if dropLineState != told { dropLineState = told }
    }

    /// The line as it is drawn: with the app's thickness, and in view. `nil`: there is none.
    var drawnLine: CGRect? {
        line.map {
            listDirectionOfLine.fromListSpace(DropPlace<ItemID, GroupID>.drawnLine($0, thickness: targetLook?.dropLineThickness ?? DropPlace<ItemID, GroupID>.lineHeight, keptWithin: visibleYRangeOfLine))
        }
    }

    // MARK: What the app is told of the drag

    /// The one question whether there is something to work out for somebody: with nobody who listens and no view that
    /// reads, nothing is told.
    private var isAnyoneToldOfDrag: Bool { onDragChange != nil || headings.reading.isRead }

    /// Tells of the drag a frame later, only the newest: the views of the app that read it, and then `onDragChange`. So
    /// no turn that takes the picture or moves the line has the app's work too, and the app is never told from inside a
    /// layout, where `findPlace` runs.
    func scheduleDragChange() {
        guard isAnyoneToldOfDrag, dragChangeTask == nil, isDragActive, isDropFeedbackShown else { return }
        let framesPerSecond = overlay?.window?.screen?.maximumFramesPerSecond ?? 0
        let frame: Duration = framesPerSecond > 0 ? .seconds(1) / framesPerSecond : .milliseconds(8)
        dragChangeTask = Task { [weak self] in
            try? await Task.sleep(for: frame)
            // What has just changed is drawn first, so that a slow view of the app is never part of the same update as the
            // line. So it goes on once the main run loop has made a whole pass with no change of the place.
            var seen: Int?
            while !Task.isCancelled, let count = self?.placeChangeCount, count != seen {
                seen = count
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            guard !Task.isCancelled, let self else { return }
            dragChangeTask = nil
            tellDragChange()
        }
    }

    private func tellDragChange() {
        guard isDragActive, isDropFeedbackShown, let heldItemID else { return }
        #if DEBUG
        tellingCount += 1
        #endif
        _ = isHeldThere()
        if headings.reading.isRead { tellViews() }
        guard onDragChange != nil else { return }
        // Before the app counts as told: a view of its own may end the drag here, and then the end tells the begin too.
        applyWaitingChanges()
        guard isDragActive, isDropFeedbackShown, self.heldItemID == heldItemID, let source = heldItemPlace ?? toldDrag?.source,
              let drag = Drag.dragToTell(after: toldDrag, itemID: heldItemID, source: source, targeted: targetedGroup) else { return }
        toldDrag = drag
        // Last: the app may end the drag in it, as by opening a window.
        onDragChange?(drag)
    }

    private func tellApp(of drag: Drag) {
        applyWaitingChanges()
        onDragChange?(drag)
    }

    /// Where the held item is in its group. `nil`: it is not where it was last looked for.
    private var heldItemPlace: LazyReorderPlace<ItemID, GroupID>? {
        guard let heldItemID, let heldGroupID, let heldIndex, groupOrder.contains(heldGroupID), let group = items(of: heldGroupID),
              heldIndex < group.count, group.id(heldIndex) == heldItemID else { return nil }
        return LazyReorderPlace(groupID: heldGroupID, insertionOffset: heldIndex, ownIndex: heldIndex, itemCount: group.count, itemIDAt: group.id)
    }

    /// What is told as the drag ends, worked out while the item is still held, as where it was is read from the data.
    /// - Parameters:
    ///   - isReleasedOverGroup: whether the button went up over a group, also one that does not take the item. `false` for
    ///     a cancel.
    ///   - targeted: what the begin says of a drag so short that it was not told yet.
    ///   - isRefusedSinceRelease: the app said no only after the release: `targeted` is that answer, and is told first
    ///     where another one was told last.
    /// - Returns: what is still to be told before the end, the begin or that change, and the end. `nil`: nobody is told,
    ///   or nothing was and the item is gone.
    private func dragEnd(
        completedMove: Move?, isReleasedOverGroup: Bool, targeted: TargetedGroup<GroupID>, isRefusedSinceRelease: Bool = false
    ) -> (before: Drag?, end: Drag)? {
        guard onDragChange != nil, let heldItemID else { return nil }
        let isThere = isHeldThere()
        guard let source = completedMove?.source ?? heldItemPlace ?? toldDrag?.source else { return nil }
        let before = toldDrag == nil || isRefusedSinceRelease ? Drag.dragToTell(after: toldDrag, itemID: heldItemID, source: source, targeted: targeted) : nil
        guard let lastTold = before ?? toldDrag else { return nil }
        let event: LazyReorderDragEvent = completedMove != nil ? .dropped : isReleasedOverGroup && isThere ? .droppedWithoutMove : .cancelled
        return (before, lastTold.ended(event, source: source, completedMove: completedMove))
    }

    // MARK: What the views of the app read

    /// Tells the group and the heading under the pointer, and whether each group that was read takes the held item.
    /// Only what differs is written.
    private func tellViews() {
        // Not where the answers were let go of, which is often while a list is evaluated: that would then depend on the
        // count, and be evaluated again when it is next counted up.
        if hasDroppedEndAnswers {
            hasDroppedEndAnswers = false
            endWatchStopper.stoppedWatchCount += 1
        }
        let built = headings.builtGroups()
        for (group, status) in headings.statusByGroup where status.isRead {
            let isTargeted = group == targetedGroup.groupID
            // Only a view that is built is asked for: nil leaves what the others have.
            var accepts: Bool?
            if isTargeted {
                accepts = targetedGroup.acceptsHeldItem
            } else if status.isAcceptanceRead, built.contains(group) {
                accepts = acceptsHeldItemAtEnd(of: group)
            }
            status.tell(
                isGroupTargeted: isTargeted, acceptsHeldItemAsGroup: accepts, isHeadingTargeted: group == headingGroupUnderPointer,
                acceptsHeldItemByHeading: accepts.map { $0 && takesByHeading(group) && status.settings.acceptsDrop }
            )
        }
        tellRows()
    }

    /// Tells the row the pointer means a place beside, and takes it back from the one that was told before.
    private func tellRows() {
        guard headings.reading.isRowRead else { return }
        let row = rowUnderPointer
        if toldRow !== row { toldRow?.tell(isNearestToPointer: false, isDropLineAfterItem: nil) }
        toldRow = row
        guard let row else { return }
        if !row.isListedAsTold {
            row.isListedAsTold = true
            toldRows.append(WeakRecord(value: row))
        }
        row.tell(isNearestToPointer: true, isDropLineAfterItem: isLineAfterItemUnderPointer)
    }

    /// A row that is gone for good has no view to take anything back from.
    private struct WeakRecord {
        weak var value: Record?
    }

    /// Whether a group would take the held item at its end, which is where a drop on its heading goes too.
    private func acceptsHeldItemAtEnd(of group: GroupID) -> Bool {
        guard let heldItemID, let heldGroupID, let heldIndex, groupOrder.contains(group), let known = items(of: group) else { return false }
        let status = headings.status(of: group)
        let isByHeading = groupRecords[group]?.isOpen != nil && shownCount(of: group) == 0 && !status.isOpenedByDrag
        // With no heading that takes it, such a group takes nothing.
        if isByHeading, !status.hasHeading || !status.settings.acceptsDrop { return false }
        let canTake = group == heldGroupID ? nil : known.acceptsDrop
        guard canTake != nil || allowsMove != nil else { return true }
        if let answer = endAnswers[group] { return answer.isAllowed }
        guard let item = items(of: heldGroupID)?.item(heldIndex) else { return false }
        // No move: the item is there already, and its own place is never refused.
        let move = allowsMove == nil ? nil : makeMove(of: heldItemID, toOffset: known.count, in: group, isOnHeading: isByHeading)
        let answer = EndAnswer()
        answer.isAllowed = withObservationTracking {
            _ = endWatchStopper.stoppedWatchCount
            return (canTake?(item) ?? true) && (move.map { allowsMove?(item, $0) ?? true } ?? true)
        } onChange: { [weak self, weak answer] in
            guard answer != nil else { return }
            // Told before the change: a turn later it is made.
            Task { @MainActor [weak self, weak answer] in
                guard answer != nil else { return }
                self?.outdateDropAnswer()
            }
        }
        endAnswers[group] = answer
        return answer.isAllowed
    }

    /// What the app answered about the ends of groups may have changed. Safe to call while views are updated.
    private func outdateEndAnswers() {
        guard !endAnswers.isEmpty else { return }
        // Let go of first: their watches then do nothing as they end.
        endAnswers = [:]
        hasDroppedEndAnswers = true
        scheduleDragChange()
    }

    /// The drag is over: nothing is set for any view, in this same update, and nothing of it is animated.
    private func takeBackFromViews() {
        let told = headings.statusByGroup.values.filter(\.isTold)
        guard !told.isEmpty || !toldRows.isEmpty else { return }
        disableAnimationsUntilDrawn()
        headings.renewReadersThatTookBack()
        for status in told { status.takeBack() }
        for row in toldRows { row.value?.takeBack() }
        toldRows = []
    }

    /// The button went up. The order, the picture, the line and the row change in one update, with
    /// nothing animated.
    ///
    /// Where the drag has opened groups that close now, none of this is done in the turn of the release: a list that is made
    /// shorter in the update of the gesture can be drawn before it is put back, as its rows do not say there where they
    /// stand. So all stays as it was held, and right after it, before anything is drawn, the move, the closing and the put
    /// back are one go.
    /// - Parameter move: the app's own. Called at most once.
    func drop(at point: CGPoint, move: @escaping (Move) -> Void) {
        // Before all else, also the app's move, which may be slow: the pulse is over in time all the same.
        let release = CACurrentMediaTime()
        defer { isPressIgnored = false }
        overlay?.checkForCancel()
        // One that is over already is not dropped as well.
        guard let heldItemID, !isFinishPending else { return }
        pointer = point
        findList()
        updateListDirectionUnderPointer()
        // Asked once more at the release, with the data as they are now.
        dropAnswer = nil
        let underPointer = targetUnderPointer, target = dropTarget(underPointer)
        #if DEBUG
        if case .emptyGroup(let group, _) = target { warnIfShared(emptyGroup: group) }
        #endif
        let made = target.flatMap { makeMove(of: heldItemID, at: $0) }
        var landing: DropSnapshot?
        // Also when nothing is moved: what closes must not take the list from where it is.
        let listsAtRelease = captureListsAtRelease(dropOn: made != nil ? target : nil)
        if let target, made != nil {
            // Before the update of the drop: it reads the rows as they stand. Not before `makeMove`: it looks for the item
            // and for the row at its place, see `isFromAbove`.
            landing = self.makeDropSnapshot(of: heldItemID, at: target)
        }
        let isLater = listsAtRelease?.openedGroups.isEmpty == false
        let madeAtRelease = made
        let carryOut = { [self] in
            // A later turn: what the app has changed since the release is in the move too. So the item and the row of the
            // place are looked for again, while the drag still says where the item was. Its own place stays no move.
            var made = isLater && madeAtRelease != nil ? target.flatMap { makeMove(of: heldItemID, at: $0) } : madeAtRelease
            // Another move by now: the app is asked about that one too.
            var isRefusedSinceRelease = false
            if let target, made != nil, made != madeAtRelease {
                dropAnswer = nil
                if !isDropAllowed(at: target) { (made, isRefusedSinceRelease) = (nil, true) }
            }
            if listsAtRelease != nil || made != nil { disableAnimationsUntilDrawn() }
            if made != nil {
                // It leaves the place that one shows.
                endPulse(of: heldItemID)
                endHeadingPulse()
            }
            // What is left to do after the move, by whoever comes first: what is queued here, or what runs right before
            // the frame.
            let after = Once()
            // Queued ahead of what the app queues in its move, and the main queue is first in, first out: so the list is
            // looked at first, and the app's own scroll has the last word.
            if landing != nil || listsAtRelease != nil {
                DispatchQueue.main.async { [weak self] in
                    guard let self, after.action != nil else { return }
                    overlay?.window?.contentView?.layoutSubtreeIfNeeded()
                    // Not there yet: the app may change its data later in this turn.
                    guard isMoveInData(heldItemID, landing, made) else { return }
                    after.run()
                }
            }
            isCarryingOutDrop = true
            withoutAnimation {
                let told = dragEnd(
                    completedMove: made, isReleasedOverGroup: underPointer != nil,
                    targeted: targetedGroup(underPointer, takenBy: isRefusedSinceRelease ? nil : target), isRefusedSinceRelease: isRefusedSinceRelease
                )
                resetDrag()
                isCarryingOutDrop = false
                // Only now that nothing is held: what the app does in it can cancel nothing then.
                if let before = told?.before { tellApp(of: before) }
                if let made {
                    lastDrop = (heldItemID, made.destination.groupID, groupRecords[made.destination.groupID]?.lastFoundIndex ?? 0)
                    applyWaitingChanges()
                    move(made)
                }
                // In this same update, so that what the app shows of it is in the first frame too.
                if let end = told?.end { tellApp(of: end) }
            }
            guard let made else {
                if let listsAtRelease { _ = restoreLists(listsAtRelease) }
                return
            }
            let hasPulse = showsPulse
            after.action = { [weak self] in
                // A drop on a heading where nothing closes leaves the list where it is, as any drop does.
                let isPutBack = listsAtRelease.flatMap { self?.restoreLists($0) } == true
                if let listsAtRelease, listsAtRelease.showsDrop, isPutBack || listsAtRelease.isDropOnHeading {
                    let expectedRow = listsAtRelease.putsBackListsThatLoseTheirPlace ? landing.flatMap { self?.estimatedRowFrame($0) } : nil
                    self?.showDrop(of: heldItemID, in: made.destination.groupID, listsAtRelease, expectedRow: expectedRow)
                } else if let landing {
                    self?.scrollToDroppedItem(landing)
                }
                self?.lastDrop = nil
                // Not before the list was scrolled: that moves the row.
                guard hasPulse, let self else { return }
                let scrolledList = landing?.list ?? listsAtRelease?.dropList
                if isShowingRows(made.destination.groupID) {
                    schedulePulse(around: heldItemID, from: made.source, since: release, in: scrolledList)
                } else {
                    pulseHeading(of: made.destination.groupID, holding: heldItemID, from: made.source, since: release, in: scrolledList)
                }
            }
            if listsAtRelease != nil { pendingFinish = after }
            // Closed and laid out in this go, so that the system can only draw the list as it then stands.
            if isLater, let listsAtRelease {
                _ = restoreLists(listsAtRelease)
                if isMoveInData(heldItemID, landing, made) { return after.run() }
                // Behind what the app has queued in its move, and then as for any drop.
                DispatchQueue.main.async { [weak self] in
                    guard let self, after.action != nil else { return }
                    overlay?.window?.contentView?.layoutSubtreeIfNeeded()
                    if isMoveInData(heldItemID, landing, made) { after.run() } else { beforeDrawing { after.run() } }
                }
                return
            }
            beforeDrawing { after.run() }
        }
        if isLater { finishAfterCurrentUpdate(carryOut) } else { carryOut() }
    }

    /// Whether the data says what the app's move was to make of it.
    private func isMoveInData(_ item: ItemID, _ landing: DropSnapshot?, _ made: Move?) -> Bool {
        if let landing { return currentIndex(of: landing) != nil }
        guard let made else { return true }
        let group = items(of: made.destination.groupID)
        return group?.index(of: item, near: group?.count ?? 0, 0) != nil
    }

    /// Keeps what ends the drag for right after this, outside the update that is running: until then nothing changes.
    private func finishAfterCurrentUpdate(_ carryOut: @escaping () -> Void) {
        isDropFeedbackShown = false
        overlay?.stopWatching()
        overlay?.edgeScroller.stop()
        cancelGroupTasks()
        let finish = Once()
        finish.action = carryOut
        pendingFinish = finish
        // Whoever comes first. Both hold the drag, so that it is carried out when the container is gone too. The queued
        // one is for a drag that SwiftUI ends while it is about to draw, as with `.disabled`: what is added before the
        // frame then waits for the next event.
        beforeDrawing { finish.run() }
        DispatchQueue.main.async { finish.run() }
    }

    func ids(around index: Int, in group: GroupID) -> [ItemID?]? {
        guard let items = items(of: group), index < items.count else { return nil }
        return (index - 1...index + 1).map { $0 >= 0 && $0 < items.count ? items.id($0) : nil }
    }

    /// Whether the item and the ones beside it are at this place. Nothing is looked for: the same three are there, or not.
    func isItem(_ item: ItemID, stillAt place: LazyReorderPlace<ItemID, GroupID>) -> Bool {
        ids(around: place.indexInGroup, in: place.groupID) == [place.previousItemID, item, place.nextItemID]
    }

    /// Whether the app has left the item where it was. So when the app refuses a move and adds or deletes an item above it
    /// or beside it in the same update, it counts as moved.
    private func isUnmoved(_ item: ItemID, at source: LazyReorderPlace<ItemID, GroupID>) -> Bool {
        // A group out of view may still list an item that has left it, so its row has to be in that group too.
        rowRecords[item]?.groupID == source.groupID && isItem(item, stillAt: source)
    }

    /// A frame later: the new order is not to wait for it. It is over in time all the same.
    /// - Parameter source: where the item was. Still there it has no pulse: the app has refused the move.
    private func schedulePulse(around item: ItemID, from source: LazyReorderPlace<ItemID, GroupID>, since release: CFTimeInterval, in scrolledList: EdgeScroller.ScrolledList?) {
        Task {
            try? await Task.sleep(for: .milliseconds(8))
            if isUnmoved(item, at: source) { return }
            startPulse(around: item, since: release, in: scrolledList)
        }
    }

    /// - Parameter scrolledList: the list of the drop, if it is known.
    func startPulse(around item: ItemID, since release: CFTimeInterval, in scrolledList: EdgeScroller.ScrolledList? = nil) {
        // One that is lost is the old row of an item whose new one is out of sight.
        guard let record = rowRecords[item], !record.isItemMissing, let row = record.row else { return }
        let direction = row.list.listDirection
        // An item can be dropped into a margin, and is seen there too.
        let margins = row.viewport.flatMap { area in
            scrolledList.flatMap { list in
                list.listDirection == direction ? overlay?.edgeScroller.margins(for: area, in: list, across: row.frame, viewports: listViewports(of: direction)) : nil
            }
        } ?? EdgeScroller.Margins()
        let area = row.viewport.map { pulseArea(of: $0, direction, margins: margins) }
        guard !(area.map(row.frame.intersection) ?? row.frame).isEmpty else { return }
        endPulse(of: item)
        let band = overlay?.startPulse(
            around: direction.fromListSpace(row.frame), in: area.map { direction.fromListSpace($0) } ?? containerBounds, since: release,
            color: record.look?.dropPulseColor, cornerRadius: record.look?.dropPulseCornerRadius ?? DragOverlayView.pulseCornerRadius, listDirection: direction
        ) { [weak self] band in
            // By then there may be another one of the same item.
            if self?.pulses[item]?.band === band { self?.pulses[item] = nil }
        }
        if let band { pulses[item] = (band, record, row, margins) }
    }

    /// Where a pulse around a row may be seen: not over a heading at the upper edge of the list.
    private func pulseArea(of viewport: CGRect, _ direction: ListDirection, margins: EdgeScroller.Margins) -> CGRect {
        HeadingCover.areaBelowHeadings(margins.around(viewport), of: viewport, under: headingFrames(of: direction))
    }

    /// A pulse goes with its row: the list may scroll, or another item come in above. It is taken away when the row is
    /// gone, has another size, or is in another group.
    private func movePulse(of item: ItemID) {
        guard let (band, record, last, margins) = pulses[item] else { return }
        guard rowRecords[item] === record, !record.isItemMissing, let row = record.row, row.group == last.group, row.list.listDirection == last.list.listDirection,
              abs(row.frame.width - last.frame.width) < 0.5, abs(row.frame.height - last.frame.height) < 0.5
        else { return endPulse(of: item) }
        let direction = row.list.listDirection
        // Also when the row stands: a heading may have come over it.
        let seen = row.viewport.map { direction.fromListSpace(pulseArea(of: $0, direction, margins: margins)) }
        guard let area = seen ?? containerBounds ?? overlay?.bounds else { return }
        band.move(to: direction.fromListSpace(row.frame), in: area)
        // With the size it started with, so that many small changes add up.
        pulses[item]?.row = RowFrame(id: item, group: row.group, frame: CGRect(origin: row.frame.origin, size: last.frame.size), list: row.list)
    }

    private func endPulse(of item: ItemID) {
        pulses.removeValue(forKey: item)?.band.end()
    }

    /// The move that a release over this place would make, with the data as it is now. It tells nobody and changes
    /// nothing of the drag.
    /// - Parameter isForAllowsMove: the move is only to ask `allowsMove` about: then also on a heading that takes no drop,
    ///   as a hold on it opens its group all the same.
    /// - Returns: `nil` when nothing would change, or when the item or the row of the place is not where it was.
    private func makeMove(of held: ItemID, at target: Target, isForAllowsMove: Bool = false) -> Move? {
        // It also leaves where the item is now: the source, and where the row of the place is looked for.
        guard isHeldThere() else { return nil }
        switch target {
        case .beside(let place):
            return insertionOffset(at: place).flatMap { makeMove(of: held, toOffset: $0, in: place.group) }
        case .emptyGroup(let group, _):
            // The space of a group that has just got an item may still be there.
            return makeMove(of: held, toOffset: items(of: group)?.count ?? 0, in: group)
        case .heading(let group, _):
            // In its own group it is at the place already, as far as a heading says.
            guard group != heldGroupID, isForAllowsMove || headings.status(of: group).settings.acceptsDrop else { return nil }
            return makeMove(of: held, toOffset: items(of: group)?.count ?? 0, in: group, isOnHeading: true)
        }
    }

    private func makeMove(of held: ItemID, toOffset insertionOffset: Int, in group: GroupID, isOnHeading: Bool = false) -> Move? {
        guard let heldGroupID, let heldIndex, let oldItems = items(of: heldGroupID), let newItems = items(of: group) else { return nil }
        return Move(
            itemID: held,
            source: LazyReorderPlace(groupID: heldGroupID, insertionOffset: heldIndex, ownIndex: heldIndex, itemCount: oldItems.count, itemIDAt: oldItems.id),
            destination: LazyReorderPlace(
                groupID: group, insertionOffset: insertionOffset, ownIndex: group == heldGroupID ? heldIndex : nil, itemCount: newItems.count, itemIDAt: newItems.id
            ),
            wasDroppedOnHeading: isOnHeading
        )
    }

    /// What the app said of the end of one group.
    private final class EndAnswer {
        var isAllowed = false
    }

    /// Runs once, later in this turn but before anything of it is drawn. In a gesture's own update the rows
    /// do not say yet where they stand now.
    private func beforeDrawing(_ act: @escaping () -> Void) {
        let when = CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue
        // The first of all: the system draws at the same time, but after others.
        let observer = CFRunLoopObserverCreateWithHandler(nil, when, false, .min) { _, _ in MainActor.assumeIsolated { act() } }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    /// Something that is done once, by whoever comes first.
    private final class Once {
        var action: (() -> Void)?
        func run() {
            let act = action
            self.action = nil
            act?()
        }
    }

    /// A drop, as it is known right before the release.
    private struct DropSnapshot {
        let itemID: ItemID
        let target: Target
        let list: EdgeScroller.ScrolledList
        /// The edge of the row at the place, or the start of the empty group. It may be out of sight.
        let line: CGFloat
        /// Of the item's row.
        let itemHeight: CGFloat
        /// Between two rows.
        let rowSpacing: CGFloat
        /// Whether the item comes from above its place, and not from below it. `nil`: in another list.
        let isFromAbove: Bool?
        /// The other rows that were seen in the list, with where each started. None in another list.
        let visibleRowTops: [ItemID: CGFloat]
        /// The group the item was in, all groups in their order, and how many items those had that tell whether the app
        /// changed more than the drop: these two of the drop and those with rows that were built. None in another list.
        let sourceGroupID: GroupID
        let groupIDs: [GroupID]
        let itemCounts: [GroupID: Int]
        /// Which end of all it holds the list stood at.
        let listEnd: Int?
        /// Whether rows have differed in height, see `rowHeights`: only then is a list that has lost its place searched.
        let hasUnevenRows: Bool
    }

    private func makeDropSnapshot(of item: ItemID, at target: Target) -> DropSnapshot? {
        // On a heading there is no row that says where the item would be.
        if case .heading = target { return nil }
        // The last row it had: that one may be gone by now.
        guard let scrolledList = edgesUnderPointer?.scrolledList, let own = heldRowRecords.last(where: { $0.row != nil })?.row?.frame, let from = heldGroupID else { return nil }
        let isFromAbove = overlay?.edgeScroller.isInFirstList == true ? isFromAbove(target) : nil
        var counts: [GroupID: Int] = [:]
        if isFromAbove != nil {
            for group in rowRecords.values.compactMap(\.row?.group) + [from, target.group] where counts[group] == nil { counts[group] = items(of: group)?.count }
        }
        #if DEBUG
        countedGroupCount = counts.count
        #endif
        let end = overlay?.edgeScroller.end(of: scrolledList)
        // The built rows of one list, by where they say it is seen: those of another one stay where they are.
        func rows(in list: ListArea) -> [RowFrame<ItemID, GroupID>] {
            guard let viewport = list.viewport else { return [] }
            return rowRecords.values.compactMap(\.row).filter { row in
                row.list.listDirection == list.listDirection && row.viewport.map { abs($0.minX - viewport.minX) < 1 && abs($0.minY - viewport.minY) < 1 } ?? false
            }
        }
        func seen(_ rows: [RowFrame<ItemID, GroupID>]) -> [ItemID: CGFloat] {
            guard isFromAbove != nil else { return [:] }
            let others = rows.lazy.filter { $0.id != item && !$0.visiblePart.isEmpty }.map { ($0.id, $0.frame.minY) }
            return Dictionary(others) { first, _ in first }
        }
        // Between two rows of a group, one right after the other.
        func rowSpacing(_ rows: [RowFrame<ItemID, GroupID>]) -> CGFloat {
            var least: CGFloat?
            for group in Dictionary(grouping: rows, by: \.group).values {
                let frames = group.map(\.frame).sorted { $0.minY < $1.minY }
                for (row, next) in zip(frames, frames.dropFirst()) where next.minY - row.maxY > -0.5 {
                    least = min(least ?? .infinity, next.minY - row.maxY)
                }
            }
            return max(0, least ?? 0)
        }
        guard case .beside(let place) = target else {
            return emptyGroups[target.group]?.emptyGroup.map {
                let rows = rows(in: $0.list)
                return DropSnapshot(
                    itemID: item, target: target, list: scrolledList, line: $0.frame.minY, itemHeight: own.height, rowSpacing: rowSpacing(rows), isFromAbove: isFromAbove,
                    visibleRowTops: seen(rows), sourceGroupID: from, groupIDs: groupOrder.ids, itemCounts: counts, listEnd: end,
                    hasUnevenRows: rowHeights[scrolledList.listDirection]?.isUneven == true
                )
            }
        }
        guard let beside = rowRecords[place.rowID]?.row else { return nil }
        let rows = rows(in: beside.list)
        return DropSnapshot(
            itemID: item, target: target, list: scrolledList, line: place.isAfter ? beside.frame.maxY : beside.frame.minY,
            itemHeight: own.height, rowSpacing: rowSpacing(rows), isFromAbove: isFromAbove, visibleRowTops: seen(rows),
            sourceGroupID: from, groupIDs: groupOrder.ids, itemCounts: counts, listEnd: end, hasUnevenRows: rowHeights[scrolledList.listDirection]?.isUneven == true
        )
    }

    /// By the order, not by where the item's row was last seen: one that is taken down as the app scrolls far in one
    /// step says nothing of it. Only right after `makeMove`, which leaves where both were found.
    private func isFromAbove(_ target: Target) -> Bool {
        LandingScroll.isFromAbove(
            item: (heldGroupID.flatMap(groupOrder.ids.firstIndex) ?? 0, heldIndex ?? 0),
            place: (groupOrder.ids.firstIndex(of: target.group) ?? 0, groupRecords[target.group]?.lastFoundIndex ?? 0)
        )
    }

    /// When an item leaves from above the view, SwiftUI keeps still what is seen, and the item comes in below the
    /// line. At the lower edge that is out of sight, and the same at the upper one from below. Then the list goes back
    /// toward where the rows would stand without that, before the new order is drawn.
    ///
    /// Its offset does not tell: it stays the same when the item was the last one of its group.
    ///
    /// Beside a row that is cut off that can be too little, see ``LandingScroll``.
    ///
    /// Among rows of very different heights SwiftUI can lose its place, at any place in the view. The list is then put
    /// where it stood, and before that brought there when the drop is not even built any more. Brought there only where
    /// rows have differed in height: with rows of one height a far scroll in the app's move stands.
    ///
    /// Nothing leaves a list that gets the item of another one: there it only has to be seen.
    private func scrollToDroppedItem(_ landing: DropSnapshot) {
        guard let overlay, let content = overlay.window?.contentView else { return }
        content.layoutSubtreeIfNeeded()
        let listDirection = landing.list.listDirection
        func now() -> CGRect? { rowRecords[landing.itemID]?.row?.frame ?? estimatedRowFrame(landing) }
        // The app may have put the item somewhere else, or have left it where it was.
        guard let index = currentIndex(of: landing) else { return }
        // Among rows of one height SwiftUI does not lose the place of a list. From right to left a heading, as wide as it
        // is, makes it lose it too.
        let canLosePlace = landing.hasUnevenRows || listDirection == .leftward && !headingFrames(of: listDirection).isEmpty
        // A list from right to left that shows its start again, and stood within a view of it: SwiftUI (macOS 27) lost its
        // place, see `captureListsAtRelease(dropOn:)`. It goes back by its offset, and the rows up to there are built on
        // the way, as in a list that kept it. Further on the place is searched below.
        if listDirection == .leftward, canLosePlace, landing.list.initialOffset > 0.5, landing.list.initialOffset < landing.list.viewport.height,
           overlay.edgeScroller.end(of: landing.list) == -1, isDropTheOnlyChange(landing) {
            overlay.edgeScroller.scroll(landing.list, by: landing.list.initialOffset - landing.list.currentOffset)
            content.layoutSubtreeIfNeeded()
        }
        // In a list that stands the row of the place is still built, or the item.
        var wasLost = false
        // Where the list can not have lost it, one that shows another part was scrolled by the app.
        if case .beside(let place) = landing.target, landing.isFromAbove != nil, canLosePlace, rowRecords[place.rowID]?.row == nil, rowRecords[landing.itemID]?.row == nil,
           // One that went to its start or end as the move was made is taken for sent there by the app. A jump near the end
           // of a list can end there too, and is then left. From right to left it is to its start that SwiftUI (macOS 27)
           // jumps when the items of a lazy list with uneven widths change: that one is not left.
           overlay.edgeScroller.end(of: landing.list).map({ $0 == landing.listEnd || $0 == -1 && listDirection == .leftward }) ?? true, isDropTheOnlyChange(landing) {
            guard restoreLostPlace(landing, to: place, index: index, in: overlay, content) else { return }
            wasLost = true
        }
        guard var row = now() else { return }
        guard let isFromAbove = landing.isFromAbove else {
            overlay.edgeScroller.scrollToShow(row, in: landing.list)
            // It may not have been built until now. Both in this turn: only where the list stands after them is drawn.
            content.layoutSubtreeIfNeeded()
            if let row = rowRecords[landing.itemID]?.row?.frame { overlay.edgeScroller.scrollToShow(row, in: landing.list) }
            return
        }
        let before = landing.list.currentOffset
        // A list that was searched goes right to where it stood.
        if !wasLost { overlay.edgeScroller.undoShift(of: row, height: landing.itemHeight, in: landing.list, isDown: isFromAbove, line: landing.line) }
        let scrolled = landing.list.currentOffset - before
        if scrolled != 0 {
            content.layoutSubtreeIfNeeded()
            guard let next = now() else { return }
            row = next
        }
        // As the rows would have shifted without that step.
        let hasJumped = wasLost || LandingScroll.hasJumped(
            line: landing.line, viewport: HeadingCover.areaBelowHeadings(landing.list.viewport, of: landing.list.viewport, under: headingFrames(of: listDirection)),
            rowSpacing: landing.rowSpacing, offsetChange: before - landing.list.initialOffset,
            rowShifts: landing.visibleRowTops.lazy.compactMap { id, y in self.rowRecords[id]?.row.map { $0.frame.minY + scrolled - y } },
            visibleRowCount: landing.visibleRowTops.count, removedHeight: landing.itemHeight + landing.rowSpacing, insertedHeight: row.height + landing.rowSpacing,
            isDropTheOnlyChange: isDropTheOnlyChange(landing)
        )
        var isAfter = false
        if case .beside(let place) = landing.target { isAfter = place.isAfter }
        let stood = LandingScroll.itemTopWithoutJump(line: landing.line, height: landing.itemHeight, rowSpacing: landing.rowSpacing, isAfter: isAfter, isFromAbove: isFromAbove)
        guard overlay.edgeScroller.scrollToDroppedItem(row, expectedTop: hasJumped ? stood : nil, in: landing.list) else { return }
        // Once more: the row may not have been built until now, or be of another height than it was said to be.
        content.layoutSubtreeIfNeeded()
        if let row = rowRecords[landing.itemID]?.row?.frame { overlay.edgeScroller.scrollToDroppedItem(row, expectedTop: nil, in: landing.list) }
    }

    /// Where the item is in its group now. `nil`: not right beside the row of its place, or not first in an empty group.
    private func currentIndex(of landing: DropSnapshot) -> Int? {
        guard let group = items(of: landing.target.group) else { return nil }
        guard case .beside(let place) = landing.target else { return group.count > 0 && group.id(0) == landing.itemID ? 0 : nil }
        guard let index = group.index(of: place.rowID, near: lastDrop?.index ?? 0, groupRecords[place.group]?.lastFoundIndex ?? 0) else { return nil }
        let own = place.isAfter ? index + 1 : index - 1
        return own >= 0 && own < group.count && group.id(own) == landing.itemID ? own : nil
    }

    /// Whether the app changed no more than the drop does, as far as the counts of the groups tell: then a row that was
    /// seen stands in a list that stands, or has gone by the height of the item. Not so in an empty group, or beside one
    /// that is left empty: what it shows then has a height of its own.
    private func isDropTheOnlyChange(_ landing: DropSnapshot) -> Bool {
        guard case .beside(let place) = landing.target, groupOrder.ids == landing.groupIDs else { return false }
        var counts = landing.itemCounts
        counts[landing.sourceGroupID, default: 0] -= 1
        counts[place.group, default: 0] += 1
        return counts[landing.sourceGroupID] != 0 && counts.allSatisfy { items(of: $0.key)?.count == $0.value }
    }

    /// Scrolls a list that has lost its place until the item or the row of its place is built again, all in this turn:
    /// nothing of it is drawn but where it ends. See ``LostPlaceSearch``.
    ///
    /// Looking takes at most ``LostPlaceSearch/timeLimit``. After giving up, the way back to a row SwiftUI showed has
    /// that limit of its own, so the turn of such a drop can be blocked about twice as long.
    /// - Parameters:
    ///   - index: of the item in its group, now.
    /// - Returns: whether one of the two is built. `false`: not in time, and the list shows what SwiftUI showed.
    private func restoreLostPlace(_ landing: DropSnapshot, to place: Place, index: Int, in overlay: DragOverlayView, _ content: NSView) -> Bool {
        // As the list is seen now, which its rows say too: the app may have shown a bar in its move.
        guard let viewport = overlay.edgeScroller.viewport(of: landing.list) else { return false }
        // Where each group starts in the whole list: SwiftUI has built all groups above what it has shown.
        var starts: [GroupID: Int] = [:], before = 0
        for id in groupOrder.ids {
            starts[id] = before
            before += shownCount(of: id) ?? 0
        }
        let count = PlaceGuess.estimatedTotal(groupOrder.ids.map { shownCount(of: $0) })
        let list = ListArea(viewport: viewport, listDirection: landing.list.listDirection)
        /// The rows of the list that are in view, from the upper one.
        func shown() -> [(id: ItemID, record: Record, row: RowFrame<ItemID, GroupID>)] {
            rowRecords.compactMap { id, record -> (id: ItemID, record: Record, row: RowFrame<ItemID, GroupID>)? in
                guard let row = record.row, !record.isFrameOutdated, row.list.isSameList(as: list), !row.visiblePart.isEmpty else { return nil }
                return (id, record, row)
            }.sorted { $0.row.frame.minY < $1.row.frame.minY }
        }
        /// The row in view that is nearest to a place in the whole list.
        func nearest(to wanted: Int) -> (place: Int, frame: CGRect)? {
            var best: (place: Int, frame: CGRect)?, last: Int?
            for one in shown() {
                // Beside the row above it, so only the first one is far to look for.
                guard let group = items(of: one.row.group),
                      let index = group.index(of: one.id, near: last ?? one.record.index ?? index, groupRecords[one.row.group]?.lastFoundIndex ?? 0)
                else { continue }
                last = index
                let at = (starts[one.row.group] ?? 0) + index
                if best.map({ abs(at - wanted) < abs($0.place - wanted) }) ?? true { best = (at, one.row.frame) }
            }
            return best
        }
        // What SwiftUI shows now, to put it back if the place is not found.
        let offsetBeforeSearch = landing.list.currentOffset, seen = shown().map { (id: $0.id, group: $0.row.group, minY: $0.row.frame.minY) }
        #if DEBUG
        rowsShownWhenPlaceWasLost = Dictionary(shown().map { ($0.id, $0.row.frame) }) { first, _ in first }
        #endif
        let anchor = seen.first.flatMap { one in
            items(of: one.group)?.index(of: one.id, near: index, groupRecords[one.group]?.lastFoundIndex ?? 0).map { (id: one.id, place: (starts[one.group] ?? 0) + $0, minY: one.minY) }
        }
        if scrollUntilBuilt(
            to: (starts[place.group] ?? 0) + index, of: count, steps: searchSteps, in: landing.list, viewport: viewport, overlay, content, nearest: nearest(to:),
            until: { rowRecords[place.rowID]?.row != nil || rowRecords[landing.itemID]?.row != nil }
        ) { return true }
        #if DEBUG
        failedSearchCount += 1
        #endif
        overlay.edgeScroller.scroll(landing.list, by: offsetBeforeSearch - landing.list.currentOffset)
        content.layoutSubtreeIfNeeded()
        // SwiftUI may show other rows at the same offset by now: then back to one that was seen.
        guard let anchor, !seen.allSatisfy({ one in rowRecords[one.id]?.row.map { abs($0.frame.minY - one.minY) <= 1 } ?? false }) else { return false }
        #if DEBUG
        returnToShownRowCount += 1
        #endif
        if scrollUntilBuilt(
            to: anchor.place, of: count, steps: .max, in: landing.list, viewport: viewport, overlay, content, nearest: nearest(to:),
            until: { rowRecords[anchor.id]?.row != nil }
        ) {
            // Twice: the rows built by the first may move it.
            for _ in 0..<2 {
                guard let row = rowRecords[anchor.id]?.row?.frame else { break }
                overlay.edgeScroller.scroll(landing.list, by: row.minY - anchor.minY)
                content.layoutSubtreeIfNeeded()
            }
        } else {
            overlay.edgeScroller.scroll(landing.list, by: offsetBeforeSearch - landing.list.currentOffset)
            content.layoutSubtreeIfNeeded()
        }
        return false
    }

    /// Scrolls a list toward a place in the whole of it, until what is looked for is there. All in this turn. See
    /// ``LostPlaceSearch``.
    /// - Parameters:
    ///   - wanted: the place, counted from the start of the list.
    ///   - count: how many places the whole list has.
    ///   - viewport: where the list is seen.
    ///   - nearest: what is built and in view, nearest to a place: its own place, and where it is.
    /// - Returns: whether it is there. `false`: the rule said to stop.
    func scrollUntilBuilt(
        to wanted: Int, of count: Int, steps: Int, in scrolledList: EdgeScroller.ScrolledList, viewport: CGRect, _ overlay: DragOverlayView, _ content: NSView,
        nearest: (Int) -> (place: Int, frame: CGRect)?, until isThere: () -> Bool
    ) -> Bool {
        let began = CACurrentMediaTime()
        let isDown = CGFloat(wanted) / CGFloat(max(count, 1)) * overlay.edgeScroller.contentHeight(of: scrolledList) > scrolledList.currentOffset + viewport.height / 2
        var step = LostPlaceSearch(isDown: isDown, maximumSeconds: searchTime, maximumSteps: steps), moved = true
        while !isThere() {
            let near = nearest(wanted)
            let distance: CGFloat
            switch step.nextStep(rowsToGo: near.map { wanted - $0.place }, moved: moved, seconds: CACurrentMediaTime() - began) {
            case .byMeanRowHeight(let rows):
                distance = rows * overlay.edgeScroller.contentHeight(of: scrolledList) / CGFloat(max(count, 1))
            case .byOneView(let isDown):
                distance = near.map { isDown ? $0.frame.maxY - viewport.minY - 1 : $0.frame.minY - viewport.maxY + 1 } ?? 0
            case .mostOfAView(let isDown):
                distance = (isDown ? 0.75 : -0.75) * viewport.height
            case .stop:
                return false
            }
            let offset = scrolledList.currentOffset
            // Far up in one step SwiftUI may walk the rows in between, one by one, as it changes its guess of their
            // heights. When it comes from the start of the list it does so far less.
            if distance < -viewport.height {
                overlay.edgeScroller.scroll(scrolledList, by: -offset)
                content.layoutSubtreeIfNeeded()
                overlay.edgeScroller.scroll(scrolledList, by: offset + distance - scrolledList.currentOffset)
            } else {
                overlay.edgeScroller.scroll(scrolledList, by: distance)
            }
            moved = abs(scrolledList.currentOffset - offset) >= 1
            content.layoutSubtreeIfNeeded()
            #if DEBUG
            searchStepCount += 1
            #endif
        }
        return true
    }

    /// Where the item's row is when it is not built, but right beside the row at its place. In another list its height
    /// may be another one, where its text wraps: there only a point of it, enough to have it built.
    ///
    /// In a group that was empty it starts where that space did. Only its height and how far down it is count there.
    private func estimatedRowFrame(_ landing: DropSnapshot) -> CGRect? {
        let height = landing.isFromAbove == nil ? 1 : landing.itemHeight
        guard case .beside(let place) = landing.target else {
            return landing.isFromAbove.map {
                let y = LandingScroll.itemTopWithoutJump(line: landing.line, height: height, rowSpacing: landing.rowSpacing, isAfter: false, isFromAbove: $0)
                return CGRect(x: 0, y: y, width: 0, height: height)
            }
        }
        guard let beside = rowRecords[place.rowID]?.row?.frame else { return nil }
        let y = place.isAfter ? beside.maxY + landing.rowSpacing : beside.minY - landing.rowSpacing - height
        return CGRect(x: beside.minX, y: y, width: beside.width, height: height)
    }

    /// - Returns: `nil` when the row of the place is not in its group any more.
    private func insertionOffset(at place: Place) -> Int? {
        // Nearly always close to where the last one was found, also at the edge of a list that scrolls, or to the held item.
        // Else a guess by where the row is, which can go through all groups.
        guard let record = groupRecords[place.group], let group = record.items,
              let index = group.index(of: place.rowID, near: record.lastFoundIndex, heldIndex ?? 0, reach: 32)
                ?? group.index(of: place.rowID, near: heldIndex ?? 0, or: rowRecords[place.rowID]?.row.map { likelyIndexes(of: $0, isInFirstList: false) } ?? [])
        else {
            #if DEBUG
            warnIfShared(row: place.rowID)
            #endif
            return nil
        }
        // The rows that follow their items next are beside these two.
        if let heldGroupID, let heldIndex { groupRecords[heldGroupID]?.lastFoundIndex = heldIndex }
        record.lastFoundIndex = index
        return place.insertionOffset(besideRowAt: index)
    }

    /// Lets SwiftUI take in what was written so far. Called right before the library writes in another transaction, and
    /// before each time the app is called, which may write in an animation of its own.
    ///
    /// SwiftUI takes in what waits as soon as something is written in another transaction, in the middle of that write.
    /// When a view comes or goes with what waited, it goes on to evaluate the first view that reads the new value, before
    /// that value is there, and does not tell it again: the rows of a closed group stay, or a dropped item is in no group
    /// at all. Here that happens to a value that only one view reads, so there is nothing to lose.
    ///
    /// An `onChange` of the app runs in here, and may write and end the drag. What it writes is taken in by the second pass.
    private func applyWaitingChanges() {
        func write(_ pass: WaitingChangesPass, _ count: ReferenceWritableKeyPath<DragState, Int>) {
            var ownTransaction = Transaction()
            ownTransaction.waitingChangesPass = pass
            withTransaction(ownTransaction) { self[keyPath: count] += 1 }
        }
        write(.first, \.firstPassCount)
        write(.second, \.secondPassCount)
    }

    /// Changes something with no animation, also where a view of the app has one. What is written inside it in another
    /// transaction can be lost: that needs `applyWaitingChanges` right before it, as every call of the app has it.
    func withoutAnimation(_ change: () -> Void) {
        applyWaitingChanges()
        var still = Transaction(animation: nil)
        still.disablesAnimations = true
        withTransaction(still, change)
    }

    /// An app that animates its move starts an update of its own, which nothing here is part of. So the
    /// container turns animations off for every update until the main thread has drawn and sleeps.
    private func disableAnimationsUntilDrawn() {
        areAnimationsDisabled = true
        let sleeps = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, .max) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.areAnimationsDisabled = false }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), sleeps, .commonModes)
    }

    /// Lets go of the item with no move, also while the app animates something, such as a sheet that opens.
    /// What is left of the same drag does nothing.
    func cancel() {
        // A drag that was let go is not cancelled after all.
        finishNowIfPending()
        guard heldItemID != nil, !isCarryingOutDrop else { return }
        isPressIgnored = true
        let listsAtRelease = captureListsAtRelease(dropOn: nil)
        let carryOut = { [self] in
            if listsAtRelease != nil { disableAnimationsUntilDrawn() }
            withoutAnimation {
                let told = dragEnd(completedMove: nil, isReleasedOverGroup: false, targeted: targetedGroup)
                resetDrag()
                if let before = told?.before { tellApp(of: before) }
                if let end = told?.end { tellApp(of: end) }
            }
            if let listsAtRelease { _ = restoreLists(listsAtRelease) }
        }
        // As in `drop`.
        if listsAtRelease != nil { finishAfterCurrentUpdate(carryOut) } else { carryOut() }
    }

    /// The drag is over, also when no release was ever told.
    /// - Parameter pressNumber: which one ended. A later one goes on.
    func dragEnded(pressNumber: Int) {
        guard pressNumber == self.pressNumber else { return }
        cancel()
        isPressIgnored = false
    }

    private func resetDrag() {
        // What was on its way is not told any more: the end is, right away.
        dragChangeTask?.cancel()
        dragChangeTask = nil
        toldDrag = nil
        targetedGroup = TargetedGroup()
        headingGroupUnderPointer = nil
        rowUnderPointer = nil
        isLineAfterItemUnderPointer = nil
        toldRow = nil
        openedGroupsTakingByHeading = []
        takeBackFromViews()
        heldItemID = nil
        heldGroupID = nil
        heldIndex = nil
        dropAnswer = nil
        isDropAnswerOutdated = false
        watchStopper.stoppedWatchCount += 1
        endAnswers = [:]
        hasDroppedEndAnswers = false
        endWatchStopper.stoppedWatchCount += 1
        isDropFeedbackShown = false
        heldPicture = nil
        grabPointsOfRowPictures = []
        updateGrabPointInPreview()
        overlay?.hidePicture()
        overlay?.stopWatching()
        overlay?.edgeScroller.stop()
        line = nil
        dropLineState = nil
        highlight = nil
        targetLook = nil
        visibleYRangeOfLine = nil
        closeAllOpenedGroups()
        for record in heldRowRecords where record.isDimmed != false { record.isDimmed = false }
        heldRowRecords = []
    }
}
