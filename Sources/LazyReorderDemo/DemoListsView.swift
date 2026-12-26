import LazyReorder
import SwiftUI

/// The long list beside the short one.
struct DemoListsView: View {
    let model: DemoModel

    var body: some View {
        HStack(spacing: 0) {
            DemoListView(model: model, groups: model.long)
            Divider()
            DemoListView(model: model, groups: model.short)
        }
        .modifier(SystemReorder(model: model))
    }
}

/// One lazy list with fixed headings.
struct DemoListView: View {
    let model: DemoModel
    let groups: [DemoGroup]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(groups) { group in
                    Text(group.title)
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .frame(height: DemoGroup.headingHeight)
                    DemoGroupRows(model: model, group: group)
                }
            }
        }
        .scrollIndicators(model.showsScrollers ? .automatic : .never)
        .modifier(LibraryReorder(model: model))
    }
}

private struct DemoGroupRows: View {
    let model: DemoModel
    let group: DemoGroup

    var body: some View {
        if model.way == .library {
            LazyReorderForEach(group.items, in: group.id, row: row)
        } else {
            otherRows
        }
    }

    private func row(_ item: DemoItem) -> DemoRow {
        DemoRow(item: item, isMarked: item.id == model.markedItem, built: model.built)
    }

    @ViewBuilder private var otherRows: some View {
        let rows = ForEach(group.items, content: row)
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), model.way == .system {
            rows.reorderable(collectionID: group.id)
        } else {
            rows
        }
        #else
        rows
        #endif
    }
}

struct DemoRow: View {
    let item: DemoItem
    let isMarked: Bool
    let built: BuiltItems
    @State private var token = BuiltItems.Token()

    var body: some View {
        let _ = token.evaluated(in: built)
        Text(item.title)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: item.height, maxHeight: item.height, alignment: .leading)
            .background(isMarked ? MarkedPixels.color : Color(hue: item.hue, saturation: 0.5, brightness: 0.5).opacity(0.35))
            .onAppear { built.appeared() }
            .onDisappear { built.disappeared() }
    }
}

/// The library's way to reorder, around one list.
private struct LibraryReorder: ViewModifier {
    let model: DemoModel

    func body(content: Content) -> some View {
        if model.way == .library {
            content.lazyReorderContainer(for: DemoItem.self, in: DemoGroup.ID.self) { move in
                model.move(move.item, toGroup: move.group, before: move.before)
            }
        } else {
            content
        }
    }
}

/// SwiftUI's own way to reorder, around both lists.
struct SystemReorder: ViewModifier {
    let model: DemoModel

    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), model.way == .system {
            content.reorderContainer(for: DemoItem.self, in: Int.self) { difference in
                let next: Int? = switch difference.destination.position {
                case .before(let id): id
                case .end: nil
                }
                for id in difference.sources {
                    model.move(id, toGroup: difference.destination.collectionID, before: next)
                }
            }
            .onDragSessionUpdated { model.note($0.phase) }
        } else {
            content
        }
        #else
        content
        #endif
    }
}
