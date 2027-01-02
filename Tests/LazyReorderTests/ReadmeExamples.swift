// Not @testable: what an app can write.
import LazyReorder
import SwiftUI

/// Every example of the two READMEs, word for word: `PublicAPITests` compares them.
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

    struct CardList: View {
        @State private var items = (1...10_000).map { Item(id: $0, title: "Card \($0)") }

        var body: some View {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    LazyReorderForEach(items) { item in
                        Text(item.title).frame(width: 160, height: 80).background(.quaternary, in: .rect(cornerRadius: 8))
                    }
                }
            }
            .lazyReorderContainer(for: Item.self, listAxis: .horizontal) { move in move.apply(to: &items) }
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
                    store.move(move.itemID, before: move.destination.nextItemID)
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
            var color = Color.purple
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
                                        .bold(heading.isTargeted && heading.acceptsHeldItem)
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
                    if move.wasDroppedOnHeading, let index = groups.firstIndex(where: { $0.id == move.destination.groupID }) {
                        groups[index].isOpen = true
                    }
                }
                .lazyReorderHeadingBehavior(opensGroupAfter: .seconds(1), closesGroup: .whenDragEnds, acceptsDrop: true)
            }
        }

        struct SavedList: View {
            @State private var groups = parts
            let store = NumberStore()

            var body: some View {
                ScrollView {
                    LazyVStack {
                        ForEach(groups) { group in
                            LazyReorderForEach(group.items, in: group.id) { item in Row(item: item) }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                    // The data first, so that the first frame is right. Then the saving.
                    guard let move = move.apply(to: &groups, items: \.items) else { return }
                    Task {
                        do {
                            try await store.save(move.itemID, from: move.source, to: move.destination)
                        } catch {
                            move.reversedMove.apply(to: &groups, items: \.items)
                        }
                    }
                }
            }
        }

        final class NumberedRow {
            let id: Int
            var groupID: Int, position: Int

            init(id: Int, groupID: Int, position: Int) {
                self.id = id
                self.groupID = groupID
                self.position = position
            }
        }

        struct SaveFailed: Error {}

        /// A store with a number in each row.
        final class NumberStore {
            var rows: [NumberedRow] = []
            var isFailing = false

            func save(_ itemID: Int, from source: LazyReorderPlace<Int, Int>, to destination: LazyReorderPlace<Int, Int>) async throws {
                if isFailing { throw SaveFailed() }
                guard let moved = rows.first(where: { $0.id == itemID }) else { return }
                for row in rows where row.groupID == source.groupID && row.position > source.indexInGroup { row.position -= 1 }
                for row in rows where row.id != itemID && row.groupID == destination.groupID && row.position >= destination.indexInGroup { row.position += 1 }
                moved.groupID = destination.groupID
                moved.position = destination.indexInGroup
            }

            /// As the store gives a group when it is read again: by the numbers, not by the order of the rows.
            func itemIDs(in groupID: Int) -> [Int] { rows.filter { $0.groupID == groupID }.sorted { $0.position < $1.position }.map(\.id) }
        }

        /// A store with a rank in each row.
        struct RankStore {
            var ranksByItemID: [Int: (groupID: Int, rank: Double)] = [:]

            func rank(of itemID: Int?) -> Double? { itemID.flatMap { ranksByItemID[$0]?.rank } }

            mutating func save(_ itemID: Int, to destination: LazyReorderPlace<Int, Int>) {
                let rank: Double = switch (rank(of: destination.previousItemID), rank(of: destination.nextItemID)) {
                case (let previous?, let next?): (previous + next) / 2
                case (let previous?, nil): previous + 1
                case (nil, let next?): next - 1
                case (nil, nil): 0
                }
                ranksByItemID[itemID] = (destination.groupID, rank)
            }

            func itemIDs(in groupID: Int) -> [Int] { ranksByItemID.filter { $0.value.groupID == groupID }.sorted { $0.value.rank < $1.value.rank }.map(\.key) }
        }

        struct MenuList: View {
            @Binding var groups: [Part]
            let store: NumberStore

            var body: some View {
                ScrollView {
                    LazyVStack {
                        ForEach(groups) { group in
                            Text(group.title)
                            LazyReorderForEach(group.items, in: group.id) { item in
                                Row(item: item)
                                    .contextMenu { menu(for: item.id, in: group.id) }
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: groups.map(\.id), move: perform)
            }

            /// A drop and the menu both end here: the data first, then the saving.
            func perform(_ move: LazyReorderMove<Item.ID, Part.ID>?) {
                guard let move = move?.apply(to: &groups, items: \.items) else { return }
                Task {
                    do {
                        try await store.save(move.itemID, from: move.source, to: move.destination)
                    } catch {
                        move.reversedMove.apply(to: &groups, items: \.items)
                    }
                }
            }

            @ViewBuilder func menu(for itemID: Item.ID, in groupID: Part.ID) -> some View {
                Button("Move Up") { perform(LazyReorderMove(itemID: itemID, stepsForwardInGroup: -1, in: groups, items: \.items)) }
                Button("Move Down") { perform(LazyReorderMove(itemID: itemID, stepsForwardInGroup: 1, in: groups, items: \.items)) }
                Button("Move to Top") {
                    let firstItemID = groups.first { $0.id == groupID }?.items.first?.id
                    perform(LazyReorderMove(itemID: itemID, toGroupID: groupID, beforeItemID: firstItemID, in: groups, items: \.items))
                }
                ForEach(groups.filter { $0.id != groupID }) { other in
                    Button("Move to \(other.title)") {
                        perform(LazyReorderMove(itemID: itemID, toGroupID: other.id, beforeItemID: nil, in: groups, items: \.items))
                    }
                }
            }
        }

        struct MenuListWithoutGroups: View {
            @Binding var items: [Item]

            var body: some View {
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(items) { item in
                            Row(item: item)
                                .contextMenu { menu(for: item.id) }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, move: perform)
            }

            func perform(_ move: LazyReorderMove<Item.ID, LazyReorderSingleGroup>?) {
                move?.apply(to: &items)
            }

            @ViewBuilder func menu(for itemID: Item.ID) -> some View {
                Button("Move Up") { perform(LazyReorderMove(itemID: itemID, stepsForward: -1, in: items)) }
                Button("Move Down") { perform(LazyReorderMove(itemID: itemID, stepsForward: 1, in: items)) }
                Button("Move to Top") { perform(LazyReorderMove(itemID: itemID, beforeItemID: items.first?.id, in: items)) }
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

        struct ColumnsWithOwnLook: View {
            @State private var columns = parts

            var body: some View {
                HStack {
                    ForEach(columns) { column in
                        ScrollView {
                            LazyVStack {
                                LazyReorderHeading(of: column.id) { heading in
                                    Text(column.title).bold(heading.isTargeted && heading.acceptsHeldItem)
                                }
                                .lazyReorderStyle(targetedGroupBackgroundColor: .clear)
                                LazyReorderForEach(column.items, in: column.id, isOpen: column.isOpen) { item in
                                    Row(item: item)
                                }
                            }
                        }
                        .lazyReorderStyle(dropLineColor: column.color)
                    }
                }
                .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
                    move.apply(to: &columns, items: \.items)
                }
                .lazyReorderStyle(dropLineThickness: 4, heldRowOpacityInList: 0.2, dropPulseColor: .orange, dropPulseCornerRadius: 12)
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

        struct DecoratedPicture: View {
            @State private var items = parts[0].items

            var body: some View {
                ScrollView { LazyVStack { LazyReorderForEach(items) { Row(item: $0) } } }
                    .lazyReorderContainer(for: Item.self) { move in
                        move.apply(to: &items)
                    } preview: { _, rowPicture in
                        rowPicture.shadow(radius: 8).scaleEffect(1.03).opacity(0.9)
                    }
            }
        }

        struct BadgedPicture: View {
            @State private var groups = parts

            var body: some View {
                ScrollView { LazyVStack { ForEach(groups) { group in LazyReorderForEach(group.items, in: group.id) { Row(item: $0) } } } }
                    .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                        move.apply(to: &groups, items: \.items)
                    } preview: { item, rowPicture in
                        rowPicture
                            .background(.background, in: .rect(cornerRadius: 6))
                            .shadow(radius: 8)
                            .overlay(alignment: .topTrailing) {
                                if item.isDraft { Text("Draft").padding(4).background(.tint, in: .capsule) }
                            }
                    }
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

        struct MarkedColumns: View {
            @State private var columns = parts

            var body: some View {
                HStack {
                    ForEach(columns) { column in
                        ScrollView {
                            LazyVStack {
                                LazyReorderForEach(column.items, in: column.id, acceptsDrop: { !$0.isDraft }) { item in
                                    Row(item: item)
                                } empty: {
                                    LazyReorderGroupReader(of: column.id) { group in
                                        Text(group.isTargeted && !group.acceptsHeldItem ? "Not here" : "No items")
                                            .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                        }
                        .background {
                            LazyReorderGroupReader(of: column.id) { group in
                                // Blue where the item would land, faint where it could, red where the column refuses it.
                                RoundedRectangle(cornerRadius: 8).stroke(
                                    group.isTargeted ? group.acceptsHeldItem ? Color.blue : .red : group.acceptsHeldItem ? .blue.opacity(0.2) : .clear,
                                    lineWidth: 2
                                )
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
                    move.apply(to: &columns, items: \.items)
                }
                .lazyReorderStyle(targetedGroupBackgroundColor: .clear)
            }
        }

        struct MarkedList: View {
            @State private var items = parts[0].items

            var body: some View {
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(items) { item in
                            Row(item: item)
                        }
                    }
                }
                .background {
                    LazyReorderGroupReader { group in
                        Color.blue.opacity(group.isTargeted ? 0.05 : 0)
                    }
                }
                .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
            }
        }

        struct MarkedHeadings: View {
            @State private var groups = parts

            var body: some View {
                ScrollView {
                    LazyVStack {
                        ForEach(groups) { group in
                            LazyReorderHeading(of: group.id) { heading in
                                Text(group.title)
                                    .bold(heading.isTargeted && heading.acceptsHeldItem)
                                    .foregroundStyle(heading.isTargeted && !heading.acceptsHeldItem ? Color.red : .primary)
                            }
                            LazyReorderForEach(group.items, in: group.id, isOpen: group.isOpen, acceptsDrop: { !$0.isDraft }) { item in
                                Row(item: item)
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                    move.apply(to: &groups, items: \.items)
                }
            }
        }

        struct LitRows: View {
            @State private var items = parts[0].items

            var body: some View {
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(items) { item in
                            Row(item: item).overlay {
                                LazyReorderRowReader { row in Color.blue.opacity(row.dropLineEdge != nil ? 0.1 : 0) }.allowsHitTesting(false)
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
            }
        }

        struct LitCards: View {
            @State private var items = parts[0].items

            var body: some View {
                ScrollView(.horizontal) {
                    LazyHStack {
                        LazyReorderForEach(items) { item in
                            Row(item: item).overlay {
                                LazyReorderRowReader { row in
                                    Color.clear.overlay(alignment: row.dropLineHorizontalEdge == .trailing ? .trailing : .leading) {
                                        if row.dropLineHorizontalEdge != nil { Color.blue.frame(width: 4) }
                                    }
                                }
                                .allowsHitTesting(false)
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, listAxis: .horizontal) { move in move.apply(to: &items) }
            }
        }

        struct PressedRow: View {
            let item: Item
            let open: () -> Void
            @State private var isPressed = false

            var body: some View {
                Text(item.title)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(isPressed ? Color.gray.opacity(0.3) : .clear)
                    .contentShape(.rect)
                    .onTapGesture(perform: open)
                    .onLongPressGesture(minimumDuration: .infinity) {} onPressingChanged: { isPressed = $0 }
            }
        }

        struct TrayAboveList: View {
            @State private var columns = parts

            var body: some View {
                VStack {
                    ScrollView(.horizontal) {
                        LazyHStack {
                            LazyReorderForEach(columns[0].items, in: columns[0].id) { item in
                                Row(item: item)
                            }
                        }
                    }
                    .frame(height: 80)
                    .lazyReorderListAxis(.horizontal)
                    ScrollView {
                        LazyVStack {
                            LazyReorderForEach(columns[1].items, in: columns[1].id) { item in
                                Row(item: item)
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
                    move.apply(to: &columns, items: \.items)
                }
            }
        }

        struct DottedLine: View {
            @State private var columns = parts

            var body: some View {
                HStack {
                    ForEach(columns) { column in
                        ScrollView {
                            LazyVStack {
                                LazyReorderForEach(column.items, in: column.id) { item in
                                    Row(item: item)
                                }
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
                    move.apply(to: &columns, items: \.items)
                } dropLine: { line in
                    Rectangle().frame(width: line.length, height: 2).overlay(alignment: .leading) { Circle().frame(width: 8, height: 8) }
                }
            }
        }

        @Observable final class BoardDrag {
            var targetedColumnID: Part.ID?
        }

        struct FollowedColumns: View {
            @State private var columns = parts
            @State private var board = BoardDrag()

            var body: some View {
                HStack {
                    ForEach(columns) { column in
                        ScrollView {
                            LazyVStack {
                                LazyReorderForEach(column.items, in: column.id) { item in
                                    Row(item: item)
                                }
                            }
                        }
                        .background { ColumnMark(board: board, columnID: column.id) }
                    }
                }
                .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
                    move.apply(to: &columns, items: \.items)
                } onDragChange: { drag in
                    board.targetedColumnID = drag.targetedGroupID
                }
            }
        }

        /// A view of its own: only it is evaluated when the item comes to another column.
        struct ColumnMark: View {
            let board: BoardDrag
            let columnID: Part.ID

            var body: some View {
                board.targetedColumnID == columnID ? Color.accentColor.opacity(0.1) : Color.clear
            }
        }

        struct DragStatus {
            var text = ""
            var lastEnd: LazyReorderDragEvent?

            mutating func note(_ drag: LazyReorderDrag<Item.ID, Part.ID>) {
                if !drag.isInProgress { lastEnd = drag.event }
                switch drag.event {
                case .began:
                    text = "Item \(drag.itemID) taken from group \(drag.source.groupID)"
                case .targetChanged where drag.targetedGroupID == nil:
                    text = "Out of group \(drag.targetedGroupIDBeforeChange ?? 0)"
                case .targetChanged where !drag.targetAcceptsHeldItem:
                    text = "Not taken there"
                case .dropped:
                    text = "Moved to group \(drag.completedMove?.destination.groupID ?? 0)"
                case .droppedWithoutMove:
                    text = "Nothing moved"
                case .cancelled:
                    text = "Cancelled"
                default:
                    text = ""
                }
            }
        }

        struct Card: Identifiable {
            let id: Int
            var title = "Card"
            var isPinned = false
        }

        struct Column: Identifiable {
            let id: Int
            var title = "Column"
            var limit = 5
            var cards: [Card] = []
        }

        struct Board: View {
            @State private var columns = [Column(id: 0, cards: [Card(id: 0, isPinned: true), Card(id: 1)]), Column(id: 1)]

            var body: some View {
                HStack {
                    ForEach(columns) { column in
                        ScrollView {
                            LazyVStack {
                                LazyReorderForEach(column.cards, in: column.id) { card in
                                    Text(card.title)
                                        .contextMenu { menu(for: card, in: column.id) }
                                }
                            }
                        }
                    }
                }
                .lazyReorderContainer(for: Card.self, in: columns.map(\.id)) { move in
                    move.apply(to: &columns, items: \.cards)
                } allowsMove: { card, move in
                    allowsMove(card, move)
                }
            }

            /// One rule for the whole board, for a drag and for a menu.
            func allowsMove(_ card: Card, _ move: LazyReorderMove<Card.ID, Column.ID>) -> Bool {
                guard let from = columns.firstIndex(where: { $0.id == move.source.groupID }),
                      let to = columns.firstIndex(where: { $0.id == move.destination.groupID })
                else { return false }
                // A card goes on, never back.
                if to < from { return false }
                // A column that is full takes no more.
                if to != from && columns[to].cards.count >= columns[to].limit { return false }
                // Pinned cards stay on top. The index counts without the card itself, so the count does too.
                let pinnedCount = columns[to].cards.filter { $0.isPinned && $0.id != card.id }.count
                return card.isPinned ? move.destination.indexInGroup <= pinnedCount : move.destination.indexInGroup >= pinnedCount
            }

            @ViewBuilder func menu(for card: Card, in columnID: Column.ID) -> some View {
                ForEach(columns.filter { $0.id != columnID }) { column in
                    // Below the pinned cards: a place that is right for a card of either kind.
                    let nextCardID = column.cards.first { !$0.isPinned }?.id
                    let move = LazyReorderMove(itemID: card.id, toGroupID: column.id, beforeItemID: nextCardID, in: columns, items: \.cards)
                    if let move, allowsMove(card, move) {
                        Button("Move to \(column.title)") { move.apply(to: &columns, items: \.cards) }
                    }
                }
            }
        }
    }
}
