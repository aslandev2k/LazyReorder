import AppKit
// Not @testable: what an app can write for lists side by side.
import LazyReorder
import SwiftUI
import Testing

private struct Board: View {
    @State var columns = [Part(id: 1, items: [Item(id: 1)]), Part(id: 2, items: [])]

    var body: some View {
        HStack {
            ForEach(columns) { column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(column.items, in: column.id, canDrag: { $0.id != 3 }, canDrop: { !$0.hasField }) { item in Text("Item \(item.id)") }
                    }
                }
            }
            ForEach($columns) { $column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach($column.items, in: column.id, canDrag: { $0.wrappedValue.id != 3 }, canDrop: { !$0.wrappedValue.hasField }) { $item in Text("Item \(item.id)") } empty: { Text("No items") }
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, in: columns.map(\.id), isEnabled: columns.count > 1) { move in move.apply(to: &columns, items: \.items) }
    }
}

struct TwoListsUseTests {
    @Test func aBoardShows() {
        let view = NSHostingView(rootView: Board())
        view.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        view.layoutSubtreeIfNeeded()
        #expect(view.fittingSize.width > 0)
    }
}
