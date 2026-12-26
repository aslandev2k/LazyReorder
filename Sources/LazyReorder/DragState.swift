import Observation
import QuartzCore
import SwiftUI

/// What a row that is built now tells the container, and what the container tells it.
@Observable final class RowLink<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable> {
    /// `nil`: nothing was said yet, the row asks the container.
    var isDimmed: Bool?
    @ObservationIgnored var row: RowFrame<ItemID, GroupID>?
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
    typealias Link = RowLink<ItemID, GroupID>
    typealias Group = GroupItems<ItemID>

    // Seen by the layer above the lists only. A pointer move writes `line` when that changes, and
    // `pointer`, which only a picture of the app's own reads.
    private(set) var picture: HeldPicture?
    private(set) var pointer = CGPoint.zero
    private(set) var line: CGRect?

    @ObservationIgnored private(set) var held: ItemID?
    @ObservationIgnored private var heldGroup: GroupID?
    /// Where the held item was in its group when it was last looked for. `nil`: not looked for yet.
    @ObservationIgnored private var heldIndex: Int?
    /// Whether the row is dimmed and the line follows the pointer. Not yet in the turn that takes the picture.
    @ObservationIgnored private var isSettled = false
    /// Every row of the held item that was built since the press: SwiftUI may keep one that is scrolled away.
    @ObservationIgnored private var dimmed: [Link] = []
    /// A press that holds nothing, or no longer: the rest of its drag is let go by.
    @ObservationIgnored private var isIgnored = false
    /// Counts the presses, so that the end of one never ends the next.
    @ObservationIgnored private(set) var press = 0

    @ObservationIgnored private(set) var links: [ItemID: Link] = [:]
    @ObservationIgnored private var groups: [GroupID: Group] = [:]
    @ObservationIgnored var bounds: CGRect?
    @ObservationIgnored weak var stage: StageView?
    /// Whether a drop that moves an item shows the ripple.
    @ObservationIgnored var showsRipple = false
    /// Whether the update of a drop is still to be drawn.
    @ObservationIgnored private(set) var isLanding = false

    #if DEBUG
    /// How often the wrapper of a row was evaluated: a test counts it.
    @ObservationIgnored var rowsChecked = 0
    #endif

    // MARK: Rows and groups

    /// A group is shown for the first time, or its items have changed. Safe to call while views are updated.
    func note(_ group: Group, for id: GroupID) {
        groups[id] = group
        if held != nil, heldGroup == id { Task { letGoIfDeleted() } }
    }

    /// Whether the held item is still in the group it was taken from. A group that was deleted as a whole
    /// is not known to be gone: SwiftUI tells nobody, and keeps its state.
    private func isHeldThere() -> Bool {
        guard let held, let heldGroup, let index = groups[heldGroup]?.index(of: held, near: heldIndex ?? 0) else { return false }
        heldIndex = index
        return true
    }

    /// Looks through the held item's group if it is gone, so only when that has changed, never on a pointer move.
    func letGoIfDeleted() {
        if held != nil, !isHeldThere() { cancel() }
    }

    /// Whether a row that says nothing of its own yet has to be dimmed. It is known from then on, so
    /// that it is not left dimmed when it is never shown.
    func isHeld(_ id: ItemID, _ link: Link) -> Bool {
        guard held == id else { return false }
        if !dimmed.contains(where: { $0 === link }) { dimmed.append(link) }
        return true
    }

    func appeared(_ id: ItemID, _ link: Link) {
        links[id] = link
        guard isHeld(id, link) else { return }
        if link.isDimmed != true { link.isDimmed = true }
    }

    func placed(_ row: RowFrame<ItemID, GroupID>, _ link: Link) {
        link.row = row
        findPlace()
    }

    func disappeared(_ id: ItemID, _ link: Link) {
        // An item that went to another group may have its new row before the old one is gone.
        if links[id] === link { links[id] = nil }
        // The link keeps its frame: a row that comes back to the same place is not told of it again.
        // Scrolled away an item is still held. Deleted it is not.
        if held == id { letGoIfDeleted() }
        findPlace()
    }

    // MARK: The drag

    /// - Parameters:
    ///   - start: where the button went down.
    ///   - takesPicture: whether the app draws no picture of its own.
    func drag(from start: CGPoint, to point: CGPoint, takesPicture: Bool) {
        let isFirst = held == nil
        if isFirst, !isIgnored { take(at: start, takesPicture: takesPicture) }
        guard held != nil else { return }
        if pointer != point { pointer = point }
        if let picture, picture.item == nil {
            stage?.movePicture(to: CGPoint(x: point.x - picture.grip.x, y: point.y - picture.grip.y))
        }
        // Three movements for three pieces of work, so that no turn has more than one of them.
        if isFirst { settleSoon() } else if !isSettled { settle() } else if heldIndex == nil {
            // Once for each drag: in a group of 10,000 it takes a moment. The drop then finds its neighbors at once.
            _ = isHeldThere()
        }
        findPlace()
    }

    /// The row is dimmed and the line shown a frame after the picture, so that no turn has the work of
    /// both: with the next movement, or without one when the pointer stands still.
    private func settleSoon() {
        let press = press
        Task {
            try? await Task.sleep(for: .milliseconds(8))
            guard press == self.press, held != nil else { return }
            settle()
            findPlace()
        }
    }

    private func settle() {
        guard !isSettled else { return }
        isSettled = true
        for link in dimmed { link.isDimmed = true }
    }

    private func take(at start: CGPoint, takesPicture: Bool) {
        press += 1
        guard bounds?.contains(start) ?? true,
              let (id, link) = links.first(where: { $0.value.row?.isUnder(start) == true }), let row = link.row
        else { return isIgnored = true }
        let seen = row.seen
        if takesPicture, let stage {
            let area = stage.onPixels(seen)
            if let image = stage.picture(of: area) { stage.show(image, at: area) }
        }
        let group = groups[row.group]
        if !takesPicture { heldIndex = group?.index(of: id, near: 0) }
        picture = HeldPicture(
            item: heldIndex.flatMap { group?.item($0) },
            size: seen.size, grip: CGPoint(x: start.x - seen.minX, y: start.y - seen.minY)
        )
        held = id
        heldGroup = row.group
        dimmed = [link]
    }

    private var place: Place? {
        Place.find(at: pointer, in: bounds, rows: links.values.compactMap(\.row))
    }

    private func findPlace() {
        guard held != nil, isSettled else { return }
        let new = place?.line
        if line != new { line = new }
    }

    /// The button went up. The order, the picture, the line and the row change in one update, with
    /// nothing animated.
    /// - Parameter move: the app's own. Called at most once.
    func drop(at point: CGPoint, move: (Move) -> Void) {
        defer { isIgnored = false }
        guard let held else { return }
        pointer = point
        let place = place
        let isThere = isHeldThere(), made = place.flatMap { told(held, at: $0) }
        if made != nil, isThere { land() }
        var still = Transaction(animation: nil)
        still.disablesAnimations = true
        withTransaction(still) {
            clear()
            guard let made, isThere else { return }
            move(made)
        }
        if showsRipple, made != nil, isThere, let row = place.flatMap({ links[$0.row]?.row }) {
            let area = row.visible ?? bounds
            // A frame later: the new order is not to wait for it. It is over in time all the same.
            let release = CACurrentMediaTime()
            Task {
                try? await Task.sleep(for: .milliseconds(8))
                stage?.ripple(at: point, in: area, since: release)
            }
        }
    }

    /// - Returns: `nil` when nothing would change, or when the row of the place is not in its group any more.
    private func told(_ held: ItemID, at place: Place) -> Move? {
        // A row on screen is near the held item, unless the list was scrolled far.
        guard let group = groups[place.group], let index = group.index(of: place.row, near: heldIndex ?? 0) else { return nil }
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

    /// Lets go of the item with no move. What is left of the same drag does nothing.
    func cancel() {
        guard held != nil else { return }
        isIgnored = true
        clear()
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
        isSettled = false
        picture = nil
        stage?.hidePicture()
        line = nil
        for link in dimmed where link.isDimmed != false { link.isDimmed = false }
        dimmed = []
    }
}
