import SwiftUI

extension GroupItems {
    /// The same items, with what the app says of an item that comes from another group.
    /// - Parameter canDrop: `nil`: the group takes every item.
    func taking<Element>(_ canDrop: ((Element) -> Bool)?) -> Self {
        guard let canDrop else { return self }
        var items = self
        items.canTake = { held in
            if let item: Element = Self.element(held) { return canDrop(item) }
            // There is nothing the app could be asked.
            #if DEBUG
            OtherType.tell(held, Element.self)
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
enum OtherType {
    /// How often it was told: a test counts it.
    private(set) static var count = 0

    static func tell(_ held: Any, _ wanted: Any.Type) {
        guard count == 0 else { return }
        count += 1
        print("LazyReorder: an item of the type \(type(of: held)) came to a group of \(wanted). Its canDrop can't be asked about it, so the group takes no such item.")
    }
}
#endif

/// What a list of bindings has in it.
protocol BoundItem {
    var item: Any { get }
    static func bound(_ item: Any) -> Any?
    /// The same binding, but it gives this item, or what was set through it since, and never reads the app's data.
    /// So when the app refuses or changes a value that is set, the row shows the value as it was set until its group is
    /// evaluated again.
    func keeping(_ item: Any) -> Any?
}

extension Binding: BoundItem {
    var item: Any { wrappedValue }
    static func bound(_ item: Any) -> Any? { (item as? Value).map { Binding.constant($0) } }

    func keeping(_ item: Any) -> Any? {
        guard let item = item as? Value else { return nil }
        let kept = Kept(item)
        return Binding(get: { kept.value }, set: { new, transaction in
            kept.value = new
            self.transaction(transaction).wrappedValue = new
        })
    }
}

private final class Kept<Value> {
    var value: Value
    init(_ value: Value) { self.value = value }
}
