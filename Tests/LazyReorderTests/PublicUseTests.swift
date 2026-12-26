import AppKit
// Not @testable: what an app can write, as the README shows it.
import LazyReorder
import SwiftUI
import Testing

private struct PlainUse: View {
    @State private var items = [Item(id: 1), Item(id: 2)]

    var body: some View {
        ScrollView {
            LazyVStack {
                LazyReorderForEach(items) { item in Text("Item \(item.id)") }
            }
        }
        .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
    }
}

private struct FullUse: View {
    @State private var groups = [Part(id: 1, items: [Item(id: 1)]), Part(id: 2, items: [])]

    var body: some View {
        HStack {
            list.lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                move.apply(to: &groups, items: \.items)
            }
            list.lazyReorderContainer(for: Item.self, in: groups.map(\.id), ripple: false) { move in
                move.apply(to: &groups, items: \.items)
            } picture: { item in Text("Item \(item.id)") }
            ScrollView { LazyVStack { LazyReorderForEach(groups[0].items) { Text("Item \($0.id)") } } }
                .lazyReorderContainer(for: Item.self, ripple: false) { move in
                    if move.before == nil { move.apply(to: &groups[0].items) }
                } picture: { item in Text("Item \(item.id)") }
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack {
                ForEach(groups) { group in
                    LazyReorderForEach(group.items, in: group.id) { item in Text("Item \(item.id)") } empty: {
                        Text("No items").frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

struct PublicUseTests {
    @Test func theExamplesOfTheReadmeShow() {
        for view in [NSHostingView(rootView: PlainUse()), NSHostingView(rootView: FullUse())] as [NSView] {
            view.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
            view.layoutSubtreeIfNeeded()
            #expect(view.fittingSize.width > 0)
        }
    }
}
