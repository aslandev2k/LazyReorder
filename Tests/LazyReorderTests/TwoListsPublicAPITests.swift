import AppKit
// Not @testable: what an app can write for lists side by side.
import LazyReorder
import SwiftUI
import Testing

private struct TwoListsAppView: View {
    @State var columns = [ItemGroup(id: 1, items: [Item(id: 1)]), ItemGroup(id: 2, items: [])]

    var body: some View {
        HStack {
            ForEach(columns) { column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(column.items, in: column.id, canDrag: { $0.id != 3 }, acceptsDrop: { !$0.isLocked }) { item in Text("Item \(item.id)") }
                    }
                }
            }
            ForEach($columns) { $column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach($column.items, in: column.id, canDrag: { $0.wrappedValue.id != 3 }, acceptsDrop: { !$0.wrappedValue.isLocked }) { $item in Text("Item \(item.id)") } empty: { Text("No items") }
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, in: columns.map(\.id), isEnabled: columns.count > 1) { move in move.apply(to: &columns, items: \.items) }
    }
}

struct TwoListsPublicAPITests {
    @Test func aBoardShows() {
        let view = NSHostingView(rootView: TwoListsAppView())
        view.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
        view.layoutSubtreeIfNeeded()
        #expect(view.fittingSize.width > 0)
    }
}
