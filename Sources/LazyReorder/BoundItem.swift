import SwiftUI

/// What a list of bindings has in it.
protocol BoundItem {
    var item: Any { get }
    static func bound(_ item: Any) -> Any?
    /// The same binding, but it gives this item, or what was set through it since, and never reads the app's data.
    /// So when the app refuses or changes a value that is set, the row shows the value as it was set until its group is
    /// evaluated again.
    func fixed(to item: Any) -> Any?
}

extension Binding: BoundItem {
    var item: Any { wrappedValue }
    static func bound(_ item: Any) -> Any? { (item as? Value).map { Binding.constant($0) } }

    func fixed(to item: Any) -> Any? {
        guard let item = item as? Value else { return nil }
        let kept = ValueBox(item)
        return Binding(get: { kept.value }, set: { new, transaction in
            kept.value = new
            self.transaction(transaction).wrappedValue = new
        })
    }
}

private final class ValueBox<Value> {
    var value: Value
    init(_ value: Value) { self.value = value }
}
