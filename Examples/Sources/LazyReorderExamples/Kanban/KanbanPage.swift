import LazyReorder
import SwiftUI

/// A team's board: six columns side by side, each a list of its own, in one container.
struct KanbanPage: View {
    @State private var board = KanbanBoard()
    @State private var isHelpShown = false
    @FocusState private var focus: KanbanFocus?

    var body: some View {
        GeometryReader { page in
            let grid = KanbanGrid(pageSize: page.size, foldedCount: board.foldedColumnIDs.count)
            VStack(spacing: 0) {
                KanbanHeader(board: board, grid: grid, focus: $focus, isHelpShown: $isHelpShown)
                    .frame(height: grid.headerHeight, alignment: .top)
                columns(grid)
                    .frame(height: grid.boardHeight)
                    // The held card lies over the words of the footer.
                    .zIndex(1)
                KanbanFooter(board: board)
                    .frame(height: KanbanGrid.footerHeight)
            }
            .overlay { if isHelpShown { KanbanHelp {
                isHelpShown = false
                // The sheet had the keyboard. Without this the arrows would do nothing after it.
                focus = .board
            } } }
        }
        .background(KanbanColor.ink)
        .foregroundStyle(KanbanColor.bone)
        .undoShortcuts(
            undo: board.canUndo ? { board.undo() } : nil, redo: board.canRedo ? { board.redo() } : nil,
            isEditingText: focus == .search
        )
    }

    /// Wider than the window when all columns are open in a small one: then the board scrolls sideways.
    private func columns(_ grid: KanbanGrid) -> some View {
        let footTop = grid.footTop
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(KanbanColumnID.allCases, id: \.self) { columnID in
                        KanbanColumnView(columnID: columnID, board: board, grid: grid, focusBoard: { focus = .board })
                            // What a folded column says stands over the one beside it.
                            .zIndex(board.isFolded(columnID) ? 1 : 0)
                    }
                }
                .padding(.horizontal, grid.boardMargin)
            }
            .scrollIndicators(.never)
            .background { KanbanColumnRevealer(board: board, proxy: proxy) }
        }
        .overlay(alignment: .top) { KanbanColor.bone.frame(height: 4).allowsHitTesting(false) }
        // Around the scroll view, so that the held card is cut off at no edge of the board.
        .lazyReorderContainer(for: KanbanCard.self, in: KanbanColumnID.allCases, isEnabled: !board.isReadOnly) { move in
            board.drop(move)
        } allowsMove: { card, move in
            board.allowsMove(card, move)
        } onDragChange: { drag in
            board.drag.follow(drag, on: board)
        } preview: { card, rowPicture in
            KanbanHeldSheet(card: card, rowPicture: rowPicture)
                // It is told when the answer changes, not on each move of the pointer.
                .onGeometryChange(for: Bool.self) { sheet in
                    sheet.frame(in: .named(KanbanBoardSpace())).maxY > footTop
                } action: { isOverFoot in
                    board.drag.isSheetOverFoot = isOverFoot
                }
        } dropLine: { line in
            // It lies over the held card, which is bone too: the ink on both sides keeps the two apart.
            Rectangle().fill(KanbanColor.bone).frame(width: line.length, height: 6)
                .padding(.vertical, 2.5)
                .background(KanbanColor.ink)
        }
        .lazyReorderStyle(
            dropLineThickness: 6, heldRowOpacityInList: 0.22, targetedGroupBackgroundColor: .clear,
            dropPulseColor: KanbanColor.bone, dropPulseCornerRadius: 0
        )
        // Sooner than the usual second: a card on its way to another column is across a strip in less time than this.
        .lazyReorderHeadingBehavior(opensGroupAfter: .milliseconds(600))
        .coordinateSpace(.named(KanbanBoardSpace()))
        .focusable()
        .focused($focus, equals: .board)
        .focusEffectDisabled()
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow], phases: [.down, .repeat], action: press)
        .environment(\.isKanbanBoardFocused, focus == .board)
    }

    /// The arrows select, with Option they move the selected card.
    private func press(_ press: KeyPress) -> KeyPress.Result {
        let movesCard = press.modifiers.contains(.option)
        switch press.key {
        case .upArrow, .downArrow:
            let steps = press.key == .upArrow ? -1 : 1
            if movesCard { board.moveSelectedCard(stepsDown: steps) } else { board.selectCard(stepsDown: steps) }
        default:
            let columns = press.key == .leftArrow ? -1 : 1
            if movesCard { board.moveSelectedCard(columnsForward: columns) } else { board.selectCard(columnsForward: columns) }
        }
        return .handled
    }
}

enum KanbanFocus { case search, board }

/// The board from its upper left corner, for where the held card is.
nonisolated private struct KanbanBoardSpace: Hashable {}

extension EnvironmentValues {
    /// Whether the arrow keys reach the board now.
    @Entry var isKanbanBoardFocused = false
}

/// Brings a column into view that reaches past the edge of the window: a folded one that a held card has opened, or the
/// one a key has selected a card in.
private struct KanbanColumnRevealer: View {
    let board: KanbanBoard
    let proxy: ScrollViewProxy

    var body: some View {
        Color.clear
            .onChange(of: board.drag.openedColumnIDs) { before, now in reveal(now.subtracting(before).first) }
            .onChange(of: board.keySelection?.columnID) { _, columnID in reveal(columnID) }
    }

    private func reveal(_ columnID: KanbanColumnID?) {
        // Once the column has its new width.
        if let columnID { Task { proxy.scrollTo(columnID) } }
    }
}

/// The card in the hand: the same print on bone-white stock.
struct KanbanHeldSheet: View {
    let card: KanbanCard
    let rowPicture: LazyReorderHeldRowPicture

    var body: some View {
        print
            // Hard, as the edge of a sheet throws it in the light of one lamp.
            .background { Rectangle().fill(.black).offset(x: 8, y: 10) }
            .rotationEffect(.degrees(-3))
    }

    @ViewBuilder private var print: some View {
        if card.isUrgent {
            // It has ink type and a stock of its own already: that is mounted on the bone sheet.
            rowPicture.overlay { Rectangle().strokeBorder(KanbanColor.bone, lineWidth: 4) }
        } else {
            // The picture is what is seen of the row, with the ink of the page behind it. So its negative is ink type
            // on white, and the last step gives the white the tone of the paper.
            rowPicture.colorInvert().colorMultiply(Color(red: 1, green: 0.975, blue: 0.91))
        }
    }
}
