import LazyReorder
import SwiftUI

/// The first list beside the second one. Two horizontal lists are one above the other, and so are a tray of cards and a
/// list of rows.
struct DemoListsView: View {
    let model: DemoModel
    @State private var isNarrow = false

    /// Of the case, but downward where the case turns its list and there is little room.
    private var listAxis: Axis { model.look.turnsWhenNarrow && isNarrow ? .vertical : model.look.listAxis }

    var body: some View {
        Group {
            if model.look.hasTray {
                VStack(spacing: 0) { trayAndList }
            } else if listAxis == .vertical {
                HStack(spacing: 0) { lists }
            } else {
                VStack(spacing: 0) {
                    lists
                    Spacer(minLength: 0)
                }
            }
        }
        .modifier(LibraryReorder(model: model, groups: (model.firstList + model.secondList).map(\.id), listAxis: listAxis))
        // Each left out where the case has no look of its own, with no branch: that would give the lists a new identity.
        .lazyReorderStyle(
            dropLineColor: model.look.hasOwnLook ? .orange : nil, dropLineThickness: model.look.hasOwnLook ? 5 : nil,
            heldRowOpacityInList: model.look.hasOwnLook ? 0.15 : nil,
            targetedGroupBackgroundColor: model.look.hasReactions ? .clear : model.look.hasOwnLook ? .blue.opacity(0.3) : nil,
            targetedGroupBackgroundCornerRadius: model.look.hasOwnLook ? 14 : nil,
            dropPulseColor: model.look.hasOwnLook ? .orange : nil, dropPulseCornerRadius: model.look.hasOwnLook ? 0 : nil
        )
        .modifier(SystemReorder(model: model))
        .background { DragChangeReader(model: model) }
        .environment(model.controls)
        .environment(model)
        // Around the library, which goes by the direction of the text around it.
        .transformEnvironment(\.layoutDirection) { if model.look.isRightToLeft { $0 = .rightToLeft } }
        // The axis of the list and the container's change with this one value, so in one update.
        .onGeometryChange(for: Bool.self) { $0.size.width < 600 } action: { if model.look.turnsWhenNarrow { isNarrow = $0 } }
    }

    /// The tray says its axis itself: the container's is that of the list below it.
    @ViewBuilder private var trayAndList: some View {
        DemoListView(model: model, groups: model.firstList, hasHeadings: false, ownListAxis: .horizontal)
            .lazyReorderListAxis(.horizontal)
        Divider()
        DemoListView(model: model, groups: model.secondList, hasHeadings: false)
    }

    @ViewBuilder private var lists: some View {
        DemoListView(model: model, groups: model.firstList, hasHeadings: !model.look.turnsWhenNarrow, ownListAxis: listAxis)
        if model.look.hasSecondList {
            Divider()
            DemoListView(model: model, groups: model.secondList, hasHeadings: model.look.hasSecondHeadings)
                .frame(width: model.look.listAxis == .vertical ? model.look.secondWidth : nil)
                .lazyReorderStyle(dropLineColor: model.look.hasOwnLook ? .green : nil)
        }
    }
}

/// Reads what was told of the drag, as a view of an app does: so a measuring run pays for one.
private struct DragChangeReader: View {
    let model: DemoModel

    var body: some View {
        let _ = model.lastDragChange
        Color.clear
    }
}

/// One lazy list with fixed headings.
struct DemoListView: View {
    let model: DemoModel
    let groups: [DemoGroup]
    var hasHeadings = true
    /// `nil`: the one of the case.
    var ownListAxis: Axis?

    private var listAxis: Axis { ownListAxis ?? model.look.listAxis }

    private var pinnedViews: PinnedScrollableViews { model.look.hasPinnedHeadings ? .sectionHeaders : [] }

    var body: some View {
        Group {
            if listAxis == .vertical {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: pinnedViews) { groupViews }
                }
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0, pinnedViews: pinnedViews) { groupViews }
                }
                .frame(height: DemoItem.cardHeight)
            }
        }
        .scrollIndicators(model.showsScrollers ? .automatic : .never)
        .overlay {
            // Over the list, and takes no click from it: else it would not scroll at its edges.
            if model.look.hasReactions, model.provider == .library { ListBorder(groups: groups, log: model.reactions).allowsHitTesting(false) }
        }
    }

    private var groupViews: some View {
        ForEach(groups) { group in
            if model.look.hasPinnedHeadings {
                Section {
                    DemoGroupRows(model: model, group: group, listAxis: listAxis)
                } header: {
                    // Over the rows, so it hides them.
                    // A vertical list keeps its heading here as it was: `--scroll` measures it.
                    if model.look.foldsGroups && model.look.listAxis == .horizontal {
                        FoldingHeading(model: model, group: group).background(Color(nsColor: .windowBackgroundColor))
                    } else {
                        PinnedHeading(model: model, group: group)
                    }
                }
            } else {
                if model.look.foldsGroups { FoldingHeading(model: model, group: group) } else if hasHeadings { heading(group) }
                DemoGroupRows(model: model, group: group, listAxis: listAxis)
            }
        }
    }

    @ViewBuilder private func heading(_ group: DemoGroup) -> some View {
        let title = Text(group.title)
            .font(.headline)
            .padding(.horizontal, 12)
        if model.look.listAxis == .vertical {
            title.frame(height: DemoGroup.headingHeight)
        } else {
            title.modifier(HeadingSize(listAxis: .horizontal))
        }
    }
}

/// A heading is all across its list: above the rows of a vertical one, before the cards of a horizontal one.
private struct HeadingSize: ViewModifier {
    let listAxis: Axis

    func body(content: Content) -> some View {
        if listAxis == .vertical {
            content.frame(maxWidth: .infinity, minHeight: DemoGroup.headingHeight, maxHeight: DemoGroup.headingHeight, alignment: .leading)
        } else {
            content.frame(minWidth: DemoGroup.headingWidth, maxWidth: DemoGroup.headingWidth, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// A border around a list while the held item is over one of its groups: red where that group refuses it.
private struct ListBorder: View {
    let groups: [DemoGroup]
    let log: ReactionLog

    var body: some View {
        ZStack {
            ForEach(groups) { group in
                LazyReorderGroupReader(of: group.id) { held in
                    let isTargeted = held.isTargeted, accepts = held.acceptsHeldItem
                    let _ = log.noteGroup(isTargeted: isTargeted)
                    RoundedRectangle(cornerRadius: 8).strokeBorder(isTargeted ? accepts ? Color.accentColor : .red : .clear, lineWidth: 3)
                }
            }
        }
    }
}

/// What a heading is painted in while the item is over it: red where its group refuses it.
private func heldColor(_ heading: LazyReorderHeadingState) -> Color? {
    let isTargeted = heading.isTargeted, accepts = heading.acceptsHeldItem
    return isTargeted ? accepts ? .accentColor : .red : nil
}

/// A heading that stays in view, over the rows: so it hides them. The library is told of it.
private struct PinnedHeading: View {
    let model: DemoModel
    let group: DemoGroup

    var body: some View {
        if model.provider == .library {
            LazyReorderHeading(of: group.id) { heading in
                // All it can tell is read, and only paint follows.
                let color = model.look.hasReactions ? heldColor(heading) : nil
                let isOpened = model.look.hasReactions && heading.isOpenedByDrag
                title.foregroundStyle(color ?? Color.primary).opacity(isOpened ? 0.9 : 1)
            }
        } else {
            title
        }
    }

    private var title: some View {
        Text(group.title)
            .font(.headline)
            .padding(.horizontal, 12)
            .modifier(HeadingSize(listAxis: model.look.listAxis))
            .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// A heading that opens and closes its group. The library is told of it, so that it can take an item.
private struct FoldingHeading: View {
    let model: DemoModel
    let group: DemoGroup

    var body: some View {
        if model.provider == .library {
            LazyReorderHeading(of: group.id) { heading in
                // Read only by the case that shows it: what no view reads costs nothing.
                let isReacting = model.look.hasReactions
                let color = isReacting ? heldColor(heading) : nil
                title(isOpen: group.isOpen || heading.isOpenedByDrag, color: color)
            }
        } else {
            title(isOpen: group.isOpen)
        }
    }

    private func title(isOpen: Bool, color: Color? = nil) -> some View {
        Button { model.toggle(group.id) } label: {
            HStack {
                Image(systemName: isOpen ? "chevron.down" : "chevron.right").frame(width: 12)
                Text(group.title)
            }
            .font(.headline)
            .foregroundStyle(color ?? Color.primary)
            .padding(.horizontal, 12)
            .modifier(HeadingSize(listAxis: model.look.listAxis))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct DemoGroupRows: View {
    let model: DemoModel
    let group: DemoGroup
    let listAxis: Axis

    var body: some View {
        if model.provider == .library {
            LazyReorderForEach(
                // With reactions only a closed group takes by its heading, so that an empty one keeps its space.
                group.items, in: group.id, isOpen: model.look.foldsGroups && !(model.look.hasReactions && group.isOpen) ? group.isOpen : nil, canDrag: { !$0.isLocked },
                acceptsDrop: group.takesItems ? nil : { _ in false }, row: row
            ) {
                if model.look.hasReactions {
                    LazyReorderGroupReader(of: group.id) { held in
                        Text(held.isTargeted ? held.acceptsHeldItem ? "Let go to put it here" : "Not here" : "Drop an item here")
                            .foregroundStyle(held.isTargeted ? held.acceptsHeldItem ? Color.accentColor : .red : .secondary)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if model.look.hasEmptyText {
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
        DemoRow(
            item: item, look: model.look.rows, listAxis: listAxis, isInLibraryList: model.provider == .library, mark: item.id == model.markedItem ? model.mark : nil, built: model.built,
            reactions: model.look.hasReactions && model.provider == .library ? model.reactions : nil
        )
    }

    @ViewBuilder private var otherRows: some View {
        let rows = ForEach(model.look.foldsGroups && !group.isOpen ? [] : group.items, content: row)
        if model.provider == .system {
            rows.reorderable(collectionID: group.id)
        } else {
            rows
        }
    }
}

struct DemoRow: View {
    let item: DemoItem
    let look: DemoLook.Rows
    var listAxis = Axis.vertical
    /// Without the library a handle is only a picture: what the library does for it must not count as SwiftUI's own work.
    var isInLibraryList = true
    /// None: the item is not the one that is looked for.
    let mark: MarkedPixels.Mark?
    let built: BuiltRowCounter
    /// None: the row shows nothing of a drag.
    var reactions: ReactionLog?
    @State private var token = BuiltRowCounter.Token()

    var body: some View {
        let _ = token.noteEvaluated(in: built, item: item.id)
        DemoRowContent(item: item, look: look, isInLibraryList: isInLibraryList, listAxis: listAxis)
            .modifier(RowSize(item: item, listAxis: listAxis))
            .background(mark?.color ?? Color(hue: item.hue, saturation: 0.5, brightness: 0.5).opacity(0.35))
            .modifier(RowLight(item: item.id, log: reactions))
            .onAppear { token.noteAppeared() }
            .onDisappear { token.noteDisappeared() }
    }
}

/// A row of a vertical list, or a card of a horizontal one.
private struct RowSize: ViewModifier {
    let item: DemoItem
    let listAxis: Axis

    func body(content: Content) -> some View {
        if listAxis == .vertical {
            content.frame(maxWidth: .infinity, minHeight: item.height, maxHeight: item.height, alignment: .leading)
        } else {
            content.frame(width: item.cardWidth, height: DemoItem.cardHeight)
        }
    }
}

private struct RowLight: ViewModifier {
    let item: Int
    let log: ReactionLog?

    func body(content: Content) -> some View {
        if let log {
            // Over the row, as a background is not seen behind its fill. It takes no click.
            content.overlay { RowReaction(item: item, log: log).allowsHitTesting(false) }
        } else {
            content
        }
    }
}

/// A row lights up where the held item would land beside it: in the accent color, red where it is refused.
private struct RowReaction: View {
    let item: Int
    let log: ReactionLog

    var body: some View {
        LazyReorderRowReader { row in
            let isNearest = row.isNearestToPointer, edge = row.dropLineEdge
            let _ = log.noteRow(item, isNearest: isNearest, edge: edge)
            Rectangle().fill(isNearest ? edge != nil ? Color.accentColor : .red : .clear).opacity(edge == .top ? 0.2 : 0.15)
        }
    }
}

private struct DemoRowContent: View {
    let item: DemoItem
    let look: DemoLook.Rows
    let isInLibraryList: Bool
    let listAxis: Axis

    var body: some View {
        switch look {
        case .plain:
            Group {
                if item.isLocked { Label(item.title, systemImage: "lock.fill") }
                else if item.isPinned { Label(item.title, systemImage: "pin.fill") }
                else { Text(item.title) }
            }
            // A card can be narrow.
            .padding(.horizontal, listAxis == .vertical ? 12 : 2)
            .multilineTextAlignment(listAxis == .vertical ? .leading : .center)
        case .controls:
            ControlsRow(item: item)
        case .menu:
            MenuRow(item: item)
        case .handle:
            HStack {
                Text(item.title)
                Spacer()
                if isInLibraryList { handle.lazyReorderHandle() } else { handle }
            }
            .padding(.horizontal, 12)
        }
    }

    private var handle: some View {
        Image(systemName: "line.3.horizontal")
            .frame(width: 24, height: 24)
            .accessibilityLabel("Handle of \(item.title)")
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
    let listAxis: Axis

    func body(content: Content) -> some View {
        if model.provider == .library {
            if model.look.hasOwnPicture {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, listAxis: listAxis, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move, allowsMove: allowsMove, onDragChange: model.note) { item in
                    Label("Moving \(item.title)", systemImage: "hand.draw")
                        .padding(12)
                        .background(.tint, in: .capsule)
                        .foregroundStyle(.white)
                }
            } else if model.look.hasDecoratedPicture {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, listAxis: listAxis, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move, allowsMove: allowsMove, onDragChange: model.note) { _, rowPicture in
                    // The rows are partly clear: with a background the shadow falls from the row and not from its letters.
                    rowPicture.background(.background).shadow(radius: 8).scaleEffect(1.03).opacity(0.9)
                }
            } else if model.look.hasOwnLine {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, listAxis: listAxis, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move, allowsMove: allowsMove, onDragChange: model.note, dropLine: { line in
                    Rectangle().frame(width: line.length, height: 2).overlay(alignment: .leading) { Circle().frame(width: 8, height: 8) }
                        .foregroundStyle(.tint)
                })
            } else {
                content.lazyReorderContainer(for: DemoItem.self, in: groups, listAxis: listAxis, isEnabled: model.look.isDraggingEnabled, showsDropPulse: model.look.hasPulse, move: move, allowsMove: allowsMove, onDragChange: model.note)
            }
        } else {
            content
        }
    }

    private func move(_ move: LazyReorderMove<DemoItem.ID, DemoGroup.ID>) {
        model.perform(move)
    }

    /// `nil` but for the cases with rules: the others, and the measuring runs, give the library none.
    private var allowsMove: ((DemoItem, LazyReorderMove<DemoItem.ID, DemoGroup.ID>) -> Bool)? {
        model.look.hasMoveRules ? { model.lists.allowsMove($0, $1) } : nil
    }
}

/// SwiftUI's own way to reorder, around both lists.
struct SystemReorder: ViewModifier {
    let model: DemoModel

    func body(content: Content) -> some View {
        if model.provider == .system {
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
    }
}
