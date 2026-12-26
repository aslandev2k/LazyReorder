import SwiftUI

/// The long list beside the short one.
struct DemoListsView: View {
    let model: DemoModel

    var body: some View {
        HStack(spacing: 0) {
            DemoListView(model: model, groups: model.long)
            if model.look.hasSecondList {
                Divider()
                DemoListView(model: model, groups: model.short)
                    .frame(width: model.look.secondWidth)
            }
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
    }
}

private struct DemoGroupRows: View {
    let model: DemoModel
    let group: DemoGroup

    var body: some View {
        let marked = model.markedItem
        let rows = ForEach(group.items) { item in
            DemoRow(item: item, look: model.look.rows, isMarked: item.id == marked, built: model.built)
        }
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
    let look: DemoLook.Rows
    let isMarked: Bool
    let built: BuiltItems
    @State private var token = BuiltItems.Token()

    var body: some View {
        let _ = token.evaluated(in: built)
        DemoRowContent(item: item, look: look)
            .frame(maxWidth: .infinity, minHeight: item.height, maxHeight: item.height, alignment: .leading)
            .background(isMarked ? MarkedPixels.color : Color(hue: item.hue, saturation: 0.5, brightness: 0.5).opacity(0.35))
            .onAppear { token.appeared() }
            .onDisappear { token.disappeared() }
    }
}

private struct DemoRowContent: View {
    let item: DemoItem
    let look: DemoLook.Rows

    var body: some View {
        switch look {
        case .plain:
            Group {
                if item.isLocked { Label(item.title, systemImage: "lock.fill") } else { Text(item.title) }
            }
            .padding(.horizontal, 12)
        case .controls:
            ControlsRow(item: item)
        case .handle:
            HStack {
                Text(item.title)
                Spacer()
                Image(systemName: "line.3.horizontal")
                    .frame(width: 24, height: 24)
                    .accessibilityLabel("Handle of \(item.title)")
            }
            .padding(.horizontal, 12)
        }
    }
}

/// Everything in a row that a drag must leave alone.
private struct ControlsRow: View {
    let item: DemoItem
    @State private var clicks = 0
    @State private var text = ""

    var body: some View {
        HStack {
            Text(item.title)
            Spacer()
            TextField("Type here", text: $text)
                .accessibilityLabel("Text of \(item.title)")
                .frame(maxWidth: 160)
            Button("Clicked: \(clicks)") { clicks += 1 }
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        // The menu opens anywhere on the row.
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
        .contextMenu { Button("Set Clicks to 0") { clicks = 0 } }
    }
}

/// SwiftUI's own way to reorder, around both lists.
struct SystemReorder: ViewModifier {
    let model: DemoModel

    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), model.way == .system {
            content.reorderContainer(for: DemoItem.self, in: Int.self, isEnabled: !model.look.isDraggingOff) { difference in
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
