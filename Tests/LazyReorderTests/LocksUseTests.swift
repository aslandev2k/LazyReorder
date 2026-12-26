import AppKit
// Not @testable: what an app can write.
import LazyReorder
import SwiftUI
import Testing

private struct LocksUse: View {
    @State private var items = [Item(id: 1), Item(id: 2)]
    @State private var groups = [Part(id: 1, items: [Item(id: 1)])]
    var isReadOnly = false

    var body: some View {
        VStack {
            ScrollView {
                LazyVStack {
                    LazyReorderForEach(items, canDrag: { !$0.hasField }) { item in
                        HStack { Text("Item \(item.id)"); Spacer(); Image(systemName: "line.3.horizontal").lazyReorderHandle() }
                    }
                }
            }
            .lazyReorderContainer(for: Item.self, isEnabled: !isReadOnly) { move in move.apply(to: &items) }
            ScrollView {
                LazyVStack {
                    LazyReorderForEach($items, canDrag: { !$0.wrappedValue.hasField }) { $item in Text("Item \(item.id)") }
                }
            }
            .lazyReorderContainer(for: Item.self, isEnabled: !isReadOnly, ripple: false) { move in move.apply(to: &items) } picture: { Text("Item \($0.id)") }
            ScrollView {
                LazyVStack {
                    ForEach(groups) { group in
                        LazyReorderForEach(group.items, in: group.id, canDrag: { !$0.hasField }) { Text("Item \($0.id)") }
                    }
                }
            }
            .lazyReorderContainer(for: Item.self, in: groups.map(\.id), isEnabled: !isReadOnly) { move in move.apply(to: &groups, items: \.items) }
        }
    }
}

struct LocksUseTests {
    @Test func anAppCanLockItemsAndTurnDraggingOff() {
        for isReadOnly in [false, true] {
            let view = NSHostingView(rootView: LocksUse(isReadOnly: isReadOnly))
            view.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
            view.layoutSubtreeIfNeeded()
            #expect(view.fittingSize.width > 0)
        }
    }
}
