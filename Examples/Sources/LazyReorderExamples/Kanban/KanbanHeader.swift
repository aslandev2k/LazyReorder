import SwiftUI

/// Whose board it is, and in one sentence what needs somebody today. Below that the team.
struct KanbanHeader: View {
    let board: KanbanBoard
    let grid: KanbanGrid
    @FocusState.Binding var focus: KanbanFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: KanbanSpace.section) {
            HStack(alignment: .lastTextBaseline, spacing: KanbanSpace.section) {
                VStack(alignment: .leading, spacing: KanbanSpace.line) {
                    // Only words up here: the window's title bar takes the clicks.
                    HStack(alignment: .firstTextBaseline, spacing: KanbanSpace.part) {
                        Text("Payments team").font(.kanbanPageTitle).accessibilityAddTraits(.isHeader)
                        Text(KanbanDueDate.todayText).font(.kanbanText).foregroundStyle(KanbanColor.ash)
                    }
                    KanbanToday(board: board)
                }
                .lineLimit(1)
                .layoutPriority(1)
                Spacer(minLength: 0)
                HStack(spacing: KanbanSpace.near) {
                    KanbanTopicMenu(board: board)
                    KanbanSearchField(board: board, focus: $focus).frame(minWidth: 120, maxWidth: 200)
                }
            }
            HStack(spacing: KanbanSpace.near) {
                KanbanTeam(board: board)
                if board.isFiltered {
                    Button("Show all", action: board.clearFilter)
                        .buttonStyle(KanbanWordButtonStyle())
                        .fixedSize()
                        .help("Show all cards again")
                }
            }
        }
        .padding(.top, KanbanSpace.section)
        .padding(.horizontal, grid.margin)
    }
}

/// One sentence that follows each move. A view of its own, so that a move does not evaluate the page for it.
private struct KanbanToday: View {
    let board: KanbanBoard

    var body: some View {
        Text(sentence).font(.kanbanLead).help(String(sentence.characters))
    }

    private var sentence: AttributedString {
        let cards = board.columns.flatMap(\.cards)
        if board.isFiltered { return AttributedString("Showing \(cards.count(where: board.isShown)) of \(cards.count) cards.") }
        let dueDates = board.columns.filter { $0.id != .done }.flatMap(\.cards).compactMap(\.dueDate)
        let attention = KanbanWords.attention(
            lateCount: dueDates.count(where: \.isLate), dueTodayCount: dueDates.count(where: \.isToday),
            fullColumnTitles: board.columns.filter { $0.cards.count >= $0.id.cardLimit ?? .max }.map(\.id.title)
        )
        var late = AttributedString(attention.late)
        late.foregroundColor = KanbanColor.ember
        return late + AttributedString(attention.others)
    }
}

/// The people of the team, and who has too much to do or time to help. A click shows only the cards of that person, or
/// of several.
private struct KanbanTeam: View {
    @Bindable var board: KanbanBoard

    var body: some View {
        HStack(spacing: KanbanSpace.line) {
            ForEach(KanbanData.personNames, id: \.self) { name in
                let isOn = board.shownPersonNames.contains(name)
                let count = board.cardCountUnderWay(of: name)
                Button {
                    board.shownPersonNames.formSymmetricDifference([name])
                } label: {
                    HStack(spacing: KanbanSpace.near) {
                        // Nobody steps aside while all are shown.
                        KanbanPersonCircle(name: name).opacity(isOn || board.shownPersonNames.isEmpty ? 1 : 0.4)
                        words(KanbanWords.firstName(of: name), load: KanbanWords.loadWorthSaying(cardCount: count), isFull: count >= KanbanWords.fullPlateCount)
                    }
                }
                .buttonStyle(KanbanPersonButtonStyle(isOn: isOn))
                .help("\(KanbanWords.load(cardCount: count)). \(isOn ? "Click to show the others too." : "Click to show only the cards of \(name).")")
                .accessibilityLabel(name)
                .accessibilityValue(KanbanWords.load(cardCount: count))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        // The circles stand on the edge of the page, and not the grounds they get under the pointer.
        .padding(.leading, -KanbanSpace.line)
    }

    private func words(_ name: String, load: String?, isFull: Bool) -> some View {
        let load = Text(load.map { ", \($0)" } ?? "").foregroundStyle(isFull ? KanbanColor.bone : KanbanColor.ash)
        return Text("\(name)\(load)").font(.kanbanText).lineLimit(1).fixedSize()
    }
}

private struct KanbanPersonButtonStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isOn: isOn) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let isOn: Bool
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous)
            configuration.label
                .padding(.leading, KanbanSpace.line)
                .padding(.trailing, KanbanSpace.part)
                .frame(height: KanbanGrid.controlHeight)
                .background(KanbanColor.lamp.opacity(isOn ? 0.24 : 0), in: shape)
                .background(KanbanColor.bone.opacity(configuration.isPressed ? 0.2 : isHovered ? 0.11 : 0), in: shape)
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }
    }
}

private struct KanbanTopicMenu: View {
    @Bindable var board: KanbanBoard

    var body: some View {
        Menu {
            ForEach(KanbanLabel.allCases, id: \.self) { label in
                Toggle(label.rawValue, isOn: Binding { board.shownLabels.contains(label) } set: { isOn in
                    if isOn { board.shownLabels.insert(label) } else { board.shownLabels.remove(label) }
                })
            }
            if !board.shownLabels.isEmpty {
                Divider()
                Button("All Topics") { board.shownLabels = [] }
            }
        } label: {
            HStack(spacing: KanbanSpace.near) {
                Text(words)
                Image(systemName: "chevron.down").font(.kanbanSmall).foregroundStyle(KanbanColor.ash)
            }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(KanbanWordButtonStyle(isOn: !board.shownLabels.isEmpty))
        .fixedSize()
        .help("Show only the cards of some topics")
        .accessibilityLabel("Topics")
        .accessibilityValue(words)
    }

    private var words: String {
        switch board.shownLabels.count {
        case 0: "All topics"
        case 1: board.shownLabels.first?.rawValue ?? ""
        default: "\(board.shownLabels.count) topics"
        }
    }
}

private struct KanbanSearchField: View {
    @Bindable var board: KanbanBoard
    @FocusState.Binding var focus: KanbanFocus?
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous)
        HStack(spacing: KanbanSpace.near) {
            Image(systemName: "magnifyingglass").font(.kanbanSmall).foregroundStyle(KanbanColor.ash)
            TextField(text: $board.search) { Text("Find a card").foregroundStyle(KanbanColor.ash) }
                .textFieldStyle(.plain)
                .font(.kanbanText)
                .focused($focus, equals: .search)
                .onExitCommand {
                    board.search = ""
                    focus = .board
                }
        }
        .padding(.horizontal, KanbanSpace.part)
        .frame(height: KanbanGrid.controlHeight)
        .background(KanbanColor.bone.opacity(isHovered ? 0.08 : 0), in: shape)
        .background(KanbanColor.field, in: shape)
        .overlay { shape.strokeBorder(focus == .search ? KanbanColor.lamp : .clear, lineWidth: 1.5) }
        .contentShape(shape)
        .onTapGesture { focus = .search }
        .onHover { isHovered = $0 }
        .pointerStyle(.horizontalText)
    }
}
