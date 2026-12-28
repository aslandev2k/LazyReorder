import LazyReorder
import SwiftUI

/// The first list beside the second one.
struct DemoListsView: View {
    let model: DemoModel

    var body: some View {
        HStack(spacing: 0) {
            DemoListView(model: model, groups: model.firstList)
            if model.look.hasSecondList {
                Divider()
                DemoListView(model: model, groups: model.secondList, hasHeadings: model.look.hasSecondHeadings)
                    .frame(width: model.look.secondWidth)
                    .lazyReorderStyle(dropLineColor: model.look.hasOwnLook ? .green : nil)
            }
        }
        .modifier(LibraryReorder(model: model, groups: (model.firstList + model.secondList).map(\.id)))
        // Each left out where the case has no look of its own, with no branch: that would give the lists a new identity.
        .lazyReorderStyle(
            dropLineColor: model.look.hasOwnLook ? .orange : nil, dropLineThickness: model.look.hasOwnLook ? 5 : nil,
            heldRowOpacityInList: model.look.hasOwnLook ? 0.15 : nil,
            targetedGroupBackgroundColor: model.look.hasOwnLook ? .blue.opacity(0.3) : nil,
            targetedGroupBackgroundCornerRadius: model.look.hasOwnLook ? 14 : nil,
            dropPulseColor: model.look.hasOwnLook ? .orange : nil, dropPulseCornerRadius: model.look.hasOwnLook ? 0 : nil
        )
        .modifier(SystemReorder(model: model))
        .environment(model.controls)
        .environment(model)
    }
}

/// One lazy list with fixed headings.
struct DemoListView: View {
    let model: DemoModel
    let groups: [DemoGroup]
    var hasHeadings = true

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: model.look.hasPinnedHeadings ? .sectionHeaders : []) {
                ForEach(groups) { group in
                    if model.look.hasPinnedHeadings {
                        Section {
                            DemoGroupRows(model: model, group: group)
                        } header: {
                            PinnedHeading(model: model, group: group)
                        }
                    } else {
                        if model.look.foldsGroups { FoldingHeading(model: model, group: group) } else if hasHeadings { heading(group) }
                        DemoGroupRows(model: model, group: group)
                    }
                }
            }
        }
        .scrollIndicators(model.showsScrollers ? .automatic : .never)
    }

    private func heading(_ group: DemoGroup) -> some View {
        Text(group.title)
            .font(.headline)
            .padding(.horizontal, 12)
            .frame(height: DemoGroup.headingHeight)
    }
}

/// A heading that stays in view, over the rows: so it hides them. The library is told of it.
private struct PinnedHeading: View {
    let model: DemoModel
    let group: DemoGroup

    var body: some View {
        if model.provider == .library {
            LazyReorderHeading(of: group.id) { title }
        } else {
            title
        }
    }

    private var title: some View {
        Text(group.title)
            .font(.headline)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: DemoGroup.headingHeight, maxHeight: DemoGroup.headingHeight, alignment: .leading)
            .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// A heading that opens and closes its group. The library is told of it, so that it can take an item.
private struct FoldingHeading: View {
    let model: DemoModel
    let group: DemoGroup

    var body: some View {
        if model.provider == .library {
            LazyReorderHeading(of: group.id) { title(isOpen: group.isOpen || $0.isOpenedByDrag) }
        } else {
            title(isOpen: group.isOpen)
        }
    }

    private func title(isOpen: Bool) -> some View {
        Button { model.toggle(group.id) } label: {
            HStack {
                Image(systemName: isOpen ? "chevron.down" : "chevron.right").frame(width: 12)
                Text(group.title)
            }
            .font(.headline)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: DemoGroup.headingHeight, maxHeight: DemoGroup.headingHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct DemoGroupRows: View {
    let model: DemoModel
    let group: DemoGroup

    var body: some View {
        if model.provider == .library {
            LazyReorderForEach(
                group.items, in: group.id, isOpen: model.look.foldsGroups ? group.isOpen : nil, canDrag: { !$0.isLocked },
                acceptsDrop: group.takesItems ? nil : { _ in false }, row: row
            ) {
                if model.look.hasEmptyText {
                    Text("Drop an item here")
                        .foregroundStyle(.secondary)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            otherRows
        }
    }

    private func row(_ item: DemoItem) -> DemoRow {
        DemoRow(item: item, look: model.look.rows, mark: item.id == model.markedItem ? model.mark : nil, built: model.built)
    }

    @ViewBuilder private var otherRows: some View {
        let rows = ForEach(model.look.foldsGroups && !group.isOpen ? [] : group.items, content: row)
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), model.provider == .system {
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
    /// None: the item is not the one that is looked for.
    let mark: MarkedPixels.Mark?
    let built: BuiltRowCounter
    @State private var token = BuiltRowCounter.Token()

    var body: some View {
        let _ = token.noteEvaluated(in: built, item: item.id)
        DemoRowContent(item: item, look: look)
            .frame(maxWidth: .infinity, minHeight: item.height, maxHeight: item.height, alignment: .leading)
            .background(mark?.color ?? Color(hue: item.hue, saturation: 0.5, brightness: 0.5).opacity(0.35))
            .onAppear { token.noteAppeared() }
            .onDisappear { token.noteDisappeared() }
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
        case .menu:
            MenuRow(item: item)
        case .handle:
            HStack {
                Text(item.title)
                Spacer()
                Image(systemName: "line.3.horizontal")
                    .frame(width: 24, height: 24)
                    .accessibilityLabel("Handle of \(item.title)")
                    .lazyReorderHandle()
            }
            .padding(.horizontal, 12)
        }
    }
}

/// Everything in a row that a drag must leave alone.
private struct ControlsRow: View {
    let item: DemoItem
    @State private var clicks = 0
    @State private var rowClicks = 0
    @State private var text = ""
    @State private var isHovered = false
    @Environment(ControlLog.self) private var log: ControlLog?

    var body: some View {
        HStack {
            Text(item.title)
            if rowClicks > 0 { Text("\(rowClicks)").foregroundStyle(.secondary).accessibilityLabel("Clicks on the row: \(rowClicks)") }
            Spacer()
            TextField("Type here", text: $text)
                .accessibilityLabel("Text of \(item.title)")
                .frame(maxWidth: 160)
            if log?.itemWithoutButton != item.id {
                Button("Clicked: \(clicks)") {
                    clicks += 1
                    log?.buttonClicks[item.id, default: 0] += 1
                }
                .monospacedDigit()
            }
        }
        .padding(.horizontal, 12)
        // The menu opens anywhere on the row.
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
        // So that a row that lights up during a drag is seen.
        .background { if isHovered { Color.primary.opacity(0.15).padding(.horizontal, -12) } }
        .onHover {
            isHovered = $0
            log?.hover(item.id, $0)
        }
        .onTapGesture {
            rowClicks += 1
            log?.rowClicks[item.id, default: 0] += 1
        }
        .onChange(of: text) { log?.texts[item.id] = $1 }
        .contextMenu {
            Button("Set Clicks of \(item.title) to 0") {
                clicks = 0
                rowClicks = 0
            }
        }
    }
}

/// A row that can be moved without a drag, by its menu.
private struct MenuRow: View {
    let item: DemoItem
    @Environment(DemoModel.self) private var model: DemoModel?

    var body: some View {
        Text(item.title)
            .padding(.horizontal, 12)
            // The menu opens anywhere on the row.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(.rect)
            .contextMenu { if let model { DemoMoveMenu(model: model, itemID: item.id) } }
    }
}

/// Moves an item up, down, to the top or to another group.
struct DemoMoveMenu: View {
    let model: DemoModel
    let itemID: DemoItem.ID

    /// Read at each use: the lists may have changed since the menu was built.
    private var groups: [DemoGroup] { model.firstList + model.secondList }

    var body: some View {
        Button("Move Up") { move(stepsForwardInGroup: -1) }
        Button("Move Down") { move(stepsForwardInGroup: 1) }
        Button("Move to Top") {
            guard let group = groups.first(where: { $0.items.contains { $0.id == itemID } }) else { return }
            move(toGroupID: group.id, beforeItemID: group.items.first?.id)
        }
        ForEach(groups.filter { group in !group.items.contains { $0.id == itemID } }) { other in
            Button("Move to \(other.name)") { move(toGroupID: other.id, beforeItemID: nil) }
        }
    }

    private func move(stepsForwardInGroup steps: Int) {
        guard let move = LazyReorderMove(itemID: itemID, stepsForwardInGroup: steps, in: groups, items: \.items) else { return }
        model.perform(move)
    }

    private func move(toGroupID: DemoGroup.ID, beforeItemID: DemoItem.ID?) {
        guard let move = LazyReorderMove(itemID: itemID, toGroupID: toGroupID, beforeItemID: beforeItemID, in: groups, items: \.items) else { return }
        model.perform(move)
    }
}

/// The library's way to reorder, around both lists.
private struct LibraryReorder: ViewModifier {
    let model: DemoModel
    let groups: [DemoGroup.ID]

    func body(content: Content) -> some View {
        if model.provider == .library {
            if model.look.hasOwnPicture {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move) { item in
                    Label("Moving \(item.title)", systemImage: "hand.draw")
                        .padding(12)
                        .background(.tint, in: .capsule)
                        .foregroundStyle(.white)
                }
            } else if model.look.hasDecoratedPicture {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move) { _, rowPicture in
                    // The rows are partly clear: with a background the shadow falls from the row and not from its letters.
                    rowPicture.background(.background).shadow(radius: 8).scaleEffect(1.03).opacity(0.9)
                }
            } else if model.changesWhileHeld {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move)
                    .modifier(HoldWatch(model: model))
            } else {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move)
            }
        } else {
            content
        }
    }

    private func move(_ move: LazyReorderMove<DemoItem.ID, DemoGroup.ID>) {
        model.perform(move)
    }
}

/// Tells the model of a drag. The library tells the app of a drop only, so this looks at the mouse itself:
/// in the few cases that need it, never in a list that is measured.
private struct HoldWatch: ViewModifier {
    let model: DemoModel
    /// False again however the drag ends.
    @GestureState private var isHeld = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(DragGesture(minimumDistance: 4).updating($isHeld) { _, isHeld, _ in isHeld = true })
            .onChange(of: isHeld) { model.setHeld($1) }
    }
}

/// SwiftUI's own way to reorder, around both lists.
struct SystemReorder: ViewModifier {
    let model: DemoModel

    func body(content: Content) -> some View {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), model.provider == .system {
            content.reorderContainer(for: DemoItem.self, in: Int.self, isEnabled: model.look.isDraggingEnabled) { difference in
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
