import SwiftUI

/// The items of a group as the app gave them, also those that are not built. Nothing is copied, but for a
/// list of bindings: see `read`.
struct GroupItems<ItemID: Hashable> {
    let count: Int
    /// By the place in the group, from 0.
    let id: (Int) -> ItemID
    let item: (Int) -> Any
    /// Whether the app lets an item be dragged, asked anew each time.
    private(set) var canDrag: (Int) -> Bool = { _ in true }
    /// Whether an item of another group may be dropped here. `nil`: every one.
    var acceptsDrop: ((Any) -> Bool)?
    /// The app's own bindings, when it gave a list of them, which was read.
    let binding: ((Int) -> any BoundItem)?

    init<Data: RandomAccessCollection>(_ data: Data) where Data.Element: Identifiable, Data.Element.ID == ItemID {
        binding = nil
        count = data.count
        id = { data[data.index(data.startIndex, offsetBy: $0)].id }
        item = { data[data.index(data.startIndex, offsetBy: $0)] }
    }

    /// - Parameter items: with their ids, in their order.
    private init(read items: [(id: ItemID, item: Any, binding: any BoundItem)]) {
        binding = { items[$0].binding }
        count = items.count
        id = { items[$0].id }
        item = { items[$0].item }
    }

    /// Looks from each hint outwards, by turns: beside one of them an item is found at once, however long the group is.
    /// No id is read twice, so a wrong hint costs little.
    /// - Parameters:
    ///   - hints: where it was, where one beside it is, or a guess. They may be wrong.
    ///   - reach: how far from each hint to look at most.
    func index(of wanted: ItemID, near hints: Int..., or guesses: [Int] = [], reach: Int = .max) -> Int? {
        #if DEBUG
        let id = { IDReads.count += 1; return id($0) }
        #endif
        guard count > 0 else { return nil }
        var starts: [Int] = []
        for hint in hints + guesses {
            let start = min(max(hint, 0), count - 1)
            guard !starts.contains(start) else { continue }
            if id(start) == wanted { return start }
            starts.append(start)
        }
        // What was read around each of them. Two that meet stop there.
        var read = starts.sorted().map { $0..<$0 + 1 }, isDone = false, steps = 0
        while !isDone, steps < reach {
            isDone = true
            steps += 1
            for part in read.indices {
                let (above, below) = (read[part].lowerBound - 1, read[part].upperBound)
                if above >= (part > 0 ? read[part - 1].upperBound : 0) {
                    if id(above) == wanted { return above }
                    read[part] = above..<read[part].upperBound
                    isDone = false
                }
                if below < (part + 1 < read.count ? read[part + 1].lowerBound : count) {
                    if id(below) == wanted { return below }
                    read[part] = read[part].lowerBound..<below + 1
                    isDone = false
                }
            }
        }
        return nil
    }
}

#if DEBUG
/// How many ids were read to find items: a test counts them.
enum IDReads { static var count = 0 }
#endif

extension GroupItems {
    /// - Parameter data: what this was made of.
    func withCanDrag<Data: RandomAccessCollection>(_ canDrag: ((Data.Element) -> Bool)?, in data: Data) -> Self
    where Data.Element: Identifiable, Data.Element.ID == ItemID {
        guard let canDrag else { return self }
        var items = self
        items.canDrag = { [id, item, binding] index in
            // The place that a binding of a list stands for may be gone: it is asked about as it was read.
            if let binding { return (binding(index).fixed(to: item(index)) as? Data.Element).map(canDrag) ?? true }
            // A binding is read as it is now: the item may be gone, which is found out elsewhere.
            guard index < data.count else { return true }
            let item = data[data.index(data.startIndex, offsetBy: index)]
            return item.id != id(index) || canDrag(item)
        }
        return items
    }

    /// The items as they are now, also when the app gives a binding: one read later could ask for items
    /// that are gone, and its elements are bindings, not items.
    ///
    /// A list of bindings, as `$items.filter { ... }` gives, is read once, here: each binding stands for a place
    /// in the app's data, where another item, or none, may be later.
    static func read<Data: RandomAccessCollection>(from data: Data) -> Self where Data.Element: Identifiable, Data.Element.ID == ItemID {
        // Before the elements are looked at: those of a binding are bindings too.
        if let items = (data as? any BoundItems)?.items() as? Self { return items }
        if Data.Element.self is any BoundItem.Type {
            return Self(read: data.compactMap { element in (element as? any BoundItem).map { (element.id, $0.item, $0) } })
        }
        return Self(data)
    }
}

private protocol BoundItems {
    func items() -> Any
}

extension Binding: BoundItems where Value: RandomAccessCollection, Value.Element: Identifiable {
    func items() -> Any { GroupItems(wrappedValue) }
}

extension GroupItems {
    /// The same items, with what the app says of an item that comes from another group.
    /// - Parameter acceptsDrop: `nil`: the group takes every item.
    func withAcceptsDrop<Element>(_ acceptsDrop: ((Element) -> Bool)?) -> Self {
        guard let acceptsDrop else { return self }
        var items = self
        items.acceptsDrop = { held in
            if let item: Element = Self.element(held) { return acceptsDrop(item) }
            // There is nothing the app could be asked.
            #if DEBUG
            ItemTypeMismatch.warn(held, Element.self)
            #endif
            return false
        }
        return items
    }

    /// The held item as the elements of this group are: a binding where the app gave one.
    private static func element<Element>(_ held: Any) -> Element? {
        held as? Element ?? (Element.self as? any BoundItem.Type)?.bound(held) as? Element
    }
}

#if DEBUG
enum ItemTypeMismatch {
    /// How often it was told: a test counts it.
    private(set) static var count = 0
    private(set) static var allowsMoveWarningCount = 0

    static func warnOfItemInAllowsMove(_ held: Any, _ wanted: Any.Type) {
        guard allowsMoveWarningCount == 0 else { return }
        allowsMoveWarningCount += 1
        print("LazyReorder: an item of the type \(type(of: held)) was dragged in a container for \(wanted). Its allowsMove can't be asked about it, so the item goes nowhere but back to its own place.")
    }

    static func warn(_ held: Any, _ wanted: Any.Type) {
        guard count == 0 else { return }
        count += 1
        print("LazyReorder: an item of the type \(type(of: held)) came to a group of \(wanted). Its acceptsDrop can't be asked about it, so the group takes no such item.")
    }
}
#endif
