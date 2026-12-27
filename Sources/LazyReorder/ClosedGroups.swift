import AppKit
import Observation
import SwiftUI

/// What the heading and the rows of one group that opted in are told of the drag. Only what changes is written, so
/// only those two are evaluated.
@Observable final class HeadedGroup {
    var isTargeted = false
    var isOpenedByDrag = false
    /// What is said around its heading.
    @ObservationIgnored var settings = HeadingSettings()
    /// Whether it ever had a heading.
    @ObservationIgnored var hasHeading = false
    /// The `GroupLink` of its `LazyReorderForEach`, which has no row to tell of it while the group is closed.
    @ObservationIgnored weak var rows: AnyObject?
}

/// Groups that are closed or empty and take an item by their heading.
extension DragState {
    /// A group that the held item has opened.
    struct Opened {
        /// The list it is in.
        weak var list: NSScrollView?
        /// Runs from when the pointer has left, until it is closed.
        var closing: Task<Void, Never>?
    }

    // MARK: What is shown

    /// Whether the rows of a group are shown: always, for one that did not opt in.
    func isShowingRows(_ group: GroupID) -> Bool {
        guard let isOpen = groups[group]?.isOpen else { return true }
        return isOpen || headings.group(group).isOpenedByDrag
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
    func takingHeadings() -> [(group: GroupID, heading: HeadingFrame)] {
        headings.links.values.compactMap { link in
            guard let group = link.group, let heading = link.place, groups[group]?.isOpen != nil,
                  shownCount(of: group) == 0 || opened[group] != nil && spaces[group] == nil && !links.values.contains(where: { $0.row?.group == group })
            else { return nil }
            return (group, heading)
        }
    }

    // MARK: The pointer on a heading

    /// Tells the heading under the pointer, counts how long the item is held there, and closes what it has left.
    func aim(at target: Target?) {
        var group: GroupID?, area = CGRect.zero
        if case .heading(let one, let seen) = target { (group, area) = (one, seen) }
        if group != targeted {
            if let targeted { headings.group(targeted).isTargeted = false }
            if let group { headings.group(group).isTargeted = true }
            targeted = group
        }
        // Only on the heading itself, not where it is merely the nearest.
        count(group.flatMap { area.contains(stage?.edges.inList(pointer) ?? pointer) ? $0 : nil })
        if !opened.isEmpty { closeLeft(target) }
    }

    /// - Parameter heading: the group whose heading the pointer is on.
    private func count(_ heading: GroupID?) {
        var on: GroupID?, wait = Duration.zero
        if let heading, opened[heading] == nil, let time = headings.group(heading).settings.openAfter { (on, wait) = (heading, time) }
        let last = hold.held?.group
        let left = hold.left(on: on, after: wait, isScrolling: stage?.edges.isRunning == true, at: .now)
        if hold.held?.group != last { stopHolding() }
        guard let on, let left else { return }
        if left <= .zero { return open(on) }
        guard holding == nil else { return }
        // A pointer that stands still tells nothing.
        holding = Task { [weak self] in
            try? await Task.sleep(for: left)
            guard !Task.isCancelled, let self else { return }
            holding = nil
            findPlace()
        }
    }

    private func stopHolding() {
        holding?.cancel()
        holding = nil
    }

    private func open(_ group: GroupID) {
        hold = HeadingHold()
        stopHolding()
        opened[group] = Opened(list: stage?.edges.current)
        withoutAnimation { headings.group(group).isOpenedByDrag = true }
    }

    /// Closes the groups that close before the drag is over, as their settings say.
    private func closeLeft(_ target: Target?) {
        let point = stage?.edges.inList(pointer) ?? pointer
        for (group, one) in opened {
            let when = headings.group(group).settings.close
            guard when != .atEnd else { continue }
            // Its own heading is part of it, also where the upper half of that means the group above.
            let isIn = target?.group == group || headings.links.values.contains { $0.group == group && $0.place?.seen.contains(point) == true }
            if isIn {
                one.closing?.cancel()
                opened[group]?.closing = nil
            } else if case .after(let time) = when {
                guard one.closing == nil else { continue }
                opened[group]?.closing = Task { [weak self] in
                    try? await Task.sleep(for: time)
                    guard !Task.isCancelled else { return }
                    self?.close(group)
                }
            } else {
                close(group)
            }
        }
    }

    private func close(_ group: GroupID) {
        guard let one = opened.removeValue(forKey: group) else { return }
        one.closing?.cancel()
        withoutAnimation { headings.group(group).isOpenedByDrag = false }
    }

    /// The drag is let go: from here on no group opens or closes by itself.
    func stopCounting() {
        stopHolding()
        for one in opened.values { one.closing?.cancel() }
    }

    /// The drag is over: every group is as the app says.
    func closeAll() {
        stopHolding()
        hold = HeadingHold()
        if let targeted { headings.group(targeted).isTargeted = false }
        targeted = nil
        for group in Array(opened.keys) { close(group) }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var still = Transaction(animation: nil)
        still.disablesAnimations = true
        withTransaction(still, change)
    }

    #if DEBUG
    /// A closed group with no heading takes nothing and never opens. Only the groups that are built are looked at, and
    /// one of them counts as without a heading only where those before and after it have one: SwiftUI may not have built
    /// its own yet.
    func tellIfHeadless() {
        guard !isToldOfNoHeading else { return }
        let hasNone = !headings.groups.values.contains(where: \.hasHeading)
        for (id, link) in groups where link.isOpen == false && !headings.group(id).hasHeading {
            guard let index = order.ids.firstIndex(of: id) else { continue }
            let neighbors = [index - 1, index + 1].filter(order.ids.indices.contains)
            guard hasNone || !neighbors.isEmpty && neighbors.allSatisfy({ headings.group(order.ids[$0]).hasHeading }) else { continue }
            isToldOfNoHeading = true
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

    /// The lists as they stood when a drag ended that closes a group, or that drops on a heading.
    struct Stands {
        /// Each with what was seen in it, the nearest to the pointer first, and a group that closes in it.
        var lists: [(stand: EdgeScroller.Stand, seen: [(anchor: Anchor, y: CGFloat)], closing: GroupID?)] = []
        /// The groups that were open for the drag.
        var opened: [GroupID] = []
        /// Whether the drop is on a heading.
        var isOnHeading = false
        /// The list under the pointer.
        var drop: EdgeScroller.Stand?
    }

    /// Right before the drag is over.
    /// - Returns: `nil` when nothing closes and no heading is dropped on: then the lists are not looked at.
    func takeStands(dropOn target: Target?) -> Stands? {
        var isOnHeading = false
        if case .heading = target { isOnHeading = true }
        guard !opened.isEmpty || isOnHeading, let stage else { return nil }
        var stands = Stands(opened: Array(opened.keys), isOnHeading: isOnHeading, drop: stage.edges.stand)
        var lists: [NSScrollView] = []
        for list in opened.values.compactMap(\.list) + [stage.edges.current].compactMap({ $0 }) where !lists.contains(where: { $0 === list }) {
            lists.append(list)
        }
        func distance(_ frame: CGRect) -> CGFloat { max(frame.minY - pointer.y, pointer.y - frame.maxY, 0) }
        for list in lists {
            guard let stand = stage.edges.stand(of: list) else { continue }
            var seen: [(anchor: Anchor, frame: CGRect)] = []
            for (id, link) in links where id != held {
                guard let row = link.row, !link.hasOldPlace, !link.isLost, LandingScroll.isSameList(row.visible, stand.visible), !row.seen.isEmpty else { continue }
                seen.append((.row(id, in: row.group), row.frame))
            }
            for link in headings.links.values {
                // Not one at the upper edge: it may stay in view, and then says nothing of where the list is.
                guard let group = link.group, let place = link.place, LandingScroll.isSameList(place.visible, stand.visible), !place.seen.isEmpty,
                      place.frame.minY > stand.visible.minY + 1 else { continue }
                seen.append((.heading(group), place.frame))
            }
            // As near, the upper one: the order they are told in does not count.
            seen.sort { (distance($0.frame), $0.frame.minY) < (distance($1.frame), $1.frame.minY) }
            let closing = seen.lazy.compactMap { one in
                if case .row(_, let group) = one.anchor, self.opened[group] != nil { group } else { nil }
            }.first ?? opened.first { $0.value.list === list }?.key
            stands.lists.append((stand, seen.map { ($0.anchor, $0.frame.minY) }, closing))
        }
        return stands
    }

    /// Right after the groups that were open for the drag are closed, before that is drawn: each list is put where
    /// something that was seen is at the same height again. When all that was seen is gone, the heading of the group that closed is at the upper edge.
    /// - Returns: `false` when there is nothing to put back: no group has closed.
    func putBack(_ stands: Stands) -> Bool {
        guard let stage, let content = stage.window?.contentView else { return false }
        content.layoutSubtreeIfNeeded()
        // One that the app has deleted closes nothing.
        guard stands.opened.contains(where: { order.contains($0) && shownCount(of: $0) ?? 0 == 0 }) else { return false }
        for list in stands.lists {
            guard let visible = stage.edges.area(of: list.stand),
                  let (anchor, y) = list.seen.first(where: { stays($0.anchor) }) ?? list.closing.map({ (Anchor.heading($0), visible.minY) })
            else { continue }
            bring(anchor, to: y, in: list.stand, stage, content)
        }
        return true
    }

    private func stays(_ anchor: Anchor) -> Bool {
        switch anchor {
        case .row(let id, let group): isShowingRows(group) && items(of: group)?.index(of: id, near: groups[group]?.found ?? 0) != nil
        case .heading(let group): order.contains(group)
        }
    }

    /// Where an anchor stands now, if it is built in the list that is seen here.
    private func frame(of anchor: Anchor, seenAt visible: CGRect) -> CGRect? {
        switch anchor {
        case .row(let id, _):
            guard let link = links[id], !link.hasOldPlace, !link.isLost, let row = link.row, LandingScroll.isSameList(row.visible, visible) else { return nil }
            return row.frame
        case .heading(let group):
            return headings.links.values.lazy.compactMap { $0.group == group ? $0.place : nil }.first { LandingScroll.isSameList($0.visible, visible) }?.frame
        }
    }

    /// Scrolls a list so that an anchor is at this height, and looks for it first when it is not built.
    private func bring(_ anchor: Anchor, to y: CGFloat, in stand: EdgeScroller.Stand, _ stage: StageView, _ content: NSView) {
        guard let visible = stage.edges.area(of: stand) else { return }
        if frame(of: anchor, seenAt: visible) == nil, !search(anchor, in: stand, visible, stage, content) { return }
        // Again: the rows that a step builds may move it.
        for _ in 0..<3 {
            guard let frame = frame(of: anchor, seenAt: visible), stage.edges.scroll(stand, by: frame.minY - y) else { return }
            content.layoutSubtreeIfNeeded()
        }
    }

    /// Scrolls until an anchor is built, see ``FarStep``. If that is not in time, the list is left where it was.
    private func search(_ anchor: Anchor, in stand: EdgeScroller.Stand, _ visible: CGRect, _ stage: StageView, _ content: NSView) -> Bool {
        // A heading and the shown rows of each group, one after the other.
        var starts: [GroupID: Int] = [:], count = 0
        for group in order.ids {
            starts[group] = count
            count += 1 + (shownCount(of: group) ?? 0)
        }
        func place(of id: ItemID, in group: GroupID, near: Int?) -> (place: Int, index: Int)? {
            guard let start = starts[group], let index = items(of: group)?.index(of: id, near: near ?? groups[group]?.found ?? 0) else { return nil }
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
            let rows = links.compactMap { id, link -> (id: ItemID, row: RowFrame<ItemID, GroupID>)? in
                guard let row = link.row, !link.hasOldPlace, LandingScroll.isSameList(row.visible, visible), !row.seen.isEmpty else { return nil }
                return (id, row)
            }
            // Beside the row above it, so only the first one is far to look for.
            for one in rows.sorted(by: { $0.row.frame.minY < $1.row.frame.minY }) {
                guard let found = place(of: one.id, in: one.row.group, near: last) else { continue }
                last = found.index
                take(found.place, one.row.frame)
            }
            for link in headings.links.values {
                guard let group = link.group, let start = starts[group], let heading = link.place, LandingScroll.isSameList(heading.visible, visible),
                      !heading.seen.isEmpty, heading.frame.minY > visible.minY + 1 else { continue }
                take(start, heading.frame)
            }
            return best
        }
        let left = stand.offset
        if go(
            to: wanted, of: count, steps: searchSteps, in: stand, seenAt: visible, stage, content, nearest: nearest(to:),
            until: { frame(of: anchor, seenAt: visible) != nil }
        ) { return true }
        stage.edges.scroll(stand, by: left - stand.offset)
        content.layoutSubtreeIfNeeded()
        return false
    }

    /// After a drop that closed a group or was on a heading: the item is seen, or, where its group does not show it,
    /// the heading of that.
    func showDrop(of item: ItemID, in group: GroupID, _ stands: Stands) {
        guard let stage, let content = stage.window?.contentView, let stand = stands.drop, let visible = stage.edges.area(of: stand) else { return }
        let heading = frame(of: .heading(group), seenAt: visible)
        if !isShowingRows(group) {
            guard let heading else { return bring(.heading(group), to: visible.minY, in: stand, stage, content) }
            stage.edges.show(heading, place: nil, in: stand, without: heading)
        } else {
            // The app opened it in its move. In a long group the item can be far from the heading it was dropped on.
            if frame(of: .row(item, in: group), seenAt: visible) == nil, !search(.row(item, in: group), in: stand, visible, stage, content) { return }
            if let row = frame(of: .row(item, in: group), seenAt: visible) { stage.edges.show(row, place: nil, in: stand) }
        }
    }

    // MARK: The pulse around a heading

    /// A pulse around the heading of the group the item is in, where that does not show it. A frame later, as the one
    /// around a row.
    func pulseHeading(of group: GroupID, holding item: ItemID, from old: OldPlace?, since release: CFTimeInterval, in stand: EdgeScroller.Stand?) {
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(8))
            // Not for a move the app has refused.
            guard let self, !isShowingRows(group), let items = items(of: group), items.index(of: item, near: items.count - 1, 0) != nil else { return }
            if let old, old.group == group, ids(around: old.index, in: group) == old.ids { return }
            let visible = stand.flatMap { self.stage?.edges.area(of: $0) }
            guard let link = headings.links.values.first(where: {
                $0.group == group && $0.place != nil && (visible == nil || LandingScroll.isSameList($0.place?.visible, visible))
            }), let place = link.place, !place.seen.isEmpty else { return }
            let margins = place.visible.flatMap { area in
                stand.flatMap { self.stage?.edges.margins(for: area, in: $0, across: place.frame, areas: self.areas()) }
            } ?? EdgeScroller.Margins()
            endHeadingPulse()
            let band = stage?.pulse(around: place.frame, in: pulseArea(of: place, margins: margins), since: release) { [weak self] band in
                if self?.headingPulse?.band === band { self?.headingPulse = nil }
            }
            if let band { headingPulse = (band, link, group, place.frame.size, margins) }
        }
    }

    /// Not over another heading that lies at the upper edge.
    private func pulseArea(of place: HeadingFrame, margins: EdgeScroller.Margins) -> CGRect? {
        guard let visible = place.visible else { return bounds }
        return HeadingCover.cut(margins.around(visible), of: visible, under: headings.places.filter { $0 != place })
    }

    /// It goes with its heading, and is taken away when that is gone or has another size.
    func followHeadingPulse() {
        guard let (band, link, group, size, margins) = headingPulse else { return }
        guard headings.links[ObjectIdentifier(link)] === link, link.group == group, let place = link.place,
              abs(place.frame.width - size.width) < 0.5, abs(place.frame.height - size.height) < 0.5,
              let area = pulseArea(of: place, margins: margins) ?? stage?.bounds
        else { return endHeadingPulse() }
        band.follow(place.frame, in: area)
    }

    func endHeadingPulse() {
        headingPulse?.band.end()
        headingPulse = nil
    }
}
