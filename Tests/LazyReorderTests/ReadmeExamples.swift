// Not @testable: what an app can write.
import LazyReorder
import SwiftUI

/// Every example of the README, word for word: `PublicAPITests` compares them.
enum Readme {
    struct Item: Identifiable {
        let id: Int
        var title: String
    }

    struct ItemList: View {
        @State private var items = (1...10_000).map { Item(id: $0, title: "Item \($0)") }

        var body: some View {
            ScrollView {
                LazyVStack {
                    LazyReorderForEach(items) { item in
                        Text(item.title).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    }
                }
            }
            .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
        }
    }

    final class Store {
        var order = Array(1...20)

        func move(_ item: Int, before next: Int?) {
            order.removeAll { $0 == item }
            order.insert(item, at: next.flatMap(order.firstIndex) ?? order.endIndex)
        }
    }

    struct StoreList: View {
        let store = Store()

        var body: some View {
            ScrollView { LazyVStack { LazyReorderForEach(store.order.map { Item(id: $0, title: "Item \($0)") }) { Text($0.title) } } }
                .lazyReorderContainer(for: Item.self) { move in
                    store.move(move.itemID, before: move.nextItemID)
                }
        }
    }
}

/// The items of the other examples have more to say.
extension Readme {
    enum More {
        struct Item: Identifiable {
            let id: Int
            var title = "Title"
            var isDraft = false
            var isLocked = false
        }

        struct Part: Identifiable {
            let id: Int
            var title = "Part"
            var items: [Item]
            var isOpen = true
        }

        struct Row: View {
            let item: Item
            var body: some View { Text(item.title) }
        }

        static let parts = [Part(id: 1, items: [Item(id: 1), Item(id: 2, isLocked: true)]), Part(id: 2, items: [])]

        struct Groups: View {
            @State private var groups = parts

            var body: some View {
                ScrollView {
                    LazyVStack {
                        ForEach(groups) { group in
                            Text(group.title)
                            LazyReorderForEach(group.items, in: group.id) { item in
                                Row(item: item)
                            } empty: {
                                Text("No items").frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                    move.apply(to: &groups, items: \.items)
                }
            }
        }

        struct ClosedGroups: View {
            @State private var groups = parts

            var body: some View {
                ScrollView {
                    LazyVStack(alignment: .leading) {
                        ForEach($groups) { $group in
                            LazyReorderHeading(of: group.id) { heading in
                                Button {
                                    group.isOpen.toggle()
                                } label: {
                                    Label(group.title, systemImage: group.isOpen || heading.isOpenedByDrag ? "chevron.down" : "chevron.right")
                                        .bold(heading.isTargeted)
                                }
                                .buttonStyle(.plain)
                            }
                            LazyReorderForEach(group.items, in: group.id, isOpen: group.isOpen) { item in
                                Row(item: item)
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                    move.apply(to: &groups, items: \.items)
                    // Dropped on the heading: open that group, to show where the item went.
                    if move.wasDroppedOnHeading, let index = groups.firstIndex(where: { $0.id == move.groupID }) {
                        groups[index].isOpen = true
                    }
                }
                .lazyReorderHeadingBehavior(opensGroupAfter: .seconds(1), closesGroup: .whenDragEnds, acceptsDrop: true)
            }
        }

        struct PinnedHeadings: View {
            @State private var groups = parts

            var body: some View {
                ScrollView {
                    LazyVStack(pinnedViews: .sectionHeaders) {
                        ForEach(groups) { group in
                            Section {
                                LazyReorderForEach(group.items, in: group.id) { item in
                                    Row(item: item)
                                }
                            } header: {
                                LazyReorderHeading(of: group.id) {
                                    Text(group.title).frame(maxWidth: .infinity, alignment: .leading).background(.background)
                                }
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                    move.apply(to: &groups, items: \.items)
                }
            }
        }

        struct PinnedHeading: View {
            @State private var items = parts[0].items

            var body: some View {
                ScrollView {
                    LazyVStack(pinnedViews: .sectionHeaders) {
                        Section {
                            LazyReorderForEach(items) { item in
                                Row(item: item)
                            }
                        } header: {
                            LazyReorderHeading {
                                Text("All items").frame(maxWidth: .infinity, alignment: .leading).background(.background)
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
            }
        }

        struct Columns: View {
            @State private var columns = parts

            var body: some View {
                HStack {
                    ForEach(columns) { column in
                        ScrollView {
                            LazyVStack {
                                LazyReorderForEach(column.items, in: column.id, acceptsDrop: { !$0.isDraft }) { item in
                                    Row(item: item)
                                }
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
                    move.apply(to: &columns, items: \.items)
                }
            }
        }

        struct FocusAcross: View {
            @State private var columns = parts
            @FocusState private var focus: Item.ID?

            var body: some View {
                HStack {
                    ForEach(columns) { column in
                        ScrollView {
                            LazyVStack {
                                LazyReorderForEach(column.items, in: column.id) { item in
                                    // A drag that starts on the field belongs to the field.
                                    HStack {
                                        Text("\(item.id)").frame(width: 40)
                                        TextField("", text: .constant(item.title)).focused($focus, equals: item.id)
                                    }
                                }
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
                    let was = focus
                    move.apply(to: &columns, items: \.items)
                    Task { focus = was }
                }
            }
        }

        struct Locks: View {
            @State private var items = parts[0].items
            var isReadOnly = false

            var body: some View {
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(items, canDrag: { !$0.isLocked }) { item in
                            HStack {
                                Text(item.title)
                                Spacer()
                                Image(systemName: "line.3.horizontal")
                                    .frame(width: 24, height: 24)
                                    .lazyReorderHandle()
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, isEnabled: !isReadOnly) { move in move.apply(to: &items) }
            }
        }

        struct OwnPicture: View {
            @State private var items = parts[0].items

            var body: some View {
                ScrollView { LazyVStack { LazyReorderForEach(items) { Row(item: $0) } } }
                    .lazyReorderContainer(for: Item.self, showsDropPulse: false) { move in
                        move.apply(to: &items)
                    } preview: { item in
                        Text(item.title).padding(8).background(.tint, in: .capsule)
                    }
            }
        }
    }
}
