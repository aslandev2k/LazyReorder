import SwiftUI

/// The items of a group as the app gave them, also those that are not built. Nothing is copied.
struct GroupItems<ItemID: Hashable> {
    let count: Int
    /// By the place in the group, from 0.
    let id: (Int) -> ItemID
    let item: (Int) -> Any
    /// Whether the app lets an item be dragged, asked anew each time.
    private(set) var canDrag: (Int) -> Bool = { _ in true }

    init<Data: RandomAccessCollection>(_ data: Data) where Data.Element: Identifiable, Data.Element.ID == ItemID {
        count = data.count
        id = { data[data.index(data.startIndex, offsetBy: $0)].id }
        item = { data[data.index(data.startIndex, offsetBy: $0)] }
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
        items.canDrag = { [id] index in
            // A binding is read as it is now: the item may be gone, which is found out elsewhere.
            guard index < data.count else { return true }
            let item = data[data.index(data.startIndex, offsetBy: index)]
            return item.id != id(index) || canDrag(item)
        }
        return items
    }

    /// The items as they are now, also when the app gives a binding: one read later could ask for items
    /// that are gone, and its elements are bindings, not items.
    static func of<Data: RandomAccessCollection>(_ data: Data) -> Self where Data.Element: Identifiable, Data.Element.ID == ItemID {
        (data as? any BoundItems)?.items() as? Self ?? Self(data)
    }
}

private protocol BoundItems {
    func items() -> Any
}

extension Binding: BoundItems where Value: RandomAccessCollection, Value.Element: Identifiable {
    func items() -> Any { GroupItems(wrappedValue) }
}
