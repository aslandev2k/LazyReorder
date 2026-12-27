import Observation
import QuartzCore
import SwiftUI

/// What a row that is built now tells the container, and what the container tells it.
@Observable final class RowLink<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    /// `nil`: nothing was said yet, the row asks the container.
    var isDimmed: Bool?
    @ObservationIgnored var row: RowFrame<ItemID, GroupID>?
    /// Its place as it was told in the window, in a column of a split view. `row` is counted from it. `nil`: it was told
    /// in the container.
    @ObservationIgnored fileprivate var inWindow: RowFrame<ItemID, GroupID>?
    /// The group it is in, with its items, and where it was there when it was last looked for.
    @ObservationIgnored private(set) var group: GroupID?
    @ObservationIgnored private(set) var items: GroupLink<ItemID>?
    @ObservationIgnored fileprivate var index: Int?
    /// The `RowContent` of the row.
    @ObservationIgnored var content: AnyObject?
    /// It came from another group: from then on its content is told, not evaluated.
    var hasMoved: Bool { lock != nil }
    /// Asks the app whether the item can be dragged, in the group it came to. `nil`: its `ForEach` says it.
    fileprivate(set) var lock: (() -> Bool)?
    /// It was out of view: it may be in any group by now, or show what its item was.
    @ObservationIgnored fileprivate var isOld = false
    /// It was out of view and was not told of its place since: `row` may be from before its list moved. One that comes
    /// back to the same place is not told of it, and keeps this: in doubt it is in the same list. So it can't be told
    /// by `isOld`, which ends as soon as the row was looked at.
    @ObservationIgnored fileprivate(set) var hasOldPlace = false
    /// How many updates there had been when it was made ready, if it is not in view yet.
    @ObservationIgnored fileprivate var readyAt: Int?
    /// Its item was in no group that was looked through. It may be in one that is told of later.
    @ObservationIgnored fileprivate(set) var isLost = false

    func enter(_ group: GroupID, _ items: GroupLink<ItemID>) {
        self.items = items
        self.group = group
        if let row, row.group != group { self.row = RowFrame(id: row.id, group: group, frame: row.frame, visible: row.visible) }
    }

    /// Whether the app lets the item be dragged. Read once, at the press.
    @ObservationIgnored var canDrag = true
    @ObservationIgnored let handles = RowHandles()
    /// The size the row is drawn with, told with its frame: in its own points, which are not those of the container when
    /// the list is scaled.
    @ObservationIgnored var size = CGSize.zero

    /// Whether a press here may take the item. The row must have told its place.
    func canBeTaken(at point: CGPoint) -> Bool {
        guard canDrag, let frame = row?.frame, frame.width > 0, frame.height > 0 else { return false }
        return handles.allow(CGPoint(
            x: (point.x - frame.minX) * size.width / frame.width, y: (point.y - frame.minY) * size.height / frame.height
        ))
    }
}

/// Where the picture that follows the pointer is held.
struct HeldPicture {
    /// The held item, for a picture the app draws. `nil`: the stage shows what the row looked like.
    let item: Any?
    /// The part of the row that was seen.
    let size: CGSize
    /// The point it was taken at, from its top left corner.
    let grip: CGPoint
}

/// One drag at a time in one container. It outlives every row, so a row that is taken down while it
/// is held takes nothing with it.
@Observable final class DragState<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    typealias Move = LazyReorderMove<ItemID, GroupID>
    typealias Place = DropPlace<ItemID, GroupID>
    typealias Target = DropTarget<ItemID, GroupID>
    typealias Link = RowLink<ItemID, GroupID>
    typealias Group = GroupItems<ItemID>

    // Seen by the layer above the lists only. A pointer move writes `line` and `area` when they change, and
    // `pointer`, which only a picture of the app's own reads.
    private(set) var picture: HeldPicture?
    private(set) var pointer = CGPoint.zero
    private(set) var line: CGRect?
    /// The background of the empty group under the pointer. There is never a line too.
    private(set) var area: CGRect?

    @ObservationIgnored private(set) var held: ItemID? {
        didSet { if (held == nil) != (oldValue == nil) { stage?.otherButtons.keep(held != nil, in: stage?.window) } }
    }
    @ObservationIgnored private(set) var heldGroup: GroupID?
    /// Where the button went down.
    @ObservationIgnored private var pressed = CGPoint.zero
    /// Where the held item was in its group when it was last looked for. `nil`: not looked for yet.
    @ObservationIgnored private var heldIndex: Int?
    /// Whether the row is dimmed and the line follows the pointer. Not yet in the turn that takes the picture.
    @ObservationIgnored private var isSettled = false
    /// Whether the groups the pointer came to take the held item. Each is asked once for each drag.
    @ObservationIgnored private var answers: [GroupID: Bool] = [:]
    /// Every row of the held item that was built since the press: SwiftUI may keep one that is scrolled away.
    @ObservationIgnored private(set) var dimmed: [Link] = []
    /// A press that holds nothing, or no longer: the rest of its drag is let go by.
    @ObservationIgnored private var isIgnored = false
    /// Counts the presses, so that the end of one never ends the next.
    @ObservationIgnored private(set) var press = 0
    /// Counts how often the held item was looked for because something had changed.
    @ObservationIgnored private var looks = 0

    @ObservationIgnored private(set) var links: [ItemID: Link] = [:]
    @ObservationIgnored private(set) var spaces: [GroupID: SpaceLink<ItemID, GroupID>] = [:]
    /// Where the headings tell of themselves.
    @ObservationIgnored let headings = HeadingDesk<GroupID>()
    /// The groups the held item has opened.
    @ObservationIgnored var opened: [GroupID: Opened] = [:]
    /// What the last release has left to do, see `drop`.
    @ObservationIgnored private var leftToDo: Once?
    /// The group whose heading was told that the item is over it.
    @ObservationIgnored var targeted: GroupID?
    /// How long the item has been on a heading, and what looks again when a pointer stands still there long enough.
    @ObservationIgnored var hold = HeadingHold<GroupID>()
    @ObservationIgnored var holding: Task<Void, Never>?
    /// The pulse around the heading of a group that does not show the item, with its size and the margins of its list.
    @ObservationIgnored var headingPulse: (band: StageView.Pulse, link: HeadingLink<GroupID>, group: GroupID, size: CGSize, margins: EdgeScroller.Margins)?
    @ObservationIgnored private(set) var groups: [GroupID: GroupLink<ItemID>] = [:]
    /// The groups that were told of since the rows last followed their items.
    @ObservationIgnored private var changed: Set<GroupID> = []
    /// Counts how often a group was told of.
    @ObservationIgnored private var updates = 0
    @ObservationIgnored private var isFollowing = false
    /// Whether a row in view may be one that came back, see `RowLink.isOld`.
    @ObservationIgnored private var hasOld = false
    @ObservationIgnored private(set) var order = GroupOrder<GroupID>([])
    @ObservationIgnored var bounds: CGRect?
    /// Where the container is drawn in the window, as it was last told.
    @ObservationIgnored private var containerPlace: DrawnPlace?
    /// The upper left corner of the window on the screen when the pointer was last right, its y downwards.
    @ObservationIgnored private var windowCorner = CGPoint.zero
    @ObservationIgnored weak var stage: StageView? {
        didSet {
            stage?.edges.sizeChanged = { [weak self] in self?.lookSoon(isResized: true) }
            stage?.edges.headings = { [weak self] in self?.headings.places ?? [] }
            // A heading may be held on while the list scrolls, and no group opens then.
            stage?.edges.rested = { [weak self] in self?.findPlace() }
            stage?.windowResized = { [weak self] in
                guard let self, held != nil else { return }
                // SwiftUI lays out a turn later, and an event before that would already count from the new layout: the
                // drop would miss the line, and a movement would count the way twice. The window is asked, not its content
                // view: the app may resize it from inside a layout, and AppKit then complains about the view's.
                stage?.window?.layoutIfNeeded()
                // It tells nothing when the container has the same place in the window.
                keepUnderMouse()
            }
        }
    }
    /// How long a list that has lost its place is searched, and with how many steps. Only a test hands in others.
    @ObservationIgnored var searchTime = FarStep.longest
    @ObservationIgnored var searchSteps = Int.max
    /// Of every row that has told its place since the container was shown, in all its lists. Only a list that has had rows
    /// of different heights is searched when it loses its place. So one with rows of one height is searched as well once
    /// another list of the container, or an earlier look of this one, had other heights.
    @ObservationIgnored private var rowHeights = RowHeights()
    /// Whether a drop that moves an item shows the pulse.
    @ObservationIgnored var showsPulse = false
    /// The pulses that run now, each with its item's row, where that stood when it was last told, and the margins of its
    /// list. Empty nearly always.
    @ObservationIgnored private(set) var pulses: [ItemID: (band: StageView.Pulse, link: Link, row: RowFrame<ItemID, GroupID>, margins: EdgeScroller.Margins)] = [:]
    /// Whether the app lets the lists of the container scroll.
    @ObservationIgnored var isScrollEnabled = true { didSet { listChanged() } }
    /// Whether the update of a drop is still to be drawn.
    @ObservationIgnored private(set) var isLanding = false
    /// The item of the last drop, and the group and about the place in it that it was dropped at, until that is drawn.
    @ObservationIgnored private var dropped: (item: ItemID, group: GroupID, index: Int)?

    #if DEBUG
    /// How often the wrapper of a row was evaluated: a test counts it.
    @ObservationIgnored var rowsChecked = 0
    /// How often a row told its place: a test counts it.
    @ObservationIgnored var rowsPlaced = 0
    /// How many rows were looked at to find those that have to follow their items: a test counts them.
    @ObservationIgnored private(set) var rowsLookedAt = 0
    /// How many steps were made to bring back a list that had lost its place, and how often it was given up: a test
    /// counts them.
    @ObservationIgnored private(set) var stepsBack = 0
    @ObservationIgnored private(set) var givenUp = 0
    /// How often a list that was given up was brought back to a row it had shown.
    @ObservationIgnored private(set) var wentBack = 0
    /// The rows SwiftUI showed as the last search began, in this very list: it does not lose its place the same way in two.
    @ObservationIgnored private(set) var shownAsLost: [ItemID: CGRect] = [:]
    /// How many groups had their items counted at the release of the last drop: a test counts them.
    @ObservationIgnored private(set) var groupsCounted = 0
    /// Whether the app was told of a group that is shown but was not given.
    @ObservationIgnored private(set) var isToldOfUnknown = false
    /// Whether the app was told of a row that came into a group with rows of another type.
    @ObservationIgnored private(set) var isToldOfOtherRow = false
    /// Whether the app was told of two `LazyReorderForEach` with one group.
    @ObservationIgnored private(set) var isToldOfShared = false
    /// Whether the app was told of a closed group with no heading.
    @ObservationIgnored var isToldOfNoHeading = false
    #endif

    init() {
        headings.changed = { [weak self] in self?.headingChanged($0) }
    }

    // MARK: Rows and groups

    /// A group is shown for the first time, or its items have changed. Safe to call while views are updated.
    func note(_ group: Group, for id: GroupID) { note(GroupLink(group), for: id) }

    func note(_ group: GroupLink<ItemID>, for id: GroupID) {
        // Two sections by their place that are swapped: what it told of the other group is not so any more.
        if let last = group.group?.base as? GroupID, last != id, groups[last] === group { groups[last] = nil }
        group.group = id
        groups[id] = group
        updates += 1
        if !links.isEmpty { followSoon(id) }
        if held != nil, heldGroup == id { Task { letGoIfDeleted() } }
        #if DEBUG
        // Later: the container may be told of a new group after its rows are.
        if !order.contains(id), !isToldOfUnknown { Task { tellIfUnknown(id) } }
        #endif
    }

    #if DEBUG
    private func tellIfUnknown(_ id: GroupID) {
        guard !order.contains(id), !isToldOfUnknown else { return }
        isToldOfUnknown = true
        print("LazyReorder: the group \(id) is in the list, but not among the ids given to lazyReorderContainer(for:in:), so its rows can't be dragged and it takes none.")
    }
    #endif

    /// Which groups the list has, in their order. Safe to call while views are updated.
    ///
    /// The app says it: SwiftUI builds only the groups on screen, and tells nobody of one that is deleted.
    func note(order ids: [GroupID]) {
        guard ids != order.ids else { return }
        order = GroupOrder(ids)
        // What the app deleted is not kept alive here. One that comes back is told of by its rows, or by its empty
        // space: when they appear, or now if they never went.
        groups = groups.filter { order.contains($0.key) }
        for link in links.values { if let group = link.group { knowAgain(group, link.items) } }
        for (group, link) in spaces { knowAgain(group, link.group) }
        for (group, headed) in headings.groups { knowAgain(group, headed.rows as? GroupLink<ItemID>) }
        headings.keep(where: order.contains)
        // A group whose heading is still told of stays open until the drag is over, and is closed then, also when it has
        // come back by then. Nothing observed is written here: this is a view update.
        opened = opened.filter { headings.groups[$0.key] != nil }
        if held != nil {
            Task {
                letGoIfDeleted()
                findPlace()
            }
        }
    }

    /// A group that came back with nothing evaluated: known from now on, also when what told of it is gone again.
    /// Not when its view tells of another group by now: sections by their place that were swapped.
    private func knowAgain(_ group: GroupID, _ items: GroupLink<ItemID>?) {
        if groups[group] == nil, order.contains(group), items?.group == AnyHashable(group) { groups[group] = items }
    }

    #if DEBUG
    private func tellOfOtherRow(_ id: ItemID) {
        guard !isToldOfOtherRow else { return }
        isToldOfOtherRow = true
        print("LazyReorder: the row of \(id) shows what it was in its old group, because the rows of its new group are views of another type. Use one type of view in all groups of a list.")
    }
    #endif

    #if DEBUG
    /// How long two views of rows with one group are there before the app is told: while it changes from one list to another
    /// with an animation, both are for a moment.
    static var sharedTime: Duration { .seconds(1) }

    /// Two `LazyReorderForEach` with one group: only what the last one tells is known, so the rows of the other can't be
    /// dragged, nothing can be dropped beside them, and what is dropped on its empty space goes to the last one. Looked
    /// at when that is tried.
    /// - Parameter isShared: whether there are two now. Asked once more after a while.
    private func tellIfShared(_ isShared: @escaping (DragState) -> Bool) {
        guard !isToldOfShared, isShared(self) else { return }
        Task { [weak self] in
            try? await Task.sleep(for: Self.sharedTime)
            guard let self, !isToldOfShared, isShared(self) else { return }
            isToldOfShared = true
            print("LazyReorder: two LazyReorderForEach in one container have the same group, or both have none, so only the rows of one of them can be dragged. Give each a group of its own, and all of them to lazyReorderContainer(for:in:).")
        }
    }

    /// - Parameter id: of a row that was pressed or dropped beside.
    private func tellIfShared(row id: ItemID) {
        guard let link = links[id] else { return }
        tellIfShared { state in
            guard state.links[id] === link, let group = link.group, let own = link.items, let known = state.groups[group], own !== known else { return false }
            return own.items?.index(of: id, near: own.found) != nil && known.items?.index(of: id, near: known.found) == nil
        }
    }

    /// - Parameter group: one whose empty space was dropped on.
    private func tellIfShared(space group: GroupID) {
        guard let space = spaces[group] else { return }
        tellIfShared { state in
            guard state.spaces[group] === space, let own = space.group, let known = state.groups[group], own !== known else { return false }
            return own.items?.count == 0 && (known.items?.count ?? 0) > 0
        }
    }
    #endif

    func items(of id: GroupID) -> Group? { groups[id]?.items }

    /// The rows follow their items as soon as SwiftUI is done with its update: with the first thing it tells of
    /// a row, or in the next turn when it tells nothing.
    private func followSoon(_ group: GroupID) {
        changed.insert(group)
        guard !isFollowing else { return }
        isFollowing = true
        Task {
            isFollowing = false
            follow()
        }
    }

    /// Finds the rows whose items are in another group now, and gives them, and those that came before, their content.
    ///
    /// Only after data has changed, or for a row that comes back into view, never on a pointer move. It looks at
    /// rows on screen, each beside where it was, and through a group only for an item that is gone from its own.
    func follow() {
        // Every row that is built calls this after each update of its group. SwiftUI may have kept many out of view.
        guard !changed.isEmpty || hasOld else { return }
        let changed = changed
        self.changed = []
        hasOld = false
        #if DEBUG
        rowsLookedAt += links.count
        #endif
        let rows = links.filter { _, link in
            guard let group = link.group else {
                if link.isOld { hasOld = true }
                return false
            }
            return link.isOld || !changed.isEmpty && (link.isLost || changed.contains(group) || groups[group] == nil)
        }
        guard !rows.isEmpty else { return }
        var hasLeft = false
        for (id, link) in rows.sorted(by: { ($0.value.row?.frame.minY ?? 0) < ($1.value.row?.frame.minY ?? 0) }) {
            guard let group = link.group else { continue }
            // One that is lost was looked for in all groups: from then on only in those that are told of.
            let isLost = link.isLost && !link.isOld
            var hasMoved = false
            // The item of a drop is looked for where it went first: its old group would be looked through to its end.
            let dropped = dropped.flatMap { drop -> (GroupID, Int)? in
                guard drop.item == id, drop.group != group, let there = groups[drop.group] else { return nil }
                return there.items?.index(of: id, near: drop.index, reach: 4).map { (drop.group, $0) }
            }
            if dropped == nil, !isLost || changed.contains(group), let items = groups[group], let count = items.items?.count,
               // Beside the row above it. Else its group may start or end in view.
               let index = items.items?.index(of: id, near: link.index ?? items.found + 1, items.found, or: link.index == nil ? [0, count - 1] : []) {
                link.index = index
                items.found = index
                // The same group in another view of the list, and the row was kept: that view does not evaluate it.
                if link.items !== items {
                    link.enter(group, items)
                    hasMoved = true
                }
            } else if let (next, index) = dropped ?? place(of: id, in: changed.subtracting([group]))
                // A group out of view may still list an item that has left it, so the others come last.
                ?? (isLost ? nil : place(of: id, in: Set(groups.keys).subtracting(changed).subtracting([group]))), let items = groups[next] {
                if isInOtherList(next, than: link) {
                    // The stack there builds a row of its own, and this one is soon gone, as it is.
                    link.isOld = false
                    link.isLost = true
                    continue
                }
                // Into a group that is closed: this row is soon gone too.
                if !isShowingRows(next) {
                    link.isOld = false
                    link.isLost = true
                    continue
                }
                link.index = index
                link.enter(next, items)
                (hasMoved, hasLeft) = (true, true)
            } else {
                // Its new group may be told of later in this update. Or it is deleted, and its row soon gone.
                link.isOld = false
                link.isLost = true
                continue
            }
            link.isOld = false
            link.isLost = false
            guard hasMoved || link.hasMoved, let index = link.index else { continue }
            let now = link.items?.items
            link.lock = { now?.canDrag(index) ?? true }
            guard let content = link.content, let show = link.items?.show else { continue }
            let isShown = show(content, id, index)
            #if DEBUG
            if !isShown { tellOfOtherRow(id) }
            #else
            _ = isShown
            #endif
        }
        if hasLeft { findPlace() }
        for id in pulses.keys { followPulse(of: id) }
    }

    /// Whether a group is seen in another part of the container than a row: SwiftUI takes no row from list to list.
    ///
    /// What a row that came back knows of its place may be from before its list moved: then it is not asked about, and
    /// does not count among the rows of the group. In doubt it is the same list: that
    /// costs one row made once more, and the other way round a row would stay as it was in its old group.
    private func isInOtherList(_ group: GroupID, than row: Link) -> Bool {
        guard !row.hasOldPlace, let here = row.row?.visible else { return false }
        var there = links.values.filter { $0 !== row && !$0.hasOldPlace && $0.row?.group == group }.compactMap(\.row?.visible)
        if let link = spaces[group], !link.hasOldPlace, let visible = link.space?.visible { there.append(visible) }
        return !there.isEmpty && !there.contains { $0.insetBy(dx: 1, dy: 1).intersects(here) }
    }

    private func place(of id: ItemID, in groups: Set<GroupID>) -> (GroupID, Int)? {
        for group in groups { if let index = items(of: group)?.index(of: id, near: heldIndex ?? 0, self.groups[group]?.found ?? 0) { return (group, index) } }
        return nil
    }

    /// Whether the held item is still in the group it was taken from, that group in the list, and the item not locked since.
    private func isHeldThere() -> Bool {
        guard let held, let heldGroup, order.contains(heldGroup), let group = items(of: heldGroup) else { return false }
        // In a group of 10,000 it takes a moment without a guess.
        let guesses = heldIndex == nil ? dimmed.last { $0.row != nil && !$0.hasOldPlace }?.row.map { self.guesses($0, isFirst: true) } : nil
        guard let index = group.index(of: held, near: heldIndex ?? guesses?.first ?? 0, or: guesses ?? []) else { return false }
        heldIndex = index
        return group.canDrag(index)
    }

    /// - Parameter isFirst: whether the row is in the list the item was taken from. If not, it is in the one under the pointer.
    private func guesses(_ row: RowFrame<ItemID, GroupID>, isFirst: Bool) -> [Int] {
        guard let count = items(of: row.group)?.count else { return [] }
        let rows = links.values.compactMap(\.row).map { SpaceFrame(group: $0.group, frame: $0.frame, visible: $0.visible) }
        return PlaceGuess.indexes(
            of: row, among: rows + spaces.values.compactMap(\.space), count: count, groups: { order.ids.map { ($0, shownCount(of: $0)) } },
            at: stage?.edges.depth(of: row.frame.midY, isFirst: isFirst)
        )
    }

    /// The app says whether an item can be dragged. Safe to call while views are updated.
    func allow(_ canDrag: Bool, _ id: ItemID, _ link: Link) {
        link.canDrag = canDrag
        if !canDrag, held == id { Task { letGoIfDeleted() } }
    }

    /// Also if it was locked. Looks through the held item's group if it is gone, so only when that has changed, never on a pointer move.
    ///
    /// Called when the held item's row is taken down, too. From then on no row asks for its lock, so this
    /// listens to what the app looked at to say it.
    func letGoIfDeleted() {
        // Not one that is let go: what is left of that is done as it was let go.
        guard isHolding else { return }
        looks += 1
        let look = looks
        let isThere = withObservationTracking { isHeldThere() } onChange: { [weak self] in
            // Told before the change: a turn later it is made.
            Task { @MainActor in
                // Only the last look counts, so that they never add up.
                guard let self, look == self.looks else { return }
                self.letGoIfDeleted()
            }
        }
        if !isThere { cancel() }
    }

    /// Whether a row that says nothing of its own yet has to be dimmed. It is known from then on, so
    /// that it is not left dimmed when it is never shown.
    func isHeld(_ id: ItemID, _ link: Link) -> Bool {
        guard held == id else { return false }
        // The one that came last is the last of them: it says where the item was last seen.
        if dimmed.last !== link { dimmed.removeAll { $0 === link }; dimmed.append(link) }
        return true
    }

    /// Counts a place that was told in the window from the container, as that is drawn now. Until the container has told
    /// where it is, the place stays as it was told.
    private func countFromContainer(_ link: Link) {
        guard let told = link.inWindow, let row = link.row, let containerPlace else { return }
        link.row = RowFrame(id: row.id, group: row.group, frame: containerPlace.inside(told.frame), visible: told.visible.map(containerPlace.inside))
    }

    private func countFromContainer(_ link: SpaceLink<ItemID, GroupID>) {
        guard let told = link.inWindow, let space = link.space, let containerPlace else { return }
        var new = SpaceFrame(group: space.group, frame: containerPlace.inside(told.frame), visible: told.visible.map(containerPlace.inside))
        (new.content, new.old) = (space.content, space.old)
        link.space = new
    }

    private func countFromContainer(_ link: HeadingLink<GroupID>) {
        guard let told = link.inWindow, let containerPlace else { return }
        link.place = HeadingFrame(frame: containerPlace.inside(told.frame), visible: told.visible.map(containerPlace.inside))
    }

    /// A heading came, went or moved: it may lie over another part of its list now.
    private func headingChanged(_ link: HeadingLink<GroupID>) {
        countFromContainer(link)
        if let group = link.group { knowAgain(group, headings.groups[group]?.rows as? GroupLink<ItemID>) }
        for id in pulses.keys { followPulse(of: id) }
        followHeadingPulse()
        listChanged()
    }

    func appeared(_ id: ItemID, _ link: Link) {
        links[id] = link
        // The container may have moved while the row was out of view, and SwiftUI may tell it nothing now.
        countFromContainer(link)
        if let readyAt = link.readyAt, readyAt != updates { link.isOld = true }
        link.readyAt = nil
        if link.isOld { hasOld = true }
        if let group = link.group { knowAgain(group, link.items) }
        follow()
        // It may have been told where it is before it appeared, and only counts from now on.
        defer { if link.row != nil { listChanged() } }
        guard isHeld(id, link) else { return }
        if link.isDimmed != true { link.isDimmed = true }
    }

    /// - Parameter isInWindow: whether the row is told in the window, and not in the container.
    func placed(_ row: RowFrame<ItemID, GroupID>, _ link: Link, isInWindow: Bool = false) {
        #if DEBUG
        rowsPlaced += 1
        #endif
        link.row = row
        link.inWindow = isInWindow ? row : nil
        countFromContainer(link)
        link.hasOldPlace = false
        rowHeights.add(row.frame.height)
        // Made ready before it is in view: what is told of the groups until it appears it misses.
        if link.readyAt == nil, links[row.id] !== link { link.readyAt = updates }
        if !changed.isEmpty { follow() }
        if !pulses.isEmpty { followPulse(of: row.id) }
        listChanged()
    }

    func disappeared(_ id: ItemID, _ link: Link) {
        // An item that went to another group may have its new row before the old one is gone.
        if links[id] === link { links[id] = nil }
        if !pulses.isEmpty { followPulse(of: id) }
        // It misses what happens until it comes back, also when its list moves in the window.
        link.isOld = true
        link.hasOldPlace = true
        // The link keeps its frame: a row that comes back to the same place is not told of it again.
        // Scrolled away an item is still held. Deleted it is not.
        if held == id { letGoIfDeleted() }
        listChanged()
    }

    /// Rows came, went or moved, also under a pointer that stands still.
    private func listChanged() {
        guard held != nil, isSettled else { return }
        look()
        // Not the pointer but the list may have moved, or be gone, and another one may be there. Rows are told of it
        // before the views are where they belong.
        lookSoon()
    }

    private func look() {
        findPlace()
        stage?.edges.isLocked = !isScrollEnabled
        stage?.edges.listChanged()
    }

    func appeared(_ group: GroupID, _ link: SpaceLink<ItemID, GroupID>) {
        spaces[group] = link
        countFromContainer(link)
        knowAgain(group, link.group)
        if !changed.isEmpty { follow() }
        if link.space != nil { listChanged() }
    }

    func placed(_ space: SpaceFrame<GroupID>, _ link: SpaceLink<ItemID, GroupID>, isInWindow: Bool = false) {
        link.space = held == nil ? space : space.following(link.space)
        link.inWindow = isInWindow ? space : nil
        countFromContainer(link)
        link.hasOldPlace = false
        listChanged()
    }

    func disappeared(_ group: GroupID, _ link: SpaceLink<ItemID, GroupID>) {
        if spaces[group] === link { spaces[group] = nil }
        link.hasOldPlace = true
        if !changed.isEmpty { follow() }
        listChanged()
    }

    /// Whether the list is looked at again soon: many rows may move in one update, and a list may grow more than once.
    @ObservationIgnored private var isLookingSoon = false
    /// Whether the list under the pointer was told to hold more or less than before.
    @ObservationIgnored private var isResized = false

    /// The list under the pointer may be another one, or it holds more or less than before: SwiftUI tells an empty group
    /// where it is before the list knows its new size. Told while views are laid out, so later, and once for all of it.
    private func lookSoon(isResized: Bool = false) {
        guard held != nil else { return }
        if isResized { self.isResized = true }
        guard !isLookingSoon else { return }
        isLookingSoon = true
        Task {
            let isLost = stage?.edges.isLost == true, isResized = self.isResized
            (isLookingSoon, self.isResized) = (false, false)
            // The list has its new size now, so only the last height of an empty group counts.
            let followed = spaces.values.filter { $0.space?.old != nil }
            for link in followed { link.space?.old = nil }
            // The same list as before, as nearly always: nothing is asked of the window.
            guard held != nil, isSettled, isLost || isResized || !followed.isEmpty else { return }
            if isLost { findList() }
            look()
        }
    }

    // MARK: The drag

    /// - Parameters:
    ///   - start: where the button went down.
    ///   - takesPicture: whether the app draws no picture of its own.
    func drag(from start: CGPoint, to point: CGPoint, takesPicture: Bool) {
        // What is left of a drag that was cancelled changes nothing, also while that is still to be carried out.
        guard !isIgnored else { return }
        finishLeft()
        let isFirst = held == nil
        if isFirst { take(at: start, takesPicture: takesPicture) }
        guard held != nil else { return }
        windowCorner = corner ?? windowCorner
        movePointer(to: point)
        // Three movements for three pieces of work, so that no turn has more than one of them.
        if isFirst { settleSoon() } else if !isSettled { settle() } else if heldIndex == nil {
            // Once for each drag: in a group of 10,000 it takes a moment. The drop then finds its neighbors at once.
            _ = isHeldThere()
        }
        followPointer()
    }

    private func movePointer(to point: CGPoint) {
        if pointer != point { pointer = point }
        if let picture, picture.item == nil {
            stage?.movePicture(to: CGPoint(x: point.x - picture.grip.x, y: point.y - picture.grip.y))
        }
    }

    /// Downwards, as the places in the window are.
    private var corner: CGPoint? { stage?.window.map { CGPoint(x: $0.frame.minX, y: -$0.frame.maxY) } }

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
            for link in links.values where link.inWindow != nil {
                countFromContainer(link)
                isCounted = true
            }
            for link in spaces.values where link.inWindow != nil {
                countFromContainer(link)
                isCounted = true
            }
            for link in headings.links.values where link.inWindow != nil {
                countFromContainer(link)
                isCounted = true
            }
        }
        // After the pointer is moved. Some of them may have been told before the container was, and counted from where it
        // stood: the line and a pulse are not left there.
        defer {
            if isCounted {
                for id in pulses.keys { followPulse(of: id) }
                followHeadingPulse()
                listChanged()
            }
        }
        windowCorner = corner ?? lastCorner
        // As if the window had stood still, and the container had gone the way of its corner too.
        let now = place.moved(to: CGPoint(x: place.frame.minX + windowCorner.x - lastCorner.x, y: place.frame.minY + windowCorner.y - lastCorner.y))
        guard isHolding, let new = last?.point(pointer, stayingAsItGoesTo: now),
              // Not by what is left of the sums: then nothing has moved.
              abs(new.x - pointer.x) > 0.001 || abs(new.y - pointer.y) > 0.001
        else { return }
        movePointer(to: new)
        followPointer()
        // Told while views are laid out: the lists and the stage may not be where they belong yet.
        lookSoon()
        // The picture was put on the pixels as the stage stood, so it is put there once more.
        Task { movePointer(to: pointer) }
    }

    private func followPointer() {
        guard held != nil, isSettled else { return }
        findList()
        look()
    }

    private func findList() {
        stage?.edges.follow(pointer, from: pressed, areas: areas)
    }

    /// Where the lists are seen, as their rows and headings say.
    func areas() -> [CGRect] {
        // A list whose groups are all closed has neither rows nor spaces.
        links.values.compactMap(\.row?.visible) + spaces.values.compactMap(\.space?.visible) + headings.places.compactMap(\.visible)
    }

    /// The row is dimmed and the line shown a frame after the picture, so that no turn has the work of
    /// both: with the next movement, or without one when the pointer stands still.
    private func settleSoon() {
        let press = press
        Task {
            try? await Task.sleep(for: .milliseconds(8))
            guard press == self.press, held != nil else { return }
            settle()
            followPointer()
        }
    }

    private func settle() {
        guard !isSettled, !isLeft else { return }
        isSettled = true
        for link in dimmed { link.isDimmed = true }
        #if DEBUG
        tellIfHeadless()
        #endif
    }

    /// The row under a press in a margin of its list: it is seen there, but does not say so. The window is asked for the
    /// list only when a row lies under the press, and that list is then the one of the drag.
    private func inMargin(_ start: CGPoint) -> (key: ItemID, value: Link)? {
        let under = links.filter { $0.value.row?.frame.contains(start) == true }
        guard !under.isEmpty, let edges = stage?.edges else { return nil }
        // A list is found only where it is on top: not under a toolbar or a bar.
        edges.start(at: start, areas: areas)
        // In a margin at the side lies no row.
        return under.first { $0.value.row?.visible.map { start.x >= $0.minX && start.x < $0.maxX && edges.isList(of: $0) } == true }
    }

    /// All that is seen of a row: also what lies in a margin of its list, where the row does not say so. A press that
    /// takes the row is in it.
    private func allSeen(of row: RowFrame<ItemID, GroupID>, pressedAt start: CGPoint) -> CGRect {
        // Nearly every press: the row lies between the margins, and the window is not asked.
        guard let visible = row.visible, row.frame.minY < visible.minY - 0.5 || row.frame.maxY > visible.maxY + 0.5, let edges = stage?.edges
        else { return row.seen }
        let areas = areas()
        edges.start(at: start) { areas }
        return edges.part(of: row.frame, around: start, in: visible, areas: areas) ?? row.seen
    }

    /// Whether a press is on a heading, also on one that is seen in a margin of its list. What lies under it is not
    /// taken. A click or a button in it works as before: the library only takes nothing there.
    private func isHeading(at point: CGPoint) -> Bool {
        headings.places.contains { heading in
            guard heading.frame.contains(point) else { return false }
            // Beside the part without margins only a heading of the list that is on top there counts.
            guard let visible = heading.visible, !visible.contains(point), let edges = stage?.edges else { return true }
            edges.start(at: point, areas: areas)
            return edges.isList(of: visible)
        }
    }

    private func take(at start: CGPoint, takesPicture: Bool) {
        // A press that comes before the last release is all done.
        leftToDo?.run()
        press += 1
        guard bounds?.contains(start) ?? true, stage?.otherButtons.isAnyDown != true, !isHeading(at: start),
              let (id, link) = links.first(where: { $0.value.row?.isUnder(start) == true }) ?? inMargin(start), let row = link.row,
              order.contains(row.group), link.canBeTaken(at: start)
        else {
            // A press that takes nothing leaves nothing of a list that was looked for.
            stage?.edges.stop()
            return isIgnored = true
        }
        #if DEBUG
        tellIfShared(row: id)
        #endif
        let all = allSeen(of: row, pressedAt: start)
        // Without what a heading lies over, which would be in the picture.
        let seen = row.visible.map { HeadingCover.part(of: all, around: start.y, of: $0, without: headings.places) } ?? all
        if takesPicture, let stage {
            let area = stage.onPixels(seen)
            if let image = stage.picture(of: area) { stage.show(image, at: area) }
        }
        let group = items(of: row.group)
        if !takesPicture {
            stage?.edges.start(at: start, areas: areas)
            let guesses = guesses(row, isFirst: true)
            heldIndex = group?.index(of: id, near: guesses.first ?? 0, or: guesses)
        }
        picture = HeldPicture(
            item: heldIndex.flatMap { group?.item($0) },
            size: seen.size, grip: CGPoint(x: start.x - seen.minX, y: start.y - seen.minY)
        )
        held = id
        pressed = start
        heldGroup = row.group
        dimmed = [link]
        let press = press
        stage?.watchForCancel { [weak self] in if self?.press == press { self?.cancel() } }
    }

    /// `nil` too over a group the app did not name, or that refuses the held item: it takes no item, and the
    /// ones beside it don't take it instead.
    private var target: Target? {
        let edges = stage?.edges, size = edges?.contentSize
        let target = ownPlace() ?? Target.find(
            at: edges?.inList(pointer) ?? pointer, in: bounds, list: edges?.seenList, rows: links.values.compactMap(\.row),
            spaces: spaces.values.compactMap(\.space).map { $0.holding(size) }, headings: headings.places, taking: takingHeadings()
        )
        return target.flatMap { order.contains($0.group) && takesHeld($0.group) ? $0 : nil }
    }

    /// In a margin of its list the pointer means the held item's own row when no other row of the list is nearer to it, so
    /// that an item that is let go where it was taken stays there, also from the space beside its row. The line is then at
    /// that row, in the margin too, but not on a bar that the list makes room for. Nearer to another row, or to an
    /// empty group, it is as at the edge of the rows between the margins.
    private func ownPlace() -> Target? {
        guard let held, let row = links[held]?.row, let area = row.visible, !area.contains(pointer),
              bounds?.contains(pointer) ?? true, let edges = stage?.edges, edges.isList(of: area), let seen = edges.seenList, seen.contains(pointer),
              !isHeading(at: pointer)
        else { return nil }
        let list = links.values.compactMap(\.row).filter { $0.visible == area }
        func distance(to frame: CGRect) -> CGFloat { max(frame.minY - pointer.y, pointer.y - frame.maxY, 0) }
        let own = distance(to: row.frame), empty = spaces.values.compactMap(\.space).filter { $0.visible == area }
        let taking = takingHeadings().filter { $0.heading.visible == area }
        guard (list.map(\.frame) + empty.map(\.frame) + taking.map(\.heading.frame)).allSatisfy({ distance(to: $0) >= own }) else { return nil }
        // With all that is seen of the list, so that the line is not held back at the margin. Never under a heading: below
        // the ones at the upper edge, or above them for a row that is seen only there, in the margin.
        let below = HeadingCover.cut(seen, of: area, under: headings.places)
        let isAbove = pointer.y < area.minY && row.frame.maxY <= below.minY
        let open = isAbove ? HeadingCover.part(of: seen, around: pointer.y, of: area, without: headings.places) : below
        return .beside(Place(beside: RowFrame(id: row.id, group: row.group, frame: row.frame, visible: open), at: pointer, in: list))
    }

    /// Within its own group an item can always be moved.
    private func takesHeld(_ group: GroupID) -> Bool {
        if group == heldGroup { return true }
        if let answer = answers[group] { return answer }
        guard let known = items(of: group) else { return false }
        guard let canTake = known.canTake else { return true }
        // Gone: it is let go soon, and there is nothing to ask about.
        guard isHeldThere(), let heldGroup, let heldIndex, let item = items(of: heldGroup)?.item(heldIndex) else { return false }
        let answer = canTake(item)
        answers[group] = answer
        return answer
    }

    /// Whether the drag is over, and what that does is still to be done, see `drop`.
    private var isLeft: Bool { held != nil && leftToDo?.act != nil }

    /// Whether an item is held by a drag that goes on.
    var isHolding: Bool { held != nil && !isLeft }

    private func finishLeft() {
        if isLeft { leftToDo?.run() }
    }

    func findPlace() {
        guard held != nil, isSettled else { return }
        let new = target
        if line != new?.line { line = new?.line }
        var painted = new?.area
        if case .heading(let group, _) = new, !headings.group(group).settings.takesDrop { painted = nil }
        if area != painted { area = painted }
        aim(at: new)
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
        defer { isIgnored = false }
        stage?.lookForCancel()
        // One that is over already is not dropped as well.
        guard let held, !isLeft else { return }
        pointer = point
        findList()
        let target = target
        #if DEBUG
        if case .emptyGroup(let group, _) = target { tellIfShared(space: group) }
        #endif
        let isThere = isHeldThere(), made = target.flatMap { told(held, at: $0) }
        var landing: Landing?, old: OldPlace?
        // Also when nothing is moved: what closes must not take the list from where it is.
        let stands = takeStands(dropOn: made != nil && isThere ? target : nil)
        if let target, made != nil, isThere {
            old = oldPlace()
            // Before the update of the drop: it reads the rows as they stand. Not before `isHeldThere` and `told`: they
            // look for the item and for the row at its place, see `isFromAbove`.
            landing = self.landing(of: held, at: target)
        }
        let isLater = stands?.opened.isEmpty == false
        let carryOut = { [self] in
            if stands != nil || made != nil && isThere { land() }
            if made != nil, isThere {
                // It leaves the place that one shows.
                endPulse(of: held)
                endHeadingPulse()
            }
            // What is left to do after the move, by whoever comes first: what is queued here, or what runs right before the frame.
            let after = Once()
            // Queued ahead of what the app queues in its move, and the main queue is first in, first out: so the list is looked
            // at first, and the app's own scroll has the last word.
            if landing != nil || stands != nil {
                DispatchQueue.main.async { [weak self] in
                    guard let self, after.act != nil else { return }
                    stage?.window?.contentView?.layoutSubtreeIfNeeded()
                    // Not there yet: the app may change its data later in this turn.
                    guard isMoved(held, landing, made) else { return }
                    after.run()
                }
            }
            var still = Transaction(animation: nil)
            still.disablesAnimations = true
            withTransaction(still) {
                clear()
                guard let made, isThere else { return }
                dropped = (held, made.group, groups[made.group]?.found ?? 0)
                move(made)
            }
            guard let made, isThere else {
                if let stands { _ = putBack(stands) }
                return
            }
            let hasPulse = showsPulse
            after.act = { [weak self] in
                // A drop on a heading where nothing closes leaves the list where it is, as any drop does.
                if let stands, self?.putBack(stands) == true || stands.isOnHeading {
                    self?.showDrop(of: held, in: made.group, stands)
                } else if let landing {
                    self?.show(landing)
                }
                self?.dropped = nil
                // Not before the list was scrolled: that moves the row.
                guard hasPulse, let self else { return }
                let stand = landing?.stand ?? stands?.drop
                if isShowingRows(made.group) {
                    pulseSoon(around: held, from: old, since: release, in: stand)
                } else {
                    pulseHeading(of: made.group, holding: held, from: old, since: release, in: stand)
                }
            }
            if stands != nil { leftToDo = after }
            // Closed and laid out in this go, so that the system can only draw the list as it then stands.
            if isLater, let stands {
                _ = putBack(stands)
                if isMoved(held, landing, made) { return after.run() }
                // Behind what the app has queued in its move, and then as for any drop.
                DispatchQueue.main.async { [weak self] in
                    guard let self, after.act != nil else { return }
                    stage?.window?.contentView?.layoutSubtreeIfNeeded()
                    if isMoved(held, landing, made) { after.run() } else { beforeDrawing { after.run() } }
                }
                return
            }
            beforeDrawing { after.run() }
        }
        if isLater { leave(carryOut) } else { carryOut() }
    }

    /// Whether the data says what the app's move was to make of it.
    private func isMoved(_ item: ItemID, _ landing: Landing?, _ made: Move?) -> Bool {
        if let landing { return indexNow(landing) != nil }
        guard let made else { return true }
        return items(of: made.group)?.index(of: item, near: items(of: made.group)?.count ?? 0, 0) != nil
    }

    /// Keeps what ends the drag for right after this, outside the update that is running: until then nothing changes.
    private func leave(_ carryOut: @escaping () -> Void) {
        isSettled = false
        stage?.stopWatching()
        stage?.edges.stop()
        stopCounting()
        let left = Once()
        left.act = carryOut
        leftToDo = left
        // Whoever comes first. Both hold the drag, so that it is carried out when the container is gone too. The queued
        // one is for a drag that SwiftUI ends while it is about to draw, as with `.disabled`: what is added before the
        // frame then waits for the next event.
        beforeDrawing { left.run() }
        DispatchQueue.main.async { left.run() }
    }

    /// Where the held item was in its group right before the release, with those beside it.
    struct OldPlace {
        let group: GroupID
        let index: Int
        /// The item before it, the item, and the one after it.
        let ids: [ItemID?]
    }

    /// Only right after `isHeldThere`, which leaves where the item is.
    private func oldPlace() -> OldPlace? {
        guard let heldGroup, let heldIndex else { return nil }
        return ids(around: heldIndex, in: heldGroup).map { OldPlace(group: heldGroup, index: heldIndex, ids: $0) }
    }

    func ids(around index: Int, in group: GroupID) -> [ItemID?]? {
        guard let items = items(of: group), index < items.count else { return nil }
        return (index - 1...index + 1).map { $0 >= 0 && $0 < items.count ? items.id($0) : nil }
    }

    /// Whether the app has left the item where it was. Nothing is looked for: the same three items are there, or not. So
    /// when the app refuses a move and adds or deletes an item above it or beside it in the same update, it counts as moved.
    private func isStill(_ item: ItemID, at old: OldPlace) -> Bool {
        // A group out of view may still list an item that has left it, so its row has to be in that group too.
        links[item]?.group == old.group && ids(around: old.index, in: old.group) == old.ids
    }

    /// A frame later: the new order is not to wait for it. It is over in time all the same.
    /// - Parameter old: where the item was. Still there it has no pulse: the app has refused the move.
    private func pulseSoon(around item: ItemID, from old: OldPlace?, since release: CFTimeInterval, in stand: EdgeScroller.Stand?) {
        Task {
            try? await Task.sleep(for: .milliseconds(8))
            if let old, isStill(item, at: old) { return }
            pulse(around: item, since: release, in: stand)
        }
    }

    /// - Parameter stand: the list of the drop, if it is known.
    func pulse(around item: ItemID, since release: CFTimeInterval, in stand: EdgeScroller.Stand? = nil) {
        // One that is lost is the old row of an item whose new one is out of sight.
        guard let link = links[item], !link.isLost, let row = link.row else { return }
        // An item can be dropped into a margin, and is seen there too.
        let margins = row.visible.flatMap { area in
            stand.flatMap { stage?.edges.margins(for: area, in: $0, across: row.frame, areas: areas()) }
        } ?? EdgeScroller.Margins()
        let area = row.visible.map { pulseArea(of: $0, margins: margins) }
        guard !(area.map(row.frame.intersection) ?? row.frame).isEmpty else { return }
        endPulse(of: item)
        let band = stage?.pulse(around: row.frame, in: area ?? bounds, since: release) { [weak self] band in
            // By then there may be another one of the same item.
            if self?.pulses[item]?.band === band { self?.pulses[item] = nil }
        }
        if let band { pulses[item] = (band, link, row, margins) }
    }

    /// Where a pulse around a row may be seen: not over a heading at the upper edge of the list.
    private func pulseArea(of visible: CGRect, margins: EdgeScroller.Margins) -> CGRect {
        HeadingCover.cut(margins.around(visible), of: visible, under: headings.places)
    }

    /// A pulse goes with its row: the list may scroll, or another item come in above. It is taken away when the row is
    /// gone, has another size, or is in another group.
    private func followPulse(of item: ItemID) {
        guard let (band, link, last, margins) = pulses[item] else { return }
        guard links[item] === link, !link.isLost, let row = link.row, row.group == last.group,
              abs(row.frame.width - last.frame.width) < 0.5, abs(row.frame.height - last.frame.height) < 0.5
        else { return endPulse(of: item) }
        // Also when the row stands: a heading may have come over it.
        guard let area = row.visible.map({ pulseArea(of: $0, margins: margins) }) ?? bounds ?? stage?.bounds else { return }
        band.follow(row.frame, in: area)
        // With the size it started with, so that many small changes add up.
        pulses[item]?.row = RowFrame(id: item, group: row.group, frame: CGRect(origin: row.frame.origin, size: last.frame.size), visible: row.visible)
    }

    private func endPulse(of item: ItemID) {
        pulses.removeValue(forKey: item)?.band.end()
    }

    private func told(_ held: ItemID, at target: Target) -> Move? {
        switch target {
        case .beside(let place): told(held, at: place)
        case .emptyGroup(let group, _): Move(item: held, group: group, before: nil)
        // In its own group it is at the place already, as far as a heading says.
        case .heading(let group, _):
            group == heldGroup || !headings.group(group).settings.takesDrop ? nil : Move(item: held, group: group, before: nil, isOnHeading: true)
        }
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
        var act: (() -> Void)?
        func run() {
            let act = act
            self.act = nil
            act?()
        }
    }

    /// A drop, as it is known right before the release.
    private struct Landing {
        let item: ItemID
        let target: Target
        let stand: EdgeScroller.Stand
        /// The edge of the row at the place, or the start of the empty group. It may be out of sight.
        let line: CGFloat
        /// Of the item's row.
        let height: CGFloat
        /// Between two rows.
        let space: CGFloat
        /// Whether the item comes from above its place, and not from below it. `nil`: in another list.
        let isFromAbove: Bool?
        /// The other rows that were seen in the list, with where each started. None in another list.
        let seen: [ItemID: CGFloat]
        /// The group the item was in, all groups in their order, and how many items those had that tell whether the app
        /// changed more than the drop: these two of the drop and those with rows that were built. None in another list.
        let from: GroupID
        let order: [GroupID]
        let counts: [GroupID: Int]
        /// Which end of all it holds the list stood at.
        let end: Int?
        /// Whether rows have differed in height, see `rowHeights`: only then is a list that has lost its place searched.
        let isUneven: Bool
    }

    private func landing(of item: ItemID, at target: Target) -> Landing? {
        // On a heading there is no row that says where the item would be.
        if case .heading = target { return nil }
        // The last row it had: that one may be gone by now.
        guard let stand = stage?.edges.stand, let own = dimmed.last(where: { $0.row != nil })?.row?.frame, let from = heldGroup else { return nil }
        let isFromAbove = stage?.edges.isInFirstList == true ? isFromAbove(target) : nil
        var counts: [GroupID: Int] = [:]
        if isFromAbove != nil {
            for group in links.values.compactMap(\.row?.group) + [from, target.group] where counts[group] == nil { counts[group] = items(of: group)?.count }
        }
        #if DEBUG
        groupsCounted = counts.count
        #endif
        let end = stage?.edges.end(of: stand)
        // The built rows of one list, by where they say it is seen: those of another one stay where they are.
        func rows(in visible: CGRect?) -> [RowFrame<ItemID, GroupID>] {
            guard let visible else { return [] }
            return links.values.compactMap(\.row).filter { row in
                row.visible.map { abs($0.minX - visible.minX) < 1 && abs($0.minY - visible.minY) < 1 } ?? false
            }
        }
        func seen(_ rows: [RowFrame<ItemID, GroupID>]) -> [ItemID: CGFloat] {
            guard isFromAbove != nil else { return [:] }
            let others = rows.lazy.filter { $0.id != item && !$0.seen.isEmpty }.map { ($0.id, $0.frame.minY) }
            return Dictionary(others) { first, _ in first }
        }
        // Between two rows of a group, one right after the other.
        func space(_ rows: [RowFrame<ItemID, GroupID>]) -> CGFloat {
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
            return spaces[target.group]?.space.map {
                let rows = rows(in: $0.visible)
                return Landing(
                    item: item, target: target, stand: stand, line: $0.frame.minY, height: own.height, space: space(rows), isFromAbove: isFromAbove,
                    seen: seen(rows), from: from, order: order.ids, counts: counts, end: end, isUneven: rowHeights.isUneven
                )
            }
        }
        guard let beside = links[place.row]?.row else { return nil }
        let rows = rows(in: beside.visible)
        return Landing(
            item: item, target: target, stand: stand, line: place.isAfter ? beside.frame.maxY : beside.frame.minY,
            height: own.height, space: space(rows), isFromAbove: isFromAbove, seen: seen(rows),
            from: from, order: order.ids, counts: counts, end: end, isUneven: rowHeights.isUneven
        )
    }

    /// By the order, not by where the item's row was last seen: one that is taken down as the app scrolls far in one
    /// step says nothing of it. Only right after `isHeldThere` and `told`, which leave where both were found.
    private func isFromAbove(_ target: Target) -> Bool {
        LandingScroll.isFromAbove(
            item: (heldGroup.flatMap(order.ids.firstIndex) ?? 0, heldIndex ?? 0),
            place: (order.ids.firstIndex(of: target.group) ?? 0, groups[target.group]?.found ?? 0)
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
    private func show(_ landing: Landing) {
        guard let stage, let content = stage.window?.contentView else { return }
        content.layoutSubtreeIfNeeded()
        func now() -> CGRect? { links[landing.item]?.row?.frame ?? guessedRow(landing) }
        // The app may have put the item somewhere else, or have left it where it was.
        guard let index = indexNow(landing) else { return }
        // In a list that stands the row of the place is still built, or the item.
        var wasLost = false
        // Among rows of one height SwiftUI does not lose it, so there a list that shows another part was scrolled by the app.
        if case .beside(let place) = landing.target, landing.isFromAbove != nil, landing.isUneven, links[place.row]?.row == nil, links[landing.item]?.row == nil,
           // One that went to its start or end as the move was made is taken for sent there by the app. A jump near the end
           // of a list can end there too, and is then left.
           stage.edges.end(of: landing.stand).map({ $0 == landing.end }) ?? true, isAllMoved(landing) {
            guard bringBack(landing, to: place, index: index, in: stage, content) else { return }
            wasLost = true
        }
        guard var row = now() else { return }
        guard let isFromAbove = landing.isFromAbove else {
            stage.edges.show(row, in: landing.stand)
            // It may not have been built until now. Both in this turn: only where the list stands after them is drawn.
            content.layoutSubtreeIfNeeded()
            if let row = links[landing.item]?.row?.frame { stage.edges.show(row, in: landing.stand) }
            return
        }
        let before = landing.stand.offset
        // A list that was searched goes right to where it stood.
        if !wasLost { stage.edges.show(row, height: landing.height, in: landing.stand, isDown: isFromAbove, line: landing.line) }
        let scrolled = landing.stand.offset - before
        if scrolled != 0 {
            content.layoutSubtreeIfNeeded()
            guard let next = now() else { return }
            row = next
        }
        // As the rows would have shifted without that step.
        let hasJumped = wasLost || LandingScroll.hasJumped(
            line: landing.line, visible: HeadingCover.cut(landing.stand.visible, of: landing.stand.visible, under: headings.places), space: landing.space, moved: before - landing.stand.start,
            shifts: landing.seen.lazy.compactMap { id, y in self.links[id]?.row.map { $0.frame.minY + scrolled - y } },
            of: landing.seen.count, left: landing.height + landing.space, came: row.height + landing.space,
            isAllMoved: isAllMoved(landing)
        )
        var isAfter = false
        if case .beside(let place) = landing.target { isAfter = place.isAfter }
        let stood = LandingScroll.stood(line: landing.line, height: landing.height, space: landing.space, isAfter: isAfter, isFromAbove: isFromAbove)
        guard stage.edges.show(row, place: hasJumped ? stood : nil, in: landing.stand) else { return }
        // Once more: the row may not have been built until now, or be of another height than it was said to be.
        content.layoutSubtreeIfNeeded()
        if let row = links[landing.item]?.row?.frame { stage.edges.show(row, place: nil, in: landing.stand) }
    }

    /// Where the item is in its group now. `nil`: not right beside the row of its place, or not first in an empty group.
    private func indexNow(_ landing: Landing) -> Int? {
        guard let group = items(of: landing.target.group) else { return nil }
        guard case .beside(let place) = landing.target else { return group.count > 0 && group.id(0) == landing.item ? 0 : nil }
        guard let index = group.index(of: place.row, near: dropped?.index ?? 0, groups[place.group]?.found ?? 0) else { return nil }
        let own = place.isAfter ? index + 1 : index - 1
        return own >= 0 && own < group.count && group.id(own) == landing.item ? own : nil
    }

    /// Whether the app changed no more than the drop does, as far as the counts of the groups tell: then a row that was
    /// seen stands in a list that stands, or has gone by the height of the item. Not so in an empty group, or beside one
    /// that is left empty: what it shows then has a height of its own.
    private func isAllMoved(_ landing: Landing) -> Bool {
        guard case .beside(let place) = landing.target, order.ids == landing.order else { return false }
        var counts = landing.counts
        counts[landing.from, default: 0] -= 1
        counts[place.group, default: 0] += 1
        return counts[landing.from] != 0 && counts.allSatisfy { items(of: $0.key)?.count == $0.value }
    }

    /// Scrolls a list that has lost its place until the item or the row of its place is built again, all in this turn:
    /// nothing of it is drawn but where it ends. See ``FarStep``.
    ///
    /// Looking takes at most ``FarStep/longest``. After giving up, the way back to a row SwiftUI showed has that limit of
    /// its own, so the turn of such a drop can be blocked about twice as long.
    /// - Parameters:
    ///   - index: of the item in its group, now.
    /// - Returns: whether one of the two is built. `false`: not in time, and the list shows what SwiftUI showed.
    private func bringBack(_ landing: Landing, to place: Place, index: Int, in stage: StageView, _ content: NSView) -> Bool {
        // As the list is seen now, which its rows say too: the app may have shown a bar in its move.
        guard let visible = stage.edges.area(of: landing.stand) else { return false }
        // Where each group starts in the whole list: SwiftUI has built all groups above what it has shown.
        var starts: [GroupID: Int] = [:], before = 0
        for id in order.ids {
            starts[id] = before
            before += shownCount(of: id) ?? 0
        }
        let count = PlaceGuess.total(order.ids.map { shownCount(of: $0) })
        /// The rows of the list that are in view, from the upper one.
        func shown() -> [(id: ItemID, link: Link, row: RowFrame<ItemID, GroupID>)] {
            links.compactMap { id, link -> (id: ItemID, link: Link, row: RowFrame<ItemID, GroupID>)? in
                guard let row = link.row, !link.hasOldPlace, LandingScroll.isSameList(row.visible, visible), !row.seen.isEmpty else { return nil }
                return (id, link, row)
            }.sorted { $0.row.frame.minY < $1.row.frame.minY }
        }
        /// The row in view that is nearest to a place in the whole list.
        func nearest(to wanted: Int) -> (place: Int, frame: CGRect)? {
            var best: (place: Int, frame: CGRect)?, last: Int?
            for one in shown() {
                // Beside the row above it, so only the first one is far to look for.
                guard let group = items(of: one.row.group),
                      let index = group.index(of: one.id, near: last ?? one.link.index ?? index, groups[one.row.group]?.found ?? 0)
                else { continue }
                last = index
                let at = (starts[one.row.group] ?? 0) + index
                if best.map({ abs(at - wanted) < abs($0.place - wanted) }) ?? true { best = (at, one.row.frame) }
            }
            return best
        }
        // What SwiftUI shows now, to put it back if the place is not found.
        let left = landing.stand.offset, seen = shown().map { (id: $0.id, group: $0.row.group, minY: $0.row.frame.minY) }
        #if DEBUG
        shownAsLost = Dictionary(shown().map { ($0.id, $0.row.frame) }) { first, _ in first }
        #endif
        let anchor = seen.first.flatMap { one in
            items(of: one.group)?.index(of: one.id, near: index, groups[one.group]?.found ?? 0).map { (id: one.id, place: (starts[one.group] ?? 0) + $0, minY: one.minY) }
        }
        if go(
            to: (starts[place.group] ?? 0) + index, of: count, steps: searchSteps, in: landing.stand, seenAt: visible, stage, content, nearest: nearest(to:),
            until: { links[place.row]?.row != nil || links[landing.item]?.row != nil }
        ) { return true }
        #if DEBUG
        givenUp += 1
        #endif
        stage.edges.scroll(landing.stand, by: left - landing.stand.offset)
        content.layoutSubtreeIfNeeded()
        // SwiftUI may show other rows at the same offset by now: then back to one that was seen.
        guard let anchor, !seen.allSatisfy({ one in links[one.id]?.row.map { abs($0.frame.minY - one.minY) <= 1 } ?? false }) else { return false }
        #if DEBUG
        wentBack += 1
        #endif
        if go(to: anchor.place, of: count, steps: .max, in: landing.stand, seenAt: visible, stage, content, nearest: nearest(to:), until: { links[anchor.id]?.row != nil }) {
            // Twice: the rows built by the first may move it.
            for _ in 0..<2 {
                guard let row = links[anchor.id]?.row?.frame else { break }
                stage.edges.scroll(landing.stand, by: row.minY - anchor.minY)
                content.layoutSubtreeIfNeeded()
            }
        } else {
            stage.edges.scroll(landing.stand, by: left - landing.stand.offset)
            content.layoutSubtreeIfNeeded()
        }
        return false
    }

    /// Scrolls a list toward a place in the whole of it, until what is looked for is there. All in this turn. See ``FarStep``.
    /// - Parameters:
    ///   - wanted: the place, counted from the start of the list.
    ///   - count: how many places the whole list has.
    ///   - visible: where the list is seen.
    ///   - nearest: what is built and in view, nearest to a place: its own place, and where it is.
    /// - Returns: whether it is there. `false`: the rule said to stop.
    func go(
        to wanted: Int, of count: Int, steps: Int, in stand: EdgeScroller.Stand, seenAt visible: CGRect, _ stage: StageView, _ content: NSView,
        nearest: (Int) -> (place: Int, frame: CGRect)?, until isThere: () -> Bool
    ) -> Bool {
        let began = CACurrentMediaTime()
        let isDown = CGFloat(wanted) / CGFloat(max(count, 1)) * stage.edges.height(of: stand) > stand.offset + visible.height / 2
        var step = FarStep(isDown: isDown, time: searchTime, steps: steps), moved = true
        while !isThere() {
            let near = nearest(wanted)
            let way: CGFloat
            switch step.next(rows: near.map { wanted - $0.place }, moved: moved, seconds: CACurrentMediaTime() - began) {
            case .far(let rows):
                way = rows * stage.edges.height(of: stand) / CGFloat(max(count, 1))
            case .byViews(let isDown):
                way = near.map { isDown ? $0.frame.maxY - visible.minY - 1 : $0.frame.minY - visible.maxY + 1 } ?? 0
            case .onward(let isDown):
                way = (isDown ? 0.75 : -0.75) * visible.height
            case .stop:
                return false
            }
            let offset = stand.offset
            // Far up in one step SwiftUI may walk the rows in between, one by one, as it changes its guess of their
            // heights. When it comes from the start of the list it does so far less.
            if way < -visible.height {
                stage.edges.scroll(stand, by: -offset)
                content.layoutSubtreeIfNeeded()
                stage.edges.scroll(stand, by: offset + way - stand.offset)
            } else {
                stage.edges.scroll(stand, by: way)
            }
            moved = abs(stand.offset - offset) >= 1
            content.layoutSubtreeIfNeeded()
            #if DEBUG
            stepsBack += 1
            #endif
        }
        return true
    }

    /// Where the item's row is when it is not built, but right beside the row at its place. In another list its height
    /// may be another one, where its text wraps: there only a point of it, enough to have it built.
    ///
    /// In a group that was empty it starts where that space did. Only its height and how far down it is count there.
    private func guessedRow(_ landing: Landing) -> CGRect? {
        let height = landing.isFromAbove == nil ? 1 : landing.height
        guard case .beside(let place) = landing.target else {
            return landing.isFromAbove.map {
                let y = LandingScroll.stood(line: landing.line, height: height, space: landing.space, isAfter: false, isFromAbove: $0)
                return CGRect(x: 0, y: y, width: 0, height: height)
            }
        }
        guard let beside = links[place.row]?.row?.frame else { return nil }
        let y = place.isAfter ? beside.maxY + landing.space : beside.minY - landing.space - height
        return CGRect(x: beside.minX, y: y, width: beside.width, height: height)
    }

    /// - Returns: `nil` when nothing would change, or when the row of the place is not in its group any more.
    private func told(_ held: ItemID, at place: Place) -> Move? {
        // A row on screen is near the held item, unless the list was scrolled far.
        guard let link = groups[place.group], let group = link.items,
              let index = group.index(of: place.row, near: heldIndex ?? 0, or: links[place.row]?.row.map { guesses($0, isFirst: false) } ?? [])
        else {
            #if DEBUG
            tellIfShared(row: place.row)
            #endif
            return nil
        }
        // The rows that follow their items next are beside these two.
        if let heldGroup, let heldIndex { groups[heldGroup]?.found = heldIndex }
        link.found = index
        return place.move(of: held, last: index > 0 ? group.id(index - 1) : nil, next: index + 1 < group.count ? group.id(index + 1) : nil)
    }

    /// An app that animates its move starts an update of its own, which nothing here is part of. So the
    /// container turns animations off for every update until the main thread has drawn and sleeps.
    private func land() {
        isLanding = true
        let sleeps = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, .max) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.isLanding = false }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), sleeps, .commonModes)
    }

    /// Lets go of the item with no move, also while the app animates something, such as a sheet that opens.
    /// What is left of the same drag does nothing.
    func cancel() {
        // A drag that was let go is not cancelled after all.
        finishLeft()
        guard held != nil else { return }
        isIgnored = true
        let stands = takeStands(dropOn: nil)
        let carryOut = { [self] in
            if stands != nil { land() }
            var still = Transaction(animation: nil)
            still.disablesAnimations = true
            withTransaction(still) { clear() }
            if let stands { _ = putBack(stands) }
        }
        // As in `drop`.
        if stands != nil { leave(carryOut) } else { carryOut() }
    }

    /// The drag is over, also when no release was ever told.
    /// - Parameter press: which one ended. A later one goes on.
    func ended(press: Int) {
        guard press == self.press else { return }
        cancel()
        isIgnored = false
    }

    private func clear() {
        held = nil
        heldGroup = nil
        heldIndex = nil
        answers = [:]
        isSettled = false
        picture = nil
        stage?.hidePicture()
        stage?.stopWatching()
        stage?.edges.stop()
        line = nil
        area = nil
        closeAll()
        for link in dimmed where link.isDimmed != false { link.isDimmed = false }
        dimmed = []
    }
}
