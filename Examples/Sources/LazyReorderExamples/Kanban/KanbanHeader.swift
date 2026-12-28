import SwiftUI

/// The name of the team as the headline of the poster, the numbers of the board, and all controls in one line.
struct KanbanHeader: View {
    let board: KanbanBoard
    let grid: KanbanGrid
    @FocusState.Binding var focus: KanbanFocus?
    @Binding var isHelpShown: Bool

    var body: some View {
        let title = KanbanLettering("Payments", fontSize: grid.titleSize)
        ZStack(alignment: .topLeading) {
            HStack(alignment: .bottom, spacing: 28) {
                title.fill(KanbanColor.bone)
                    .frame(width: title.size.width, height: title.size.height)
                    .accessibilityElement()
                    .accessibilityLabel("Payments")
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                KanbanFacts(board: board)
            }
            .frame(height: grid.titleBottom, alignment: .bottom)
            controls
                .frame(height: 28)
                .padding(.top, grid.titleBottom + 17)
        }
        .padding(.horizontal, KanbanGrid.margin)
    }

    private var controls: some View {
        HStack(spacing: 0) {
            KanbanSearchField(board: board, focus: $focus)
                .frame(minWidth: 96, maxWidth: 190)
                .padding(.trailing, 18)
            KanbanPersonFilter(board: board).padding(.trailing, 16)
            KanbanLabelFilter(board: board)
            Spacer(minLength: 12)
            KanbanActions(board: board, isHelpShown: $isHelpShown)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Numbers that follow each move. A view of its own, so that a move does not evaluate the page for them.
private struct KanbanFacts: View {
    let board: KanbanBoard

    var body: some View {
        let cards = board.columns.flatMap(\.cards)
        let openCards = board.columns.filter { $0.id != .done }.flatMap(\.cards)
        let underWay = board.columns.filter { $0.id.cardLimit != nil }.reduce(0) { $0 + $1.cards.count }
        HStack(alignment: .bottom, spacing: 24) {
            fact("Week 51", "16 Dec 2026")
            fact("\(underWay) under way", "\(cards.count) in all")
            fact("\(openCards.count { $0.dueDate?.isLate == true }) late", "\(openCards.count { $0.isBlocked }) blocked")
            if board.isFiltered { fact("\(cards.count(where: board.isShown)) shown", "Filter is on") }
        }
        .fixedSize()
    }

    private func fact(_ first: String, _ second: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(first)
            Text(second).foregroundStyle(KanbanColor.ash)
        }
        .font(.kanbanBold(13))
        .accessibilityElement(children: .combine)
        // The feet of the letters stand on the line of the headline, not the box around them.
        .padding(.bottom, -3)
    }
}

private struct KanbanSearchField: View {
    @Bindable var board: KanbanBoard
    @FocusState.Binding var focus: KanbanFocus?

    var body: some View {
        TextField("Find a card", text: $board.search)
            .textFieldStyle(.plain)
            .font(.kanbanMedium(13))
            .focused($focus, equals: .search)
            .onExitCommand {
                board.search = ""
                focus = .board
            }
            .frame(height: 28)
            .overlay(alignment: .bottom) {
                (focus == .search ? KanbanColor.bone : KanbanColor.ash).frame(height: focus == .search ? 2 : 1)
            }
    }
}

private struct KanbanPersonFilter: View {
    @Bindable var board: KanbanBoard

    var body: some View {
        HStack(spacing: 2) {
            ForEach(KanbanData.personNames, id: \.self) { name in
                let isOn = board.shownPersonNames.contains(name)
                Button {
                    board.shownPersonNames.formSymmetricDifference([name])
                } label: {
                    Text(PersonPicture<EmptyView>.initials(of: name)).frame(width: 26, height: 26)
                }
                .buttonStyle(KanbanChoiceButtonStyle(isOn: isOn))
                .help("Only cards of \(name)")
                .accessibilityLabel(name)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

private struct KanbanLabelFilter: View {
    @Bindable var board: KanbanBoard

    var body: some View {
        HStack(spacing: 2) {
            ForEach(KanbanLabel.allCases, id: \.self) { label in
                let isOn = board.shownLabels.contains(label)
                Button {
                    board.shownLabels.formSymmetricDifference([label])
                } label: {
                    Text(label.rawValue).fixedSize().padding(.horizontal, 6).frame(height: 26)
                }
                .buttonStyle(KanbanChoiceButtonStyle(isOn: isOn))
                .help("Only cards for \(label.rawValue)")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

private struct KanbanActions: View {
    let board: KanbanBoard
    @Binding var isHelpShown: Bool

    var body: some View {
        HStack(spacing: 2) {
            if board.isFiltered {
                sign("xmark", "Clear the filter", action: board.clearFilter)
            }
            sign("arrow.uturn.backward", "Undo", help: "Undo (Command-Z)", action: board.undo).disabled(!board.canUndo)
            sign("arrow.uturn.forward", "Redo", help: "Redo (Shift-Command-Z)", action: board.redo).disabled(!board.canRedo)
            sign("arrow.counterclockwise.circle", "Start over", action: board.startOver).disabled(board.isReadOnly)
            Button(action: board.toggleReadOnly) {
                KanbanSign(symbolName: board.isReadOnly ? "lock.fill" : "lock.open")
            }
            .buttonStyle(KanbanChoiceButtonStyle(isOn: board.isReadOnly))
            .help("Read only: no card can be moved")
            .accessibilityLabel("Read only")
            .accessibilityAddTraits(board.isReadOnly ? .isSelected : [])
            sign("questionmark", "What to try") { isHelpShown.toggle() }
        }
        .padding(.trailing, -7)
    }

    private func sign(_ symbolName: String, _ label: String, help: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { KanbanSign(symbolName: symbolName) }
        .buttonStyle(KanbanSignButtonStyle())
        .help(help ?? label)
        .accessibilityLabel(label)
    }
}

private struct KanbanSign: View {
    let symbolName: String

    var body: some View {
        Image(systemName: symbolName).font(.system(size: 12, weight: .bold)).frame(width: 26, height: 26).contentShape(.rect)
    }
}

/// What the last step did, and the keys.
struct KanbanFooter: View {
    let board: KanbanBoard

    var body: some View {
        HStack(spacing: 16) {
            LastActionText(message: board.lastAction.text)
                .foregroundStyle(board.lastAction.isRefusal ? KanbanColor.vermilion : KanbanColor.bone)
                .layoutPriority(1)
            Spacer(minLength: 0)
            Text("Click a card, then arrows select, Option and arrows move").foregroundStyle(KanbanColor.ash).lineLimit(1)
        }
        .font(.kanbanBold(12))
        .padding(.horizontal, KanbanGrid.margin)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .top) { KanbanColor.bone.frame(height: 1) }
    }
}
