import Foundation
import LazyReorder
import SwiftUI

nonisolated struct DemoItem: Identifiable, Equatable, Sendable {
    let id: Int
    var height: CGFloat
    let hue: Double
    var isLocked = false
    var isPinned = false
    var title: String { "Item \(id)" }
    /// In a horizontal list the item is a card, and its height says how wide that card is.
    var cardWidth: CGFloat { height }
    /// How high every card is, and so a horizontal list.
    static let cardHeight: CGFloat = 64
    static func hue(of number: Int) -> Double { Double(number % 24) / 24 }
}

nonisolated struct DemoGroup: Identifiable, Equatable, Sendable {
    let id: Int
    let name: String
    var items: [DemoItem]
    /// Whether items of other groups may be dropped here.
    var takesItems = true
    /// Whether the group is open, in a list whose groups open and close.
    var isOpen = true
    /// How many items it takes from other groups until it holds so many. `nil`: any number.
    var itemLimit: Int?
    var title: String { items.isEmpty ? "\(name), empty" : name }
}

nonisolated enum DemoHeights: String, CaseIterable, Sendable {
    /// From one line to a third of the window.
    case mixed
    /// Plain rows, all alike: what the numbers in STANDARDS.md are about.
    case same

    func height(of id: Int) -> CGFloat {
        switch self {
        case .same: 40
        case .mixed: [28, 44, 32, 96, 60, 28, 160, 40][id % 8]
        }
    }
}

extension DemoGroup {
    nonisolated static let headingHeight: CGFloat = 36
    /// A heading of a horizontal list stands before its cards.
    nonisolated static let headingWidth: CGFloat = 88

    /// How much of a list a heading takes along it.
    nonisolated static func headingLength(along listAxis: Axis) -> CGFloat { listAxis == .vertical ? headingHeight : headingWidth }

    /// The same list every time: the items spread over the groups, the last group empty.
    /// Ids of items and groups start at `firstID`, so two lists in one window never share one.
    nonisolated static func sample(items count: Int, groups groupCount: Int, heights: DemoHeights = .mixed, firstID: Int = 0) -> [DemoGroup] {
        let filled = max(1, groupCount - 1)
        return (0..<groupCount).map { group in
            let numbers = group < filled ? Array(count * group / filled ..< count * (group + 1) / filled) : []
            return DemoGroup(id: firstID + group, name: "Group \(group + 1)", items: numbers.map { number in
                DemoItem(id: firstID + number, height: heights.height(of: number), hue: DemoItem.hue(of: number))
            })
        }
    }
}

/// The two lists of the window, as plain values.
nonisolated struct DemoLists: Equatable, Sendable {
    var firstList: [DemoGroup]
    var secondList: [DemoGroup]

    static func sample(heights: DemoHeights = .mixed) -> DemoLists {
        DemoLists(
            firstList: DemoGroup.sample(items: 10_000, groups: 20, heights: heights),
            secondList: DemoGroup.sample(items: 10, groups: 3, heights: heights, firstID: 100_000)
        )
    }

    var itemCount: Int { (firstList + secondList).reduce(0) { $0 + $1.items.count } }

    /// The rules of the app, for the cases that have them: an item goes on to a later group and never back, a group takes
    /// no item from another one once it holds its limit, and pinned items stay on top of their group.
    func allowsMove(_ item: DemoItem, _ move: LazyReorderMove<Int, Int>) -> Bool {
        let groups = firstList + secondList
        guard let from = groups.firstIndex(where: { $0.id == move.source.groupID }),
              let to = groups.firstIndex(where: { $0.id == move.destination.groupID }),
              to >= from
        else { return false }
        if to != from, let limit = groups[to].itemLimit, groups[to].items.count >= limit { return false }
        // The index counts without the item itself, so the count does too.
        let pinnedCount = groups[to].items.count { $0.isPinned && $0.id != item.id }
        return item.isPinned ? move.destination.indexInGroup <= pinnedCount : move.destination.indexInGroup >= pinnedCount
    }

    /// Takes an item out and puts it before another one, or at the end of the group.
    /// Returns whether the order is another one now. It is not when the item is dropped on its own
    /// place, or when the item, the group or the other item is not there.
    mutating func move(_ id: Int, toGroup group: Int, before next: Int?) -> Bool {
        guard id != next, let from = place(of: id),
              let target = groupPlace(group),
              next == nil || self[target.list][target.group].items.contains(where: { $0.id == next })
        else { return false }
        let rows = self[from.list][from.group].items
        if from.list == target.list, from.group == target.group, next == (from.index + 1 < rows.count ? rows[from.index + 1].id : nil) { return false }
        let item = self[from.list][from.group].items.remove(at: from.index)
        let index = next.flatMap { next in self[target.list][target.group].items.firstIndex { $0.id == next } }
        self[target.list][target.group].items.insert(item, at: index ?? self[target.list][target.group].items.count)
        return true
    }

    /// Returns whether there was something to change.
    mutating func apply(_ change: ChangeWhileHeld) -> Bool {
        switch change {
        case .height(let id):
            guard let place = place(of: id) else { return false }
            return setHeight(self[place.list][place.group].items[place.index].height < 100 ? 120 : 40, of: id)
        case .delete(let id):
            guard let place = place(of: id) else { return false }
            self[place.list][place.group].items.remove(at: place.index)
        case .add(let id):
            guard let place = place(of: id), let last = (firstList + secondList).flatMap(\.items).map(\.id).max() else { return false }
            let item = DemoItem(id: last + 1, height: 40, hue: DemoItem.hue(of: last + 1))
            self[place.list][place.group].items.insert(item, at: place.index + 1)
        }
        return true
    }

    /// Returns whether the item is there.
    mutating func setHeight(_ height: CGFloat, of id: Int) -> Bool {
        guard let place = place(of: id) else { return false }
        self[place.list][place.group].items[place.index].height = height
        return true
    }

    struct Place: Equatable, Sendable {
        let list: WritableKeyPath<DemoLists, [DemoGroup]> & Sendable
        let group: Int
        let index: Int
    }

    func place(of id: Int) -> Place? {
        for list in Self.all {
            for (group, value) in self[list].enumerated() {
                if let index = value.items.firstIndex(where: { $0.id == id }) { return Place(list: list, group: group, index: index) }
            }
        }
        return nil
    }

    private func groupPlace(_ id: Int) -> (list: WritableKeyPath<DemoLists, [DemoGroup]> & Sendable, group: Int)? {
        for list in Self.all {
            if let group = self[list].firstIndex(where: { $0.id == id }) { return (list, group) }
        }
        return nil
    }

    private static let all: [WritableKeyPath<DemoLists, [DemoGroup]> & Sendable] = [\.firstList, \.secondList]

    private subscript(list: WritableKeyPath<DemoLists, [DemoGroup]>) -> [DemoGroup] {
        get { self[keyPath: list] }
        set { self[keyPath: list] = newValue }
    }
}
