import AppKit
import Observation
import SwiftUI

/// Whether a view of the app reads anything of the drag: only then is it told.
final class DragReading {
    private(set) var isRead = false
    /// Whether a view in a row reads: only then are rows told.
    private(set) var isRowRead = false
    /// Told when a view reads for the first time what it had not read, or comes back.
    var didReadMore: (() -> Void)?

    func noteRowRead() {
        isRowRead = true
        noteRead()
    }

    func noteRead() {
        isRead = true
        didReadMore?()
    }
}

/// What the heading, the readers and the rows of one group are told of the drag. Only what changes is written, so only
/// those that read it are evaluated.
@Observable final class GroupDragStatus {
    // Read by the views of the app, and written at most once a frame.
    private(set) var isGroupTargeted = false
    private(set) var acceptsHeldItemAsGroup = false
    private(set) var isHeadingTargeted = false
    private(set) var acceptsHeldItemByHeading = false
    /// Written in the turn that opens or closes the group.
    var isOpenedByDrag = false
    /// Whether a view has read one of the four values, and one of the two that say whether the item is taken.
    @ObservationIgnored private(set) var isRead = false
    @ObservationIgnored private(set) var isAcceptanceRead = false
    /// A value was set and then taken back in this drag: an animation of the app may still fade it out.
    @ObservationIgnored private(set) var hasTakenBack = false
    @ObservationIgnored private let reading: DragReading
    /// What is said around its heading.
    @ObservationIgnored var settings = HeadingSettings()
    /// The look where its heading stands. `nil`: the default.
    @ObservationIgnored var look: ReorderLook?
    /// Whether it ever had a heading.
    @ObservationIgnored var hasHeading = false
    /// The `GroupRecord` of its `LazyReorderForEach`, which has no row to tell of it while the group is closed.
    @ObservationIgnored weak var groupRecord: AnyObject?

    init(reading: DragReading) { self.reading = reading }

    /// A view of the app reads a value. Safe to call while views are updated.
    func noteRead(ofAcceptance: Bool) {
        guard !isRead || ofAcceptance && !isAcceptanceRead else { return }
        isRead = true
        if ofAcceptance { isAcceptanceRead = true }
        reading.noteRead()
    }

    /// Whether any of the four values is set, or was in this drag.
    var isTold: Bool { hasTakenBack || isGroupTargeted || acceptsHeldItemAsGroup || isHeadingTargeted || acceptsHeldItemByHeading }

    /// What the views read from now on. `nil`: as it was.
    func tell(isGroupTargeted: Bool, acceptsHeldItemAsGroup: Bool?, isHeadingTargeted: Bool, acceptsHeldItemByHeading: Bool?) {
        set(\.isGroupTargeted, to: isGroupTargeted)
        if let acceptsHeldItemAsGroup { set(\.acceptsHeldItemAsGroup, to: acceptsHeldItemAsGroup) }
        set(\.isHeadingTargeted, to: isHeadingTargeted)
        if let acceptsHeldItemByHeading { set(\.acceptsHeldItemByHeading, to: acceptsHeldItemByHeading) }
    }

    /// The drag is over: nothing is set.
    func takeBack() {
        tell(isGroupTargeted: false, acceptsHeldItemAsGroup: false, isHeadingTargeted: false, acceptsHeldItemByHeading: false)
        hasTakenBack = false
    }

    private func set(_ value: ReferenceWritableKeyPath<GroupDragStatus, Bool>, to new: Bool) {
        guard self[keyPath: value] != new else { return }
        if !new { hasTakenBack = true }
        self[keyPath: value] = new
    }
}

/// Groups that are closed or empty and take an item by their heading.
extension DragState {
    /// A group that the held item has opened.
    struct OpenedGroup {
        /// The list it is in.
        weak var list: NSScrollView?
        /// Runs from when the pointer has left, until it is closed.
        var closeTask: Task<Void, Never>?
    }

    // MARK: What is shown

    /// Whether the rows of a group are shown: always, for one that did not opt in.
    func isShowingRows(_ group: GroupID) -> Bool {
        guard let isOpen = groupRecords[group]?.isOpen else { return true }
        return isOpen || headings.status(of: group).isOpenedByDrag
    }

    /// How many rows of a group are shown. `nil`: it was never built.
    func shownCount(of group: GroupID) -> Int? {
        items(of: group).map { isShowingRows(group) ? $0.count : 0 }
    }

    /// The headings that take the held item for their group: those of one that opted in and has no rows to show. Only
    /// those that are built are looked at.
    ///
    /// One that has just opened does so until a row or the space of its group is there: else a heading below it, which
    /// has not moved yet, would be the nearest for a moment.
    func headingsThatAcceptDrop() -> [(group: GroupID, heading: HeadingFrame)] {
        headings.records.values.compactMap { record in
            guard let group = record.groupID, let heading = record.heading, takesByHeading(group) else { return nil }
            return (group, heading)
        }
    }

    /// Whether the heading of a group takes the held item for it, see `headingsThatAcceptDrop`.
    func takesByHeading(_ group: GroupID) -> Bool {
        groupRecords[group]?.isOpen != nil
            && (shownCount(of: group) == 0 || groupsOpenedByDrag[group] != nil && emptyGroups[group] == nil && !rowRecords.values.contains { $0.row?.group == group })
    }

    // MARK: The pointer on a heading

    /// Counts how long the item is held on a heading, and closes what it has left.
    /// - Parameters:
    ///   - target: what takes the held item.
    ///   - underPointer: what the pointer means, also where that takes none: a group it is still in stays open.
    func updateOpenedGroups(_ target: Target?, underPointer: Target?) {
        var group: GroupID?, area = CGRect.zero
        if case .heading(let one, let seen) = target { (group, area) = (one, seen) }
        // Only on the heading itself, not where it is merely the nearest.
        let pointer = pointerInListSpace
        trackHoldOnHeading(group.flatMap { area.contains(overlay?.edgeScroller.clampedToRows(pointer) ?? pointer) ? $0 : nil })
        if !groupsOpenedByDrag.isEmpty { closeGroupsThePointerLeft(underPointer) }
    }

    /// - Parameter heading: the group whose heading the pointer is on.
    private func trackHoldOnHeading(_ heading: GroupID?) {
        var on: GroupID?, wait = Duration.zero
        if let heading, groupsOpenedByDrag[heading] == nil, let time = headings.status(of: heading).settings.opensGroupAfter { (on, wait) = (heading, time) }
        let last = headingHold.current?.group
        let remainingTime = headingHold.remainingTime(on: on, after: wait, isScrolling: overlay?.edgeScroller.isRunning == true, at: .now)
        if headingHold.current?.group != last { cancelHeadingOpenTask() }
        guard let on, let remainingTime else { return }
        if remainingTime <= .zero { return open(on) }
        guard headingOpenTask == nil else { return }
        // A pointer that stands still tells nothing.
        headingOpenTask = Task { [weak self] in
            try? await Task.sleep(for: remainingTime)
            guard !Task.isCancelled, let self else { return }
            headingOpenTask = nil
            findPlace()
        }
    }

    private func cancelHeadingOpenTask() {
        headingOpenTask?.cancel()
        headingOpenTask = nil
    }

    private func open(_ group: GroupID) {
        headingHold = HeadingHold()
        cancelHeadingOpenTask()
        groupsOpenedByDrag[group] = OpenedGroup(list: overlay?.edgeScroller.currentList)
        withoutAnimation { headings.status(of: group).isOpenedByDrag = true }
        // Its heading takes nothing once the rows are there.
        scheduleDragChange()
    }

    /// Closes the groups that close before the drag is over, as their settings say.
    private func closeGroupsThePointerLeft(_ target: Target?) {
        let point = overlay?.edgeScroller.clampedToRows(pointerInListSpace) ?? pointerInListSpace
        for (group, one) in groupsOpenedByDrag {
            let when = headings.status(of: group).settings.closesGroup
            guard when != .whenDragEnds else { continue }
            // Its own heading is part of it, also where the upper half of that means the group above.
            let isIn = target?.group == group || headings.records.values.contains { $0.groupID == group && $0.heading?.visiblePart.contains(point) == true }
            if isIn {
                one.closeTask?.cancel()
                groupsOpenedByDrag[group]?.closeTask = nil
            } else if case .afterPointerLeaves(let time) = when {
                guard one.closeTask == nil else { continue }
                groupsOpenedByDrag[group]?.closeTask = Task { [weak self] in
                    try? await Task.sleep(for: time)
                    guard !Task.isCancelled else { return }
                    self?.withoutAnimation { self?.close(group) }
                }
            } else {
                withoutAnimation { close(group) }
            }
        }
    }

    /// Written in the transaction of the caller, which is one of `withoutAnimation`.
    private func close(_ group: GroupID) {
        guard let one = groupsOpenedByDrag.removeValue(forKey: group) else { return }
        one.closeTask?.cancel()
        headings.status(of: group).isOpenedByDrag = false
        scheduleDragChange()
    }

    /// The drag is let go: from here on no group opens or closes by itself.
    func cancelGroupTasks() {
        cancelHeadingOpenTask()
        for one in groupsOpenedByDrag.values { one.closeTask?.cancel() }
    }

    /// The drag is over: every group is as the app says. Part of the one update that ends the drag.
    func closeAllOpenedGroups() {
        cancelHeadingOpenTask()
        headingHold = HeadingHold()
        for group in Array(groupsOpenedByDrag.keys) { close(group) }
    }

    #if DEBUG
    /// A closed group with no heading takes nothing and never opens. Only the groups that are built are looked at, and
    /// one of them counts as without a heading only where those before and after it have one: SwiftUI may not have built
    /// its own yet.
    func warnIfHeadingIsMissing() {
        guard !hasWarnedOfMissingHeading else { return }
        let hasNone = !headings.statusByGroup.values.contains(where: \.hasHeading)
        for (id, record) in groupRecords where record.isOpen == false && !headings.status(of: id).hasHeading {
            guard let index = groupOrder.ids.firstIndex(of: id) else { continue }
            let neighbors = [index - 1, index + 1].filter(groupOrder.ids.indices.contains)
            guard hasNone || !neighbors.isEmpty && neighbors.allSatisfy({ headings.status(of: groupOrder.ids[$0]).hasHeading }) else { continue }
            hasWarnedOfMissingHeading = true
            print("LazyReorder: the group \(id) is closed and has no LazyReorderHeading, so nothing can be dropped into it and it never opens. Wrap its heading in LazyReorderHeading(of:).")
            return
        }
    }
    #endif

    // MARK: The list stays where it stood

    /// What was seen at a height, and can be there again once a group has closed.
    enum Anchor {
        case row(ItemID, in: GroupID)
        case heading(GroupID)
    }

    /// The lists as they stood when a drag ended that closes a group, that drops on a heading, or that makes a list lose its
    /// place where its row of the place can not say where it was.
    struct ListsAtRelease {
        /// Each with what was seen in it, the nearest to the pointer first, and a group that closes in it.
        var lists: [(list: EdgeScroller.ScrolledList, seen: [(anchor: Anchor, y: CGFloat)], closing: GroupID?)] = []
        /// The groups that were open for the drag.
        var openedGroups: [GroupID] = []
        /// Whether the drop is on a heading.
        var isDropOnHeading = false
        /// Whether the lists of the move are to be put back, see `captureListsAtRelease(dropOn:)`.
        var putsBackListsThatLoseTheirPlace = false
        /// The list under the pointer.
        var dropList: EdgeScroller.ScrolledList?
    }

    /// Right before the drag is over.
    ///
    /// Where the items of a list from right to left change and what it holds differs in width, SwiftUI (macOS 27) shows its
    /// start again. A drop between two rows of one list is put right by the row of its place, see `scrollToDroppedItem`.
    /// There is none for an item that goes to another list, into an empty group, or out of a group it was alone in: such
    /// lists are put back by what was seen at their start.
    /// - Returns: `nil` when nothing closes, no heading is dropped on and no list from right to left is to be put back so:
    ///   then the lists are not looked at.
    func captureListsAtRelease(dropOn target: Target?) -> ListsAtRelease? {
        var isDropOnHeading = false
        if case .heading = target { isDropOnHeading = true }
        guard let overlay else { return nil }
        let source = overlay.edgeScroller.listTheItemWasTakenFrom
        var putsBackLostPlace = false
        if listDirection == .leftward, let target, let source, let destination = overlay.edgeScroller.currentList {
            if case .emptyGroup = target { putsBackLostPlace = true }
            putsBackLostPlace = putsBackLostPlace || source !== destination || heldGroupID.flatMap { items(of: $0)?.count } == 1
        }
        guard !groupsOpenedByDrag.isEmpty || isDropOnHeading || putsBackLostPlace else { return nil }
        var listsAtRelease = ListsAtRelease(
            openedGroups: Array(groupsOpenedByDrag.keys), isDropOnHeading: isDropOnHeading, putsBackListsThatLoseTheirPlace: putsBackLostPlace,
            dropList: overlay.edgeScroller.scrolledList
        )
        var lists: [NSScrollView] = []
        let others = [overlay.edgeScroller.currentList, putsBackLostPlace ? source : nil].compactMap { $0 }
        for list in groupsOpenedByDrag.values.compactMap(\.list) + others where !lists.contains(where: { $0 === list }) {
            lists.append(list)
        }
        let pointer = pointerInListSpace
        func distance(_ frame: CGRect) -> CGFloat { max(frame.minY - pointer.y, pointer.y - frame.maxY, 0) }
        for list in lists {
            guard let scrolledList = overlay.edgeScroller.scrolledList(of: list) else { continue }
            var seen: [(anchor: Anchor, frame: CGRect)] = []
            for (id, record) in rowRecords where id != heldItemID {
                guard let row = record.row, !record.isFrameOutdated, !record.isItemMissing, LandingScroll.isSameList(row.viewport, scrolledList.viewport), !row.visiblePart.isEmpty else { continue }
                seen.append((.row(id, in: row.group), row.frame))
            }
            for record in headings.records.values {
                // Not one at the upper edge: it may stay in view, and then says nothing of where the list is.
                guard let group = record.groupID, let place = record.heading, LandingScroll.isSameList(place.viewport, scrolledList.viewport), !place.visiblePart.isEmpty,
                      place.frame.minY > scrolledList.viewport.minY + 1 else { continue }
                seen.append((.heading(group), place.frame))
            }
            // As near, the upper one: the order they are told in does not count.
            // Of a list that loses its place the first thing that is seen: what comes after an item that is taken out or put
            // in goes on by it, as in a list that stands.
            if putsBackLostPlace, groupsOpenedByDrag.isEmpty {
                seen.sort { $0.frame.minY < $1.frame.minY }
                // The held item was the first one seen: what comes after it takes its place.
                if list === source, let record = heldItemID.flatMap({ rowRecords[$0] }), !record.isFrameOutdated, let taken = record.row, let first = seen.first,
                   taken.frame.minY < first.frame.minY {
                    seen[0].frame.origin.y = taken.frame.minY
                }
            } else {
                seen.sort { (distance($0.frame), $0.frame.minY) < (distance($1.frame), $1.frame.minY) }
            }
            let closing = seen.lazy.compactMap { one in
                if case .row(_, let group) = one.anchor, self.groupsOpenedByDrag[group] != nil { group } else { nil }
            }.first ?? groupsOpenedByDrag.first { $0.value.list === list }?.key
            listsAtRelease.lists.append((scrolledList, seen.map { ($0.anchor, $0.frame.minY) }, closing))
        }
        return listsAtRelease
    }

    /// Right after the groups that were open for the drag are closed, before that is drawn: each list is put where
    /// something that was seen is at the same height again. When all that was seen is gone, the heading of the group that
    /// closed is at the upper edge.
    /// The lists that lose their place for the move are put back also where no group has closed.
    /// - Returns: `false` when there is nothing to put back.
    func restoreLists(_ listsAtRelease: ListsAtRelease) -> Bool {
        guard let overlay, let content = overlay.window?.contentView else { return false }
        content.layoutSubtreeIfNeeded()
        // One that the app has deleted closes nothing.
        guard listsAtRelease.putsBackListsThatLoseTheirPlace || listsAtRelease.openedGroups.contains(where: { groupOrder.contains($0) && shownCount(of: $0) ?? 0 == 0 })
        else { return false }
        for entry in listsAtRelease.lists {
            guard let viewport = overlay.edgeScroller.viewport(of: entry.list),
                  let (anchor, y) = entry.seen.first(where: { stillExists($0.anchor) }) ?? entry.closing.map({ (Anchor.heading($0), viewport.minY) })
            else { continue }
            scrollAnchor(anchor, to: y, in: entry.list, overlay, content)
        }
        return true
    }

    private func stillExists(_ anchor: Anchor) -> Bool {
        switch anchor {
        case .row(let id, let group): isShowingRows(group) && items(of: group)?.index(of: id, near: groupRecords[group]?.lastFoundIndex ?? 0) != nil
        case .heading(let group): groupOrder.contains(group)
        }
    }

    /// Where an anchor stands now, if it is built in the list that is seen here.
    private func frame(of anchor: Anchor, inListAt viewport: CGRect) -> CGRect? {
        switch anchor {
        case .row(let id, _):
            guard let record = rowRecords[id], !record.isFrameOutdated, !record.isItemMissing, let row = record.row, LandingScroll.isSameList(row.viewport, viewport) else { return nil }
            return row.frame
        case .heading(let group):
            return headings.records.values.lazy.compactMap { $0.groupID == group ? $0.heading : nil }.first { LandingScroll.isSameList($0.viewport, viewport) }?.frame
        }
    }

    /// Scrolls a list so that an anchor is at this height, and looks for it first when it is not built.
    private func scrollAnchor(_ anchor: Anchor, to y: CGFloat, in scrolledList: EdgeScroller.ScrolledList, _ overlay: DragOverlayView, _ content: NSView) {
        guard let viewport = overlay.edgeScroller.viewport(of: scrolledList) else { return }
        if frame(of: anchor, inListAt: viewport) == nil, !scrollUntilAnchorIsBuilt(anchor, in: scrolledList, viewport, overlay, content) { return }
        // Again: the rows that a step builds may move it.
        for _ in 0..<3 {
            // From right to left SwiftUI (macOS 27) can show the start again as such a list is scrolled: it is looked for once
            // more then.
            if listDirection == .leftward, frame(of: anchor, inListAt: viewport) == nil, !scrollUntilAnchorIsBuilt(anchor, in: scrolledList, viewport, overlay, content) { return }
            guard let frame = frame(of: anchor, inListAt: viewport), overlay.edgeScroller.scroll(scrolledList, by: frame.minY - y) else { return }
            content.layoutSubtreeIfNeeded()
        }
    }

    /// Scrolls until an anchor is built, see ``LostPlaceSearch``. If that is not in time, the list is left where it was.
    private func scrollUntilAnchorIsBuilt(_ anchor: Anchor, in scrolledList: EdgeScroller.ScrolledList, _ viewport: CGRect, _ overlay: DragOverlayView, _ content: NSView) -> Bool {
        // A heading and the shown rows of each group, one after the other.
        var starts: [GroupID: Int] = [:], count = 0
        for group in groupOrder.ids {
            starts[group] = count
            count += 1 + (shownCount(of: group) ?? 0)
        }
        func place(of id: ItemID, in group: GroupID, near: Int?) -> (place: Int, index: Int)? {
            guard let start = starts[group], let index = items(of: group)?.index(of: id, near: near ?? groupRecords[group]?.lastFoundIndex ?? 0) else { return nil }
            return (start + 1 + index, index)
        }
        let wanted: Int
        switch anchor {
        case .row(let id, let group):
            guard let found = place(of: id, in: group, near: nil) else { return false }
            wanted = found.place
        case .heading(let group):
            guard let start = starts[group] else { return false }
            wanted = start
        }
        /// What is built and in view, nearest to a place in the whole list.
        func nearest(to wanted: Int) -> (place: Int, frame: CGRect)? {
            var best: (place: Int, frame: CGRect)?, last: Int?
            func take(_ place: Int, _ frame: CGRect) {
                if best.map({ abs(place - wanted) < abs($0.place - wanted) }) ?? true { best = (place, frame) }
            }
            let rows = rowRecords.compactMap { id, record -> (id: ItemID, row: RowFrame<ItemID, GroupID>)? in
                guard let row = record.row, !record.isFrameOutdated, LandingScroll.isSameList(row.viewport, viewport), !row.visiblePart.isEmpty else { return nil }
                return (id, row)
            }
            // Beside the row above it, so only the first one is far to look for.
            for one in rows.sorted(by: { $0.row.frame.minY < $1.row.frame.minY }) {
                guard let found = place(of: one.id, in: one.row.group, near: last) else { continue }
                last = found.index
                take(found.place, one.row.frame)
            }
            for record in headings.records.values {
                guard let group = record.groupID, let start = starts[group], let heading = record.heading, LandingScroll.isSameList(heading.viewport, viewport),
                      !heading.visiblePart.isEmpty, heading.frame.minY > viewport.minY + 1 else { continue }
                take(start, heading.frame)
            }
            return best
        }
        let offsetBeforeSearch = scrolledList.currentOffset
        if scrollUntilBuilt(
            to: wanted, of: count, steps: searchSteps, in: scrolledList, viewport: viewport, overlay, content, nearest: nearest(to:),
            until: { frame(of: anchor, inListAt: viewport) != nil }
        ) { return true }
        overlay.edgeScroller.scroll(scrolledList, by: offsetBeforeSearch - scrolledList.currentOffset)
        content.layoutSubtreeIfNeeded()
        return false
    }

    /// After a drop that closed a group, was on a heading, or after which lists from right to left are put back, see
    /// `captureListsAtRelease(dropOn:)`: the item is seen, or, where its group does not show it, the heading of that.
    /// - Parameter expectedRow: where the item's row is when it is not built, beside one that is. `nil`: not known.
    func showDrop(of item: ItemID, in group: GroupID, _ listsAtRelease: ListsAtRelease, expectedRow: CGRect? = nil) {
        guard let overlay, let content = overlay.window?.contentView, let scrolledList = listsAtRelease.dropList, let viewport = overlay.edgeScroller.viewport(of: scrolledList) else { return }
        let heading = frame(of: .heading(group), inListAt: viewport)
        if !isShowingRows(group) {
            guard let heading else { return scrollAnchor(.heading(group), to: viewport.minY, in: scrolledList, overlay, content) }
            overlay.edgeScroller.scrollToDroppedItem(heading, expectedTop: nil, in: scrolledList, excluding: heading)
        } else {
            // A search goes further than the least that shows the item, so where its row should be comes first.
            if frame(of: .row(item, in: group), inListAt: viewport) == nil, let expectedRow, overlay.edgeScroller.scrollToDroppedItem(expectedRow, expectedTop: nil, in: scrolledList) {
                content.layoutSubtreeIfNeeded()
            }
            // The app opened it in its move. In a long group the item can be far from the heading it was dropped on.
            if frame(of: .row(item, in: group), inListAt: viewport) == nil, !scrollUntilAnchorIsBuilt(.row(item, in: group), in: scrolledList, viewport, overlay, content) { return }
            if let row = frame(of: .row(item, in: group), inListAt: viewport) { overlay.edgeScroller.scrollToDroppedItem(row, expectedTop: nil, in: scrolledList) }
        }
    }

    // MARK: The pulse around a heading

    /// A pulse around the heading of the group the item is in, where that does not show it. A frame later, as the one
    /// around a row.
    func pulseHeading(of group: GroupID, holding item: ItemID, from source: LazyReorderPlace<ItemID, GroupID>, since release: CFTimeInterval, in scrolledList: EdgeScroller.ScrolledList?) {
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(8))
            // Not for a move the app has refused.
            guard let self, !isShowingRows(group), let items = items(of: group), items.index(of: item, near: items.count - 1, 0) != nil else { return }
            if source.groupID == group, isItem(item, stillAt: source) { return }
            let viewport = scrolledList.flatMap { self.overlay?.edgeScroller.viewport(of: $0) }
            guard let record = headings.records.values.first(where: {
                $0.groupID == group && $0.heading != nil && (viewport == nil || LandingScroll.isSameList($0.heading?.viewport, viewport))
            }), let place = record.heading, !place.visiblePart.isEmpty else { return }
            let margins = place.viewport.flatMap { area in
                scrolledList.flatMap { self.overlay?.edgeScroller.margins(for: area, in: $0, across: place.frame, viewports: self.listViewports()) }
            } ?? EdgeScroller.Margins()
            endHeadingPulse()
            let look = headings.status(of: group).look, direction = listDirection
            let band = overlay?.startPulse(
                around: direction.fromListSpace(place.frame), in: pulseArea(of: place, margins: margins).map { direction.fromListSpace($0) }, since: release,
                color: look?.dropPulseColor, cornerRadius: look?.dropPulseCornerRadius ?? DragOverlayView.pulseCornerRadius, listDirection: direction
            ) { [weak self] band in
                if self?.headingPulse?.band === band { self?.headingPulse = nil }
            }
            if let band { headingPulse = (band, record, group, place.frame.size, margins) }
        }
    }

    /// Not over another heading that lies at the upper edge.
    private func pulseArea(of place: HeadingFrame, margins: EdgeScroller.Margins) -> CGRect? {
        guard let viewport = place.viewport else { return containerBoundsInListSpace }
        return HeadingCover.areaBelowHeadings(margins.around(viewport), of: viewport, under: headings.headingFrames.filter { $0 != place })
    }

    /// It goes with its heading, and is taken away when that is gone or has another size.
    func moveHeadingPulse() {
        guard let (band, record, group, size, margins) = headingPulse else { return }
        guard headings.records[ObjectIdentifier(record)] === record, record.groupID == group, let place = record.heading,
              abs(place.frame.width - size.width) < 0.5, abs(place.frame.height - size.height) < 0.5,
              let area = pulseArea(of: place, margins: margins) ?? overlay.map({ listDirection.toListSpace($0.bounds) })
        else { return endHeadingPulse() }
        band.move(to: listDirection.fromListSpace(place.frame), in: listDirection.fromListSpace(area))
    }

    func endHeadingPulse() {
        headingPulse?.band.end()
        headingPulse = nil
    }
}
