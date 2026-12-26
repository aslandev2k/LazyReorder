import SwiftUI

/// The items of a group as the app gave them, also those that are not built. Nothing is copied, but for a
/// list of bindings: see `of`.
struct GroupItems<ItemID: Hashable> {
    let count: Int
    /// By the place in the group, from 0.
    let id: (Int) -> ItemID
    let item: (Int) -> Any
    /// Whether the app lets an item be dragged, asked anew each time.
    private(set) var canDrag: (Int) -> Bool = { _ in true }
    /// Whether an item of another group may be dropped here. `nil`: every one.
    var canTake: ((Any) -> Bool)?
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

    /// Looks from one place outwards: next to it an item is found at once, however long the group is.
    /// - Parameter hint: where it was, or where one beside it is. It may be wrong.
    func index(of wanted: ItemID, near hint: Int) -> Int? {
        guard count > 0 else { return nil }
        let start = min(max(hint, 0), count - 1)
        for step in 0..<count {
            let above = start - step, below = start + step + 1
            if above < 0, below >= count { return nil }
            if above >= 0, id(above) == wanted { return above }
            if below < count, id(below) == wanted { return below }
        }
        return nil
    }
}

extension GroupItems {
    /// - Parameter data: what this was made of.
    func allowing<Data: RandomAccessCollection>(_ canDrag: ((Data.Element) -> Bool)?, in data: Data) -> Self
    where Data.Element: Identifiable, Data.Element.ID == ItemID {
        guard let canDrag else { return self }
        var items = self
        items.canDrag = { [id, item, binding] index in
            // The place that a binding of a list stands for may be gone: it is asked about as it was read.
            if let binding { return (binding(index).keeping(item(index)) as? Data.Element).map(canDrag) ?? true }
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
    static func of<Data: RandomAccessCollection>(_ data: Data) -> Self where Data.Element: Identifiable, Data.Element.ID == ItemID {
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
